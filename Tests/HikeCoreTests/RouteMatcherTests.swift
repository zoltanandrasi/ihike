import XCTest
@testable import HikeCore

final class RouteMatcherTests: XCTestCase {
    private let degreesPerMetre = 180 / (Double.pi * Geo.earthRadius)

    func testSnapsToStraightRoute() throws {
        let profile = ElevationProfile(route: northRoute(elevations: [100, 200, 300]))
        let matcher = RouteMatcher(points: profile.points)
        // 150 m north of the start, about 40 m east of the track.
        let position = Coordinate(latitude: 47 + 150 * degreesPerMetre, longitude: 19 + 40 * degreesPerMetre / cos(47 * .pi / 180))
        let match = try XCTUnwrap(matcher.match(position))
        XCTAssertEqual(match.distanceAlongRoute, 150, accuracy: 1)
        XCTAssertEqual(match.offRouteDistance, 40, accuracy: 1)
        XCTAssertEqual(match.elevation, 250, accuracy: 1)
    }

    func testBeforeStartAndAfterEnd() throws {
        let profile = ElevationProfile(route: northRoute(elevations: [100, 200, 300]))
        let matcher = RouteMatcher(points: profile.points)
        let before = try XCTUnwrap(matcher.match(Coordinate(latitude: 46.99, longitude: 19)))
        XCTAssertEqual(before.distanceAlongRoute, 0)
        let after = try XCTUnwrap(matcher.match(Coordinate(latitude: 47.5, longitude: 19)))
        XCTAssertEqual(after.distanceAlongRoute, profile.totalDistance, accuracy: 0.01)
    }

    func testOutAndBackUsesHint() throws {
        // North 500 m, then back south along the same line (a little to the east).
        let shift = 5 * degreesPerMetre / cos(47 * .pi / 180)
        var points: [TrackPoint] = (0...5).map {
            TrackPoint(coordinate: Coordinate(latitude: 47 + Double($0) * 100 * degreesPerMetre, longitude: 19), elevation: 100)
        }
        points += (0...5).reversed().map {
            TrackPoint(coordinate: Coordinate(latitude: 47 + Double($0) * 100 * degreesPerMetre, longitude: 19 + shift), elevation: 100)
        }
        let profile = ElevationProfile(route: GPXRoute(name: nil, points: points, waypoints: []))
        let matcher = RouteMatcher(points: profile.points)
        let position = Coordinate(latitude: 47 + 200 * degreesPerMetre, longitude: 19 + shift / 2)

        let outbound = try XCTUnwrap(matcher.match(position, hint: 150))
        XCTAssertEqual(outbound.distanceAlongRoute, 200, accuracy: 2)

        let inbound = try XCTUnwrap(matcher.match(position, hint: 750))
        XCTAssertEqual(inbound.distanceAlongRoute, 805, accuracy: 2)
    }

    func testSinglePointRoute() throws {
        let profile = ElevationProfile(route: northRoute(elevations: [100]))
        let match = try XCTUnwrap(RouteMatcher(points: profile.points).match(Coordinate(latitude: 47.001, longitude: 19)))
        XCTAssertEqual(match.distanceAlongRoute, 0)
        XCTAssertEqual(match.offRouteDistance, 111, accuracy: 1)
    }
}
