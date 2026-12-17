import CoreLocation
import Foundation
import MapKit

/// A route rebuilt from a Google Maps directions link.
struct MapsLinkImport {
    let route: GPXRoute
    /// Legs Apple Maps had no walking directions for, drawn as straight lines.
    let straightLegs: Int
}

enum MapsLinkImportError: Error, LocalizedError {
    case shortLinkFailed
    case placeNotFound(String)
    case elevationFailed

    var errorDescription: String? {
        switch self {
        case .shortLinkFailed:
            return "Couldn't open the short link. Check the internet connection, or open the link in Google Maps and copy the full link."
        case .placeNotFound(let place):
            return "Couldn't find \"\(place)\" on Apple Maps. In Google Maps, drop a pin there instead of using the address and share the link again."
        case .elevationFailed:
            return "Couldn't download the elevation data for the route. Check the internet connection and try again."
        }
    }
}

/// Turns a Google Maps directions link into a route with a track and elevations.
///
/// The link only holds the stops, not Google's path. So the path between the
/// stops is rebuilt with Apple Maps walking directions (it can differ from
/// what Google showed), and the elevations come from the Open-Meteo elevation
/// service (Copernicus 90 m terrain model).
enum MapsLinkImporter {
    static func importRoute(from text: String) async throws -> MapsLinkImport {
        guard var url = GoogleMapsLink.firstURL(in: text) else { throw MapsLinkError.noLink }
        if GoogleMapsLink.isShortLink(url) {
            url = try await resolveShortLink(url)
        }
        let link = try GoogleMapsLink.parse(url)
        if link.stops.contains(where: \.isCurrentLocation) { throw MapsLinkError.startsAtCurrentLocation }

        let stops = try await locate(link.stops)

        var track: [Coordinate] = []
        var straightLegs = 0
        for (from, to) in zip(stops, stops.dropFirst()) {
            var leg = await walkingPath(from: from.coordinate, to: to.coordinate)
            if leg == nil {
                straightLegs += 1
                leg = [from.coordinate, to.coordinate]
            }
            track += track.isEmpty ? leg! : Array(leg!.dropFirst())
        }

        // Elevations are looked up every ~30 m, so steep sections show up on the
        // profile even where the path is a long straight line.
        let length = zip(track, track.dropFirst()).reduce(0) { $0 + Geo.distance($1.0, $1.1) }
        let points = Geo.densified(track, maxSpacing: max(30, length / 2500))
        let elevations = try await Elevation.lookUp(points)

        let waypoints = stops.enumerated().map { index, stop in
            Waypoint(name: stop.name ?? (index == 0 ? "Start" : index == stops.count - 1 ? "Finish" : "Stop \(index)"),
                     coordinate: stop.coordinate, elevation: nil)
        }
        let named = [stops.first?.name, stops.last?.name].compactMap { $0 }
        let route = GPXRoute(name: named.isEmpty ? "Google Maps route" : named.joined(separator: " – "),
                             points: zip(points, elevations).map { TrackPoint(coordinate: $0, elevation: $1) },
                             waypoints: waypoints)
        return MapsLinkImport(route: route, straightLegs: straightLegs)
    }

    // MARK: - Short links

    /// Follows `maps.app.goo.gl` redirects until a full Google Maps link appears.
    private static func resolveShortLink(_ url: URL) async throws -> URL {
        let catcher = RedirectCatcher()
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        guard let loaded = try? await URLSession.shared.data(for: request, delegate: catcher) else {
            throw MapsLinkImportError.shortLinkFailed
        }
        if let found = catcher.mapsURL { return found }
        if let final = loaded.1.url.map(GoogleMapsLink.unwrapConsent), GoogleMapsLink.isMapsURL(final) {
            return final
        }
        throw MapsLinkImportError.shortLinkFailed
    }

