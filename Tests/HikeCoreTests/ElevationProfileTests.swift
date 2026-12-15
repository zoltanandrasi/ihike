import XCTest
@testable import HikeCore

/// Builds a straight north-bound route: one point every `step` metres.
func northRoute(elevations: [Double?], step: Double = 100, waypoints: [Waypoint] = []) -> GPXRoute {
    let degreesPerMetre = 180 / (Double.pi * Geo.earthRadius)
    let points = elevations.enumerated().map { index, elevation in
        TrackPoint(coordinate: Coordinate(latitude: 47 + Double(index) * step * degreesPerMetre, longitude: 19),
                   elevation: elevation)
    }
    return GPXRoute(name: "test", points: points, waypoints: waypoints)
}

final class ElevationProfileTests: XCTestCase {
    func testHaversine() {
        let a = Coordinate(latitude: 47, longitude: 19)
        let b = Coordinate(latitude: 48, longitude: 19)
        XCTAssertEqual(Geo.distance(a, b), 111_195, accuracy: 5)
        XCTAssertEqual(Geo.distance(a, a), 0)
    }

    func testDistancesAndSummary() {
        let profile = ElevationProfile(route: northRoute(elevations: [100, 120, 160, 150, 200]))
        XCTAssertEqual(profile.points.map(\.distance).last!, 400, accuracy: 0.5)
        XCTAssertEqual(profile.totalDistance, 400, accuracy: 0.5)
        XCTAssertEqual(profile.minElevation, 100)
        XCTAssertEqual(profile.maxElevation, 200)
        XCTAssertEqual(profile.climb, ClimbStats(ascent: 110, descent: 10))
    }

    func testSmallWigglesAreIgnored() {
        let stats = ElevationProfile.climb(of: [100, 101, 100, 102, 101, 100, 130])
        XCTAssertEqual(stats, ClimbStats(ascent: 30, descent: 0))
    }

    func testMissingElevationsAreInterpolated() {
        XCTAssertEqual(ElevationProfile.fillMissing([nil, 100, nil, nil, 130, nil]),
                       [100, 100, 110, 120, 130, 130])
        XCTAssertEqual(ElevationProfile.fillMissing([nil, nil]), [0, 0])
        XCTAssertFalse(ElevationProfile(route: northRoute(elevations: [nil, nil])).hasElevation)
    }

    func testElevationAtDistance() {
        let profile = ElevationProfile(route: northRoute(elevations: [100, 200, 100]))
        XCTAssertEqual(profile.elevation(atDistance: -5), 100)
        XCTAssertEqual(profile.elevation(atDistance: 50), 150, accuracy: 0.5)
        XCTAssertEqual(profile.elevation(atDistance: 150), 150, accuracy: 0.5)
        XCTAssertEqual(profile.elevation(atDistance: 1_000), 100)
    }

    func testClimbBetweenDistances() {
        let profile = ElevationProfile(route: northRoute(elevations: [100, 200, 100, 300]))
        let rest = profile.climb(from: 150, to: profile.totalDistance)
        XCTAssertEqual(rest.ascent, 200, accuracy: 1)
        XCTAssertEqual(rest.descent, 50, accuracy: 1)
    }

    func testWaypointsBecomeMarkers() {
        let degreesPerMetre = 180 / (Double.pi * Geo.earthRadius)
        let near = Waypoint(name: "Peak", coordinate: Coordinate(latitude: 47 + 200 * degreesPerMetre, longitude: 19.0005),
                            elevation: nil)
        let far = Waypoint(name: "Far away", coordinate: Coordinate(latitude: 47.5, longitude: 19), elevation: nil)
        let profile = ElevationProfile(route: northRoute(elevations: [100, 150, 200, 150], waypoints: [far, near]))
        XCTAssertEqual(profile.markers.count, 1)
        XCTAssertEqual(profile.markers[0].name, "Peak")
        XCTAssertEqual(profile.markers[0].distance, 200, accuracy: 1)
        XCTAssertEqual(profile.markers[0].elevation, 200, accuracy: 1)
    }

    func testChartPointsKeepPeaks() {
        var elevations: [Double?] = Array(repeating: 100, count: 5_000)
        elevations[2_345] = 999
        let profile = ElevationProfile(route: northRoute(elevations: elevations, step: 10))
        let thinned = profile.chartPoints(maxCount: 300)
        XCTAssertLessThanOrEqual(thinned.count, 300)
        XCTAssertEqual(thinned.first, profile.points.first)
        XCTAssertEqual(thinned.last, profile.points.last)
        XCTAssertTrue(thinned.contains { $0.elevation == 999 })
        XCTAssertEqual(thinned.map(\.id), thinned.map(\.id).sorted())
    }
}
