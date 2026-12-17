import XCTest
@testable import HikeCore

final class GoogleMapsLinkTests: XCTestCase {
    func testParsesDirectionsLinkWithAddressAndCoordinate() throws {
        let url = URL(string: "https://www.google.com/maps/dir/%C3%89rd,+Ribiszke+utca+13,+2030+Magyarorsz%C3%A1g/47.4104094,18.895469/@47.40992,18.8923029,18z/data=!3m1!4b1!4m10!4m9!1m5!1m1!1s0x4741e1a3f52b12ab:0x9cb6b6a524889f3d!2m2!1d18.8917118!2d47.4095171!1m1!4e1!3e0")!
        let route = try GoogleMapsLink.parse(url)
        XCTAssertEqual(route.stops.count, 2)
        XCTAssertEqual(route.stops[0].query, "Érd, Ribiszke utca 13, 2030 Magyarország")
        XCTAssertEqual(route.stops[0].coordinate, Coordinate(latitude: 47.4095171, longitude: 18.8917118))
        XCTAssertNil(route.stops[1].query)
        XCTAssertEqual(route.stops[1].coordinate, Coordinate(latitude: 47.4104094, longitude: 18.895469))
        XCTAssertEqual(route.travelMode, .driving)
    }

    func testWalkingModeAndThreeStops() throws {
        let url = URL(string: "https://www.google.com/maps/dir/A+village/B+peak/C+hut/@47.5,19,12z/data=!4m20!4m19!1m5!1m1!1s0x1:0x2!2m2!1d19.1!2d47.6!1m5!1m1!1s0x3:0x4!2m2!1d19.2!2d47.7!1m5!1m1!1s0x5:0x6!2m2!1d19.3!2d47.8!3e2?entry=ttu")!
        let route = try GoogleMapsLink.parse(url)
        XCTAssertEqual(route.stops.map(\.query), ["A village", "B peak", "C hut"])
        XCTAssertEqual(route.stops[2].coordinate, Coordinate(latitude: 47.8, longitude: 19.3))
        XCTAssertEqual(route.travelMode, .walking)
    }

    func testEmptyStopIsCurrentLocation() throws {
        let url = URL(string: "https://www.google.com/maps/dir//Dobog%C3%B3k%C5%91/@47.7,18.9,12z")!
        let route = try GoogleMapsLink.parse(url)
        XCTAssertTrue(route.stops[0].isCurrentLocation)
        XCTAssertEqual(route.stops[1].query, "Dobogókő")
    }

    func testAPILink() throws {
        let url = URL(string: "https://www.google.com/maps/dir/?api=1&origin=47.1,19.1&destination=Visegr%C3%A1d&waypoints=47.2,19.2%7CPilisszentkereszt&travelmode=walking")!
        let route = try GoogleMapsLink.parse(url)
        XCTAssertEqual(route.stops.count, 4)
        XCTAssertEqual(route.stops[0].coordinate, Coordinate(latitude: 47.1, longitude: 19.1))
        XCTAssertEqual(route.stops[2].query, "Pilisszentkereszt")
        XCTAssertEqual(route.stops[3].query, "Visegrád")
        XCTAssertEqual(route.travelMode, .walking)
    }

    /// What a maps.app.goo.gl link shared from the Google Maps iPhone app opens as.
    func testLegacySaddrDaddrLink() throws {
        let url = URL(string: "https://www.google.com/maps?geocode=Ff1l0wIdoTogASl9mr0Ko-FBRzEtb8f5vkFUig%3D%3D;FTps0wIdAFQgAQ%3D%3D&daddr=47.4102342,18.8958725&saddr=%C3%89rd,+PENNY+%C3%89rd+II,+Bajcsy-Zsilinszky+%C3%BAt-135&dirflg=wf&ftid=0x4741e1a30abd9a7d:0x8a5441bef9c76f2d&g_st=ic")!
        let route = try GoogleMapsLink.parse(url)
        XCTAssertEqual(route.stops.count, 2)
        XCTAssertEqual(route.stops[0].query, "Érd, PENNY Érd II, Bajcsy-Zsilinszky út-135")
        XCTAssertEqual(route.stops[0].coordinate, Coordinate(latitude: 47.408637, longitude: 18.889377))
        XCTAssertEqual(route.stops[1].coordinate, Coordinate(latitude: 47.410234, longitude: 18.895872))
        XCTAssertEqual(route.travelMode, .walking)
    }

    func testLegacyLinkWithSeveralDestinations() throws {
        let url = URL(string: "https://maps.google.com/maps?saddr=47.1,19.1&daddr=Dobog%C3%B3k%C5%91+to:47.3,19.3")!
        let route = try GoogleMapsLink.parse(url)
        XCTAssertEqual(route.stops.count, 3)
        XCTAssertEqual(route.stops[1].query, "Dobogókő")
        XCTAssertEqual(route.stops[2].coordinate, Coordinate(latitude: 47.3, longitude: 19.3))
        XCTAssertNil(route.travelMode)
    }

    func testRejectsPlaceAndOtherLinks() {
        XCTAssertThrowsError(try GoogleMapsLink.parse(URL(string: "https://www.google.com/maps/place/Dobog%C3%B3k%C5%91/@47.7,18.9,12z")!)) {
            XCTAssertEqual($0 as? MapsLinkError, .notDirections)
        }
        XCTAssertThrowsError(try GoogleMapsLink.parse(URL(string: "https://example.com/maps/dir/a/b")!)) {
            XCTAssertEqual($0 as? MapsLinkError, .notGoogleMaps)
        }
    }

    func testConsentPageIsUnwrapped() throws {
        let url = URL(string: "https://consent.google.com/m?continue=https://www.google.com/maps/dir/47.1,19.1/47.2,19.2/%3Fg_st%3Dic&gl=HU")!
        let route = try GoogleMapsLink.parse(url)
        XCTAssertEqual(route.stops.map(\.coordinate), [Coordinate(latitude: 47.1, longitude: 19.1),
                                                       Coordinate(latitude: 47.2, longitude: 19.2)])
    }

    func testFindsLinkInSharedText() {
        let url = GoogleMapsLink.firstURL(in: "Route to Dobogókő\nhttps://maps.app.goo.gl/AbCdEf123 ")
        XCTAssertEqual(url?.absoluteString, "https://maps.app.goo.gl/AbCdEf123")
        XCTAssertTrue(GoogleMapsLink.isShortLink(url!))
        XCTAssertNil(GoogleMapsLink.firstURL(in: "no link here"))
    }

    func testDensifiedKeepsSpacing() {
        let a = Coordinate(latitude: 47.0, longitude: 19.0)
        let b = Coordinate(latitude: 47.001, longitude: 19.0) // ~111 m
        let points = Geo.densified([a, b], maxSpacing: 30)
        XCTAssertEqual(points.count, 5)
        XCTAssertEqual(points.first, a)
        XCTAssertEqual(points.last, b)
    }

    func testWrittenGPXParsesBack() throws {
        let route = GPXRoute(name: "Érd & back",
                             points: [TrackPoint(coordinate: Coordinate(latitude: 47.4, longitude: 18.9), elevation: 120.5),
                                      TrackPoint(coordinate: Coordinate(latitude: 47.41, longitude: 18.91), elevation: 130)],
                             waypoints: [Waypoint(name: "Start <home>", coordinate: Coordinate(latitude: 47.4, longitude: 18.9), elevation: nil)])
        let parsed = try GPXParser.parse(data: GPXWriter.data(for: route))
        XCTAssertEqual(parsed, route)
    }
}
