import Foundation

/// One stop of a Google Maps directions link: the address as typed in Google
/// Maps, a coordinate, or both. A stop with neither is "Your location".
struct MapsLinkStop: Equatable {
    var query: String?
    var coordinate: Coordinate?

    var isCurrentLocation: Bool { query == nil && coordinate == nil }
}

enum MapsTravelMode: Equatable {
    case driving, cycling, walking, transit
}

/// What a Google Maps directions link describes. The link holds no track,
/// only the stops and the travel mode chosen in Google Maps.
struct MapsLinkRoute: Equatable {
    var stops: [MapsLinkStop]
    var travelMode: MapsTravelMode?
}

enum MapsLinkError: Error, LocalizedError, Equatable {
    case noLink
    case notGoogleMaps
    case notDirections
    case tooFewStops
    case startsAtCurrentLocation

    var errorDescription: String? {
        switch self {
        case .noLink:
            return "There's no link in the text. Copy the link from Google Maps (Share › Copy link) and try again."
        case .notGoogleMaps:
            return "This isn't a Google Maps link."
        case .notDirections:
            return "This Google Maps link shows a place, not a route. Open Directions in Google Maps, set the start and the destination, then share that link."
        case .tooFewStops:
            return "The link needs at least a start and a destination."
        case .startsAtCurrentLocation:
            return "The link uses \"Your location\" as a stop, which isn't saved in the link. In Google Maps, set a real address or point instead and share the link again."
        }
    }
}

/// Reads Google Maps directions links, such as
/// `https://www.google.com/maps/dir/Érd,+Ribiszke+utca+13/47.41,18.89/@47.4,18.9,18z/data=!4m10!4m9!…!3e2`
/// or `https://www.google.com/maps/dir/?api=1&origin=…&destination=…`.
enum GoogleMapsLink {
    /// The first http(s) link in some text. Shared text often has a title before the link.
    static func firstURL(in text: String) -> URL? {
        guard let start = text.range(of: "https://", options: .caseInsensitive)
                ?? text.range(of: "http://", options: .caseInsensitive) else { return nil }
        let rest = text[start.lowerBound...]
        let end = rest.firstIndex { $0.isWhitespace || $0 == "\"" || $0 == "<" || $0 == ">" } ?? rest.endIndex
        return URL(string: String(rest[..<end]))
    }

    /// `maps.app.goo.gl/…` and `goo.gl/maps/…` links, which have to be opened to see the real link.
    static func isShortLink(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == "maps.app.goo.gl" || (host == "goo.gl" && url.path.hasPrefix("/maps"))
    }

