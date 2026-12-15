import XCTest
@testable import HikeCore

final class GPXParserTests: XCTestCase {
    func testParsesTrackPointsWaypointsAndName() throws {
        let gpx = """
        <?xml version="1.0" encoding="UTF-8"?>
        <gpx version="1.1" creator="test" xmlns="http://www.topografix.com/GPX/1/1">
          <metadata><name>OKT-13 test</name></metadata>
          <wpt lat="47.80" lon="19.00"><ele>400</ele><name>Stamp 1</name></wpt>
          <trk>
            <name>Track name</name>
            <trkseg>
              <trkpt lat="47.80" lon="19.00"><ele>400.5</ele></trkpt>
              <trkpt lat="47.81" lon="19.00"><ele>450</ele></trkpt>
            </trkseg>
            <trkseg>
              <trkpt lat=" 47.82 " lon="19.00"></trkpt>
            </trkseg>
          </trk>
        </gpx>
        """
        let route = try GPXParser.parse(data: Data(gpx.utf8))
        XCTAssertEqual(route.name, "OKT-13 test")
        XCTAssertEqual(route.points.count, 3)
        XCTAssertEqual(route.points[0].elevation, 400.5)
        XCTAssertEqual(route.points[2].coordinate.latitude, 47.82)
        XCTAssertNil(route.points[2].elevation)
        XCTAssertEqual(route.waypoints, [Waypoint(name: "Stamp 1",
                                                  coordinate: Coordinate(latitude: 47.80, longitude: 19.00),
                                                  elevation: 400)])
    }

    func testFallsBackToRoutePoints() throws {
        let gpx = """
        <gpx><rte><name>My route</name>
          <rtept lat="1" lon="2"><ele>10</ele></rtept>
          <rtept lat="1.001" lon="2"><ele>12</ele></rtept>
        </rte></gpx>
        """
        let route = try GPXParser.parse(data: Data(gpx.utf8))
        XCTAssertEqual(route.name, "My route")
        XCTAssertEqual(route.points.count, 2)
    }

    func testPrefixedElementNames() throws {
        let gpx = """
        <g:gpx xmlns:g="http://www.topografix.com/GPX/1/1"><g:trk><g:trkseg>
          <g:trkpt lat="1" lon="2"><g:ele>10</g:ele></g:trkpt>
        </g:trkseg></g:trk></g:gpx>
        """
        let route = try GPXParser.parse(data: Data(gpx.utf8))
        XCTAssertEqual(route.points.first?.elevation, 10)
    }

    func testRejectsFilesWithoutPoints() {
        XCTAssertThrowsError(try GPXParser.parse(data: Data("<gpx></gpx>".utf8))) { error in
            XCTAssertEqual(error as? GPXError, .noTrackPoints)
        }
        XCTAssertThrowsError(try GPXParser.parse(data: Data("not xml at all <".utf8)))
    }

    func testParsesSampleFile() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Samples/sample-hike.gpx")
        let route = try GPXParser.parse(contentsOf: url)
        XCTAssertGreaterThan(route.points.count, 100)
        XCTAssertFalse(route.waypoints.isEmpty)
        let profile = ElevationProfile(route: route)
        XCTAssertEqual(profile.markers.count, route.waypoints.count)
    }
}
