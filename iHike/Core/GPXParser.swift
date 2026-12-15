import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// A single point of a GPX track or route.
struct TrackPoint: Equatable {
    var coordinate: Coordinate
    var elevation: Double?
}

/// A named GPX waypoint (`<wpt>`), e.g. a stamping point or a peak.
struct Waypoint: Equatable {
    var name: String
    var coordinate: Coordinate
    var elevation: Double?
}

/// The content of a GPX file that iHike cares about.
struct GPXRoute: Equatable {
    var name: String?
    var points: [TrackPoint]
    var waypoints: [Waypoint]
}

enum GPXError: Error, LocalizedError, Equatable {
    case invalidXML(String)
    case noTrackPoints

    var errorDescription: String? {
        switch self {
        case .invalidXML(let reason):
            return "The file is not a valid GPX file (\(reason))."
        case .noTrackPoints:
            return "The GPX file contains no track or route points."
        }
    }
}

/// Parses GPX 1.0 / 1.1 files. Track points (`<trkpt>`) are used when present,
/// otherwise route points (`<rtept>`). All track segments are joined in order.
enum GPXParser {
    static func parse(data: Data) throws -> GPXRoute {
        let delegate = Delegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse() else {
            let reason = parser.parserError?.localizedDescription ?? "unknown error"
            throw GPXError.invalidXML(reason)
        }
        let points = delegate.trackPoints.isEmpty ? delegate.routePoints : delegate.trackPoints
        guard !points.isEmpty else { throw GPXError.noTrackPoints }
        return GPXRoute(
            name: delegate.metadataName ?? delegate.trackName ?? delegate.routeName,
            points: points,
            waypoints: delegate.waypoints
        )
    }

    static func parse(contentsOf url: URL) throws -> GPXRoute {
        try parse(data: Data(contentsOf: url))
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        var trackPoints: [TrackPoint] = []
        var routePoints: [TrackPoint] = []
        var waypoints: [Waypoint] = []
        var metadataName: String?
        var trackName: String?
        var routeName: String?

        private var stack: [String] = []
        private var text = ""
        private var current: (kind: String, coordinate: Coordinate, elevation: Double?, name: String?)?

        private static func localName(_ name: String) -> String {
            if let colon = name.lastIndex(of: ":") {
                return String(name[name.index(after: colon)...])
            }
            return name
        }

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                    qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            let name = Self.localName(elementName)
            stack.append(name)
            text = ""
            if name == "trkpt" || name == "rtept" || name == "wpt",
               let lat = attributeDict["lat"].flatMap({ Double($0.trimmingCharacters(in: .whitespaces)) }),
               let lon = attributeDict["lon"].flatMap({ Double($0.trimmingCharacters(in: .whitespaces)) }) {
                current = (name, Coordinate(latitude: lat, longitude: lon), nil, nil)
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            text += string
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
                    qualifiedName qName: String?) {
            let name = Self.localName(elementName)
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let parent = stack.count >= 2 ? stack[stack.count - 2] : nil

            switch name {
            case "ele":
                if current != nil { current?.elevation = Double(value) }
            case "name" where !value.isEmpty:
                if current != nil {
                    current?.name = value
                } else if parent == "metadata", metadataName == nil {
                    metadataName = value
                } else if parent == "trk", trackName == nil {
                    trackName = value
                } else if parent == "rte", routeName == nil {
                    routeName = value
                } else if parent == "gpx", metadataName == nil {
                    metadataName = value // GPX 1.0 puts the name directly under <gpx>
                }
            case "trkpt", "rtept", "wpt":
                if let point = current, point.kind == name {
                    switch name {
                    case "trkpt":
                        trackPoints.append(TrackPoint(coordinate: point.coordinate, elevation: point.elevation))
                    case "rtept":
                        routePoints.append(TrackPoint(coordinate: point.coordinate, elevation: point.elevation))
                    default:
                        waypoints.append(Waypoint(name: point.name ?? "Waypoint",
                                                  coordinate: point.coordinate,
                                                  elevation: point.elevation))
                    }
                }
                current = nil
            default:
                break
            }
            if !stack.isEmpty { stack.removeLast() }
            text = ""
        }
    }
}
