import Foundation

/// A latitude/longitude pair in degrees. Kept free of CoreLocation so the
/// route logic can be unit-tested on any platform.
struct Coordinate: Equatable, Hashable {
    var latitude: Double
    var longitude: Double
}

enum Geo {
    static let earthRadius = 6_371_000.0 // metres

    /// Great-circle distance in metres (haversine formula).
    static func distance(_ a: Coordinate, _ b: Coordinate) -> Double {
        let lat1 = a.latitude * .pi / 180
        let lat2 = b.latitude * .pi / 180
        let dLat = lat2 - lat1
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * earthRadius * asin(min(1, sqrt(h)))
    }

    /// Projects `point` to a local flat x/y plane (metres) centred on `origin`.
    /// Accurate enough for the few hundred metres around a hiker.
    static func localXY(_ point: Coordinate, origin: Coordinate) -> (x: Double, y: Double) {
        let metresPerDegree = earthRadius * .pi / 180
        let x = (point.longitude - origin.longitude) * metresPerDegree * cos(origin.latitude * .pi / 180)
        let y = (point.latitude - origin.latitude) * metresPerDegree
        return (x, y)
    }

    /// Adds points along straight stretches so no two neighbours are more than
    /// `maxSpacing` metres apart. The original points are all kept.
    static func densified(_ points: [Coordinate], maxSpacing: Double) -> [Coordinate] {
        guard maxSpacing > 0, var previous = points.first else { return points }
        var result = [previous]
        for point in points.dropFirst() {
            let gap = distance(previous, point)
            let pieces = Int((gap / maxSpacing).rounded(.up))
            if pieces > 1 {
                for step in 1..<pieces {
                    let t = Double(step) / Double(pieces)
                    result.append(Coordinate(latitude: previous.latitude + (point.latitude - previous.latitude) * t,
                                             longitude: previous.longitude + (point.longitude - previous.longitude) * t))
                }
            }
            if gap > 0 { result.append(point) }
            previous = point
        }
        return result
    }
}