    static func isMapsURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        let labels = host.split(separator: ".")
        if labels.first == "maps", labels.dropFirst().first == "google" { return true }
        return labels.contains("google") && url.path.hasPrefix("/maps")
    }

    /// In the EU a short link may lead to Google's cookie consent page first;
    /// the Maps link is then in its `continue` parameter.
    static func unwrapConsent(_ url: URL) -> URL {
        guard url.host?.lowercased().hasPrefix("consent.") == true,
              let next = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "continue" })?.value,
              let nextURL = URL(string: next) else { return url }
        return nextURL
    }

    static func parse(_ url: URL) throws -> MapsLinkRoute {
        let url = unwrapConsent(url)
        guard isMapsURL(url) else { throw MapsLinkError.notGoogleMaps }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            throw MapsLinkError.notGoogleMaps
        }

        let segments = components.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: false)
            .map(String.init)
        guard let dirIndex = segments.firstIndex(of: "dir") else { throw MapsLinkError.notDirections }

        let queryItems = components.queryItems ?? []
        if queryItems.contains(where: { $0.name == "api" }) {
            return try parseAPILink(queryItems)
        }

        // The stops are the path segments after "dir", up to "@lat,lon,zoom" or "data=…".
        var stopSegments: [String] = []
        var data: String?
        for segment in segments[(dirIndex + 1)...] {
            if segment.hasPrefix("data=") {
                data = String(segment.dropFirst("data=".count))
                break
            }
            if segment.hasPrefix("@") || segment.hasPrefix("am=") { continue }
            stopSegments.append(segment)
        }
        if stopSegments.last == "" { stopSegments.removeLast() } // trailing slash

        var stops = stopSegments.map { segment -> MapsLinkStop in
            let text = decode(segment)
            if text.isEmpty { return MapsLinkStop() }
            if let coordinate = coordinate(from: text) {
                return MapsLinkStop(query: nil, coordinate: coordinate)
            }
            return MapsLinkStop(query: text, coordinate: nil)
        }

        var travelMode: MapsTravelMode?
        if let data, let directions = DataBlob.directions(in: data) {
            travelMode = directions.travelMode
            // The data blob lists the same stops in the same order, often with
            // the exact coordinates of addresses. Only trust it if it lines up.
            if directions.stops.count == stops.count {
                for index in stops.indices {
                    if let coordinate = directions.stops[index] { stops[index].coordinate = coordinate }
                }
            } else if stops.isEmpty {
                stops = directions.stops.map { MapsLinkStop(query: nil, coordinate: $0) }
            }
        }

        guard stops.count >= 2 else { throw MapsLinkError.tooFewStops }
        return MapsLinkRoute(stops: stops, travelMode: travelMode)
    }

    // MARK: - Helpers

    /// `https://www.google.com/maps/dir/?api=1&origin=…&destination=…&waypoints=a|b&travelmode=walking`
    private static func parseAPILink(_ items: [URLQueryItem]) throws -> MapsLinkRoute {
        func value(_ name: String) -> String? {
            items.first { $0.name == name }?.value?.trimmingCharacters(in: .whitespaces)
        }
        func stop(_ text: String?) -> MapsLinkStop {
            guard let text, !text.isEmpty else { return MapsLinkStop() }
            if let coordinate = coordinate(from: text) { return MapsLinkStop(query: nil, coordinate: coordinate) }
            return MapsLinkStop(query: text, coordinate: nil)
        }
        guard let destination = value("destination"), !destination.isEmpty else { throw MapsLinkError.tooFewStops }
        var stops = [stop(value("origin"))]
        if let waypoints = value("waypoints"), !waypoints.isEmpty {
            stops += waypoints.split(separator: "|").map { stop(String($0)) }
        }
        stops.append(stop(destination))

        let modes: [String: MapsTravelMode] = ["driving": .driving, "bicycling": .cycling,
                                               "walking": .walking, "transit": .transit]
        return MapsLinkRoute(stops: stops, travelMode: value("travelmode").flatMap { modes[$0.lowercased()] })
    }

    private static func decode(_ segment: String) -> String {
        let spaced = segment.replacingOccurrences(of: "+", with: " ")
        return (spaced.removingPercentEncoding ?? spaced).trimmingCharacters(in: .whitespaces)
    }

    /// "47.4104094,18.895469" (latitude, longitude) → a coordinate.
    static func coordinate(from text: String) -> Coordinate? {
        let parts = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, let lat = Double(parts[0]), let lon = Double(parts[1]) else { return nil }
        return validCoordinate(latitude: lat, longitude: lon)
    }

    private static func validCoordinate(latitude: Double, longitude: Double) -> Coordinate? {
        guard (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        return Coordinate(latitude: latitude, longitude: longitude)
    }

    /// The `data=!4m10!4m9!1m5!…` part of a Maps link. Each `!` token is
    /// `<field><type><value>`; a token of type `m` is a group whose value is
    /// the number of tokens nested inside it.
    private enum DataBlob {
        struct Node {
            var field: Int
            var type: Character
            var value: String
            var children: [Node] = []
        }

        struct Directions {
            /// One entry per stop, in order; nil when the blob has no coordinate for it.
            var stops: [Coordinate?]
            var travelMode: MapsTravelMode?
        }

        static func directions(in data: String) -> Directions? {
            let tokens = data.split(separator: "!").compactMap(token)
            var index = 0
            let nodes = parse(tokens, &index, count: tokens.count)
            guard let node = findDirections(in: nodes) else { return nil }

            let stops = node.children.filter { $0.field == 1 && $0.type == "m" }.map { stop -> Coordinate? in
                guard let point = stop.children.first(where: { $0.field == 2 && $0.type == "m" }),
                      let lon = point.children.first(where: { $0.field == 1 && $0.type == "d" }).flatMap({ Double($0.value) }),
                      let lat = point.children.first(where: { $0.field == 2 && $0.type == "d" }).flatMap({ Double($0.value) })
                else { return nil }
                return validCoordinate(latitude: lat, longitude: lon)
            }
            let mode = node.children.first { $0.field == 3 && $0.type == "e" }.flatMap { node -> MapsTravelMode? in
                switch node.value {
                case "0": return .driving
                case "1": return .cycling
                case "2": return .walking
                case "3": return .transit
                default: return nil
                }
            }
            return Directions(stops: stops, travelMode: mode)
        }

        private static func token(_ raw: Substring) -> Node? {
            guard let typeIndex = raw.firstIndex(where: { !$0.isNumber }),
                  let field = Int(raw[..<typeIndex]) else { return nil }
            return Node(field: field, type: raw[typeIndex], value: String(raw[raw.index(after: typeIndex)...]))
        }

        private static func parse(_ tokens: [Node], _ index: inout Int, count: Int) -> [Node] {
            var result: [Node] = []
            let end = min(tokens.count, index + count)
            while index < end {
                var node = tokens[index]
                index += 1
                if node.type == "m", let nested = Int(node.value), nested > 0 {
                    node.children = parse(tokens, &index, count: min(nested, end - index))
                }
                result.append(node)
            }
            return result
        }

        /// The group that holds the stops (`!1m…` groups) and the travel mode (`!3e…`).
        private static func findDirections(in nodes: [Node]) -> Node? {
            for node in nodes where node.type == "m" {
                let hasStops = node.children.contains { $0.field == 1 && $0.type == "m" }
                let hasMode = node.children.contains { $0.field == 3 && $0.type == "e" }
                if hasStops && hasMode { return node }
                if let found = findDirections(in: node.children) { return found }
            }
            return nil
        }
    }
}
