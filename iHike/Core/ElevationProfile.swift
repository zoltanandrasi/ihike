import Foundation

/// One point of the elevation profile: how far along the route it is and how high.
struct ProfilePoint: Identifiable, Equatable {
    let id: Int
    let coordinate: Coordinate
    /// Distance from the start of the route, in metres.
    let distance: Double
    /// Elevation in metres. Missing GPX elevations are interpolated from neighbours.
    let elevation: Double
}

/// A named waypoint placed on the profile (e.g. a stamping point, a peak, a village).
struct ProfileMarker: Identifiable, Equatable {
    let id: Int
    let name: String
    let distance: Double
    let elevation: Double
}

/// Total climb and descent between two points of the route.
struct ClimbStats: Equatable {
    var ascent: Double
    var descent: Double
}

/// The elevation-over-distance profile of a route, plus its summary numbers.
struct ElevationProfile {
    /// Elevation changes smaller than this are treated as GPS/DEM noise when
    /// summing ascent and descent.
    static let climbThreshold = 5.0

    /// Waypoints further than this from the track are not shown on the profile.
    static let markerMaxOffset = 250.0

    let name: String?
    let points: [ProfilePoint]
    let markers: [ProfileMarker]
    let hasElevation: Bool

    var totalDistance: Double { points.last?.distance ?? 0 }
    let minElevation: Double
    let maxElevation: Double
    let climb: ClimbStats

    init(route: GPXRoute) {
        name = route.name
        let elevations = Self.fillMissing(route.points.map(\.elevation))
        hasElevation = route.points.contains { $0.elevation != nil }

        var result: [ProfilePoint] = []
        result.reserveCapacity(route.points.count)
        var distance = 0.0
        for (index, point) in route.points.enumerated() {
            if index > 0 {
                distance += Geo.distance(route.points[index - 1].coordinate, point.coordinate)
            }
            result.append(ProfilePoint(id: index, coordinate: point.coordinate,
                                       distance: distance, elevation: elevations[index]))
        }
        points = result
        minElevation = elevations.min() ?? 0
        maxElevation = elevations.max() ?? 0
        climb = Self.climb(of: elevations)

        let matcher = RouteMatcher(points: result)
        var placed: [ProfileMarker] = []
        for waypoint in route.waypoints {
            guard let match = matcher.match(waypoint.coordinate),
                  match.offRouteDistance <= Self.markerMaxOffset else { continue }
            placed.append(ProfileMarker(id: placed.count, name: waypoint.name,
                                        distance: match.distanceAlongRoute,
                                        elevation: match.elevation))
        }
        markers = placed.sorted { $0.distance < $1.distance }
    }

    /// Elevation at a given distance along the route, linearly interpolated.
    func elevation(atDistance distance: Double) -> Double {
        guard let first = points.first else { return 0 }
        if distance <= first.distance { return first.elevation }
        guard let last = points.last, distance < last.distance else { return points.last?.elevation ?? 0 }
        let upper = indexOfFirstPoint(atOrAfter: distance)
        let a = points[upper - 1], b = points[upper]
        let span = b.distance - a.distance
        guard span > 0 else { return b.elevation }
        return a.elevation + (b.elevation - a.elevation) * (distance - a.distance) / span
    }

    /// Ascent and descent between two distances along the route.
    func climb(from start: Double, to end: Double) -> ClimbStats {
        let lower = max(0, min(start, end)), upper = min(totalDistance, max(start, end))
        guard upper > lower else { return ClimbStats(ascent: 0, descent: 0) }
        var elevations = [elevation(atDistance: lower)]
        elevations += points.lazy.filter { $0.distance > lower && $0.distance < upper }.map(\.elevation)
        elevations.append(elevation(atDistance: upper))
        return Self.climb(of: elevations)
    }

    /// A thinned-out copy of the points for drawing. Keeps the highest and lowest
    /// point of each bucket so peaks and valleys don't disappear.
    func chartPoints(maxCount: Int = 600) -> [ProfilePoint] {
        guard points.count > maxCount, maxCount >= 4 else { return points }
        let inner = points.count - 2
        let buckets = maxCount / 2 - 1
        var result = [points[0]]
        for bucketIndex in 0..<buckets {
            let start = 1 + bucketIndex * inner / buckets
            let end = 1 + (bucketIndex + 1) * inner / buckets
            guard end > start else { continue }
            let bucket = points[start..<end]
            if let lo = bucket.min(by: { $0.elevation < $1.elevation }),
               let hi = bucket.max(by: { $0.elevation < $1.elevation }) {
                if lo.id == hi.id { result.append(lo) } else { result += lo.id < hi.id ? [lo, hi] : [hi, lo] }
            }
        }
        result.append(points[points.count - 1])
        return result
    }

    // MARK: - Helpers

    private func indexOfFirstPoint(atOrAfter distance: Double) -> Int {
        var low = 0, high = points.count - 1
        while low < high {
            let mid = (low + high) / 2
            if points[mid].distance < distance { low = mid + 1 } else { high = mid }
        }
        return low
    }

    static func climb(of elevations: [Double]) -> ClimbStats {
        guard var anchor = elevations.first else { return ClimbStats(ascent: 0, descent: 0) }
        var stats = ClimbStats(ascent: 0, descent: 0)
        for elevation in elevations.dropFirst() {
            let delta = elevation - anchor
            if abs(delta) >= climbThreshold {
                if delta > 0 { stats.ascent += delta } else { stats.descent -= delta }
                anchor = elevation
            }
        }
        // Count the final partial step so short routes aren't reported as flat.
        if let last = elevations.last, last != anchor {
            let delta = last - anchor
            if delta > 0 { stats.ascent += delta } else { stats.descent -= delta }
        }
        return stats
    }

    static func fillMissing(_ values: [Double?]) -> [Double] {
        let known = values.enumerated().compactMap { index, value in value.map { (index, $0) } }
        guard let firstKnown = known.first else { return values.map { _ in 0 } }
        var result = [Double](repeating: firstKnown.1, count: values.count)
        var previous = firstKnown
        for (index, value) in known {
            result[index] = value
            if index - previous.0 > 1 {
                for gap in (previous.0 + 1)..<index {
                    let t = Double(gap - previous.0) / Double(index - previous.0)
                    result[gap] = previous.1 + (value - previous.1) * t
                }
            }
            previous = (index, value)
        }
        if let lastKnown = known.last, lastKnown.0 < values.count - 1 {
            for index in (lastKnown.0 + 1)..<values.count { result[index] = lastKnown.1 }
        }
        return result
    }
}
