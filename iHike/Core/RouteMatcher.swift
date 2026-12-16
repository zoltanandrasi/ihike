import Foundation

/// Where a GPS position falls on the route.
struct RouteMatch: Equatable {
    /// Distance from the route start to the closest point on the route, in metres.
    var distanceAlongRoute: Double
    /// How far the position is from the route, in metres.
    var offRouteDistance: Double
    /// Elevation of the route at the matched point.
    var elevation: Double
}

/// Snaps GPS positions onto the route polyline.
///
/// Routes often pass the same place twice (out-and-back sections, loops).
/// When a `hint` (the previous distance along the route) is given, the matcher
/// prefers the pass closest to it, so the marker doesn't jump around.
struct RouteMatcher {
    /// How much further (in metres) another pass of the route may be than the
    /// closest one and still be considered, when a hint is given.
    static let passTolerance = 30.0

    let points: [ProfilePoint]

    func match(_ position: Coordinate, hint: Double? = nil) -> RouteMatch? {
        guard let first = points.first else { return nil }
        guard points.count > 1 else {
            return RouteMatch(distanceAlongRoute: 0,
                              offRouteDistance: Geo.distance(position, first.coordinate),
                              elevation: first.elevation)
        }

        // Closest point on every segment.
        var candidates: [RouteMatch] = []
        candidates.reserveCapacity(points.count - 1)
        for index in 0..<(points.count - 1) {
            let a = points[index], b = points[index + 1]
            let pa = Geo.localXY(a.coordinate, origin: position)
            let pb = Geo.localXY(b.coordinate, origin: position)
            let dx = pb.x - pa.x, dy = pb.y - pa.y
            let lengthSquared = dx * dx + dy * dy
            var t = 0.0
            if lengthSquared > 0 {
                t = max(0, min(1, -(pa.x * dx + pa.y * dy) / lengthSquared))
            }
            let x = pa.x + t * dx, y = pa.y + t * dy
            candidates.append(RouteMatch(
                distanceAlongRoute: a.distance + t * (b.distance - a.distance),
                offRouteDistance: (x * x + y * y).squareRoot(),
                elevation: a.elevation + t * (b.elevation - a.elevation)
            ))
        }

        guard let best = candidates.min(by: { $0.offRouteDistance < $1.offRouteDistance }) else { return nil }
        guard let hint else { return best }

        // Each separate pass of the route near the position shows up as a local
        // minimum of the distance. Pick the pass closest to where we were before.
        let limit = best.offRouteDistance + Self.passTolerance
        var passes: [RouteMatch] = []
        for (index, candidate) in candidates.enumerated() where candidate.offRouteDistance <= limit {
            let previous = index > 0 ? candidates[index - 1].offRouteDistance : .infinity
            let next = index < candidates.count - 1 ? candidates[index + 1].offRouteDistance : .infinity
            if candidate.offRouteDistance <= previous && candidate.offRouteDistance <= next {
                passes.append(candidate)
            }
        }
        return passes.min(by: { abs($0.distanceAlongRoute - hint) < abs($1.distanceAlongRoute - hint) }) ?? best
    }
}