    private final class RedirectCatcher: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        var mapsURL: URL?

        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? {
            if let next = request.url.map(GoogleMapsLink.unwrapConsent), GoogleMapsLink.isMapsURL(next) {
                mapsURL = next
                return nil // got it; no need to load the Google Maps page itself
            }
            return request
        }
    }

    // MARK: - Stops

    private struct LocatedStop {
        let name: String?
        let coordinate: Coordinate
    }

    private static func locate(_ stops: [MapsLinkStop]) async throws -> [LocatedStop] {
        // Search addresses near a stop we already know, so "Fő utca 1" finds the right village.
        let anchor = stops.compactMap(\.coordinate).first
        var result: [LocatedStop] = []
        for stop in stops {
            let name = stop.query.map(shortName)
            if let coordinate = stop.coordinate {
                result.append(LocatedStop(name: name, coordinate: coordinate))
            } else if let query = stop.query {
                let near = anchor ?? result.last?.coordinate
                result.append(LocatedStop(name: name, coordinate: try await search(query, near: near)))
            }
        }
        return result
    }

    private static func search(_ query: String, near: Coordinate?) async throws -> Coordinate {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        if let near {
            request.region = MKCoordinateRegion(center: CLLocationCoordinate2D(near),
                                                latitudinalMeters: 100_000, longitudinalMeters: 100_000)
        }
        guard let item = try? await MKLocalSearch(request: request).start().mapItems.first else {
            throw MapsLinkImportError.placeNotFound(query)
        }
        let coordinate = item.placemark.coordinate
        return Coordinate(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    /// "Érd, Ribiszke utca 13, 2030 Magyarország" → "Érd, Ribiszke utca 13"
    private static func shortName(_ query: String) -> String {
        query.split(separator: ",").prefix(2).map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: ", ")
    }

    // MARK: - Walking directions

    private static func walkingPath(from: Coordinate, to: Coordinate) async -> [Coordinate]? {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(from)))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(to)))
        request.transportType = .walking
        guard let polyline = try? await MKDirections(request: request).calculate().routes.first?.polyline,
              polyline.pointCount > 1 else { return nil }
        var coordinates = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: polyline.pointCount)
        polyline.getCoordinates(&coordinates, range: NSRange(location: 0, length: polyline.pointCount))
        // Apple's path starts and ends on the nearest street; keep the exact stops.
        return [from] + coordinates.map { Coordinate(latitude: $0.latitude, longitude: $0.longitude) } + [to]
    }

    // MARK: - Elevation

    private enum Elevation {
        private struct Response: Decodable { let elevation: [Double] }

        /// Open-Meteo answers up to 100 points per request.
        static func lookUp(_ points: [Coordinate]) async throws -> [Double] {
            var result: [Double] = []
            result.reserveCapacity(points.count)
            for start in stride(from: 0, to: points.count, by: 100) {
                let batch = Array(points[start..<min(start + 100, points.count)])
                result += try await fetch(batch)
            }
            return result
        }

        private static func fetch(_ batch: [Coordinate]) async throws -> [Double] {
            var components = URLComponents(string: "https://api.open-meteo.com/v1/elevation")!
            components.queryItems = [
                URLQueryItem(name: "latitude", value: batch.map { String(format: "%.5f", $0.latitude) }.joined(separator: ",")),
                URLQueryItem(name: "longitude", value: batch.map { String(format: "%.5f", $0.longitude) }.joined(separator: ",")),
            ]
            var request = URLRequest(url: components.url!)
            request.timeoutInterval = 20
            for attempt in 0..<3 {
                if attempt > 0 { try? await Task.sleep(for: .seconds(attempt)) }
                guard let loaded = try? await URLSession.shared.data(for: request),
                      (loaded.1 as? HTTPURLResponse)?.statusCode == 200,
                      let decoded = try? JSONDecoder().decode(Response.self, from: loaded.0),
                      decoded.elevation.count == batch.count else { continue }
                return decoded.elevation
            }
            throw MapsLinkImportError.elevationFailed
        }
    }
}

private extension CLLocationCoordinate2D {
    init(_ coordinate: Coordinate) {
        self.init(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }
}
