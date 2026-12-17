import Foundation

/// Writes a route as a GPX 1.1 file, so routes built inside the app are stored
/// and opened exactly like imported GPX files.
enum GPXWriter {
    static func data(for route: GPXRoute) -> Data {
        var xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <gpx version="1.1" creator="iHike" xmlns="http://www.topografix.com/GPX/1/1">

        """
        if let name = route.name {
            xml += "  <metadata><name>\(escaped(name))</name></metadata>\n"
        }
        for waypoint in route.waypoints {
            xml += "  <wpt \(attributes(waypoint.coordinate))>"
            if let elevation = waypoint.elevation { xml += "<ele>\(number(elevation, 1))</ele>" }
            xml += "<name>\(escaped(waypoint.name))</name></wpt>\n"
        }
        xml += "  <trk>\n"
        if let name = route.name { xml += "    <name>\(escaped(name))</name>\n" }
        xml += "    <trkseg>\n"
        for point in route.points {
            xml += "      <trkpt \(attributes(point.coordinate))>"
            if let elevation = point.elevation { xml += "<ele>\(number(elevation, 1))</ele>" }
            xml += "</trkpt>\n"
        }
        xml += "    </trkseg>\n  </trk>\n</gpx>\n"
        return Data(xml.utf8)
    }

    private static func attributes(_ coordinate: Coordinate) -> String {
        "lat=\"\(number(coordinate.latitude, 7))\" lon=\"\(number(coordinate.longitude, 7))\""
    }

    private static func number(_ value: Double, _ decimals: Int) -> String {
        String(format: "%.\(decimals)f", value)
    }

    private static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
