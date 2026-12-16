import Charts
import SwiftUI

/// Elevation over distance, with waypoints and the hiker's position.
struct ElevationChartView: View {
    let profile: ElevationProfile
    /// Where the hiker is on the route, if known.
    var position: RouteMatch?

    @State private var selectedKm: Double?

    private var points: [ProfilePoint] { profile.chartPoints() }

    private var yDomain: ClosedRange<Double> {
        let padding = max(20, (profile.maxElevation - profile.minElevation) * 0.12)
        let lower = ((profile.minElevation - padding) / 50).rounded(.down) * 50
        let upper = ((profile.maxElevation + padding) / 50).rounded(.up) * 50
        return lower...max(upper, lower + 50)
    }

    private var totalKm: Double { max(profile.totalDistance / 1000, 0.01) }

    /// Names near either end of the route are drawn towards the middle of the
    /// chart, so they aren't cut off at its edges.
    private func labelPosition(for marker: ProfileMarker) -> AnnotationPosition {
        let fraction = marker.distance / max(profile.totalDistance, 1)
        if fraction > 0.85 { return .topLeading }
        if fraction < 0.15 { return .topTrailing }
        return .top
    }

    var body: some View {
        let domain = yDomain
        Chart {
            ForEach(points) { point in
                AreaMark(
                    x: .value("Distance", point.distance / 1000),
                    yStart: .value("Base", domain.lowerBound),
                    yEnd: .value("Elevation", point.elevation)
                )
                .foregroundStyle(
                    LinearGradient(colors: [Color.green.opacity(0.6), Color.green.opacity(0.12)],
                                   startPoint: .top, endPoint: .bottom)
                )
                LineMark(
                    x: .value("Distance", point.distance / 1000),
                    y: .value("Elevation", point.elevation)
                )
                .foregroundStyle(Color(red: 0.1, green: 0.45, blue: 0.2))
                .lineStyle(StrokeStyle(lineWidth: 1.5))
            }

            ForEach(profile.markers) { marker in
                PointMark(
                    x: .value("Distance", marker.distance / 1000),
                    y: .value("Elevation", marker.elevation)
                )
                .symbolSize(30)
                .foregroundStyle(Color.brown)
                .annotation(position: labelPosition(for: marker), spacing: 6,
                            overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                    // A faint backdrop keeps the name readable where the route line crosses it.
                    Text(marker.name)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.horizontal, 2)
                        .background(Color(uiColor: .systemBackground).opacity(0.75),
                                    in: RoundedRectangle(cornerRadius: 3))
                }
            }

            if let position {
                let km = position.distanceAlongRoute / 1000
                // The part of the route already walked.
                RectangleMark(
                    xStart: .value("Start", 0.0),
                    xEnd: .value("Position", km),
                    yStart: .value("Base", domain.lowerBound),
                    yEnd: .value("Top", domain.upperBound)
                )
                .foregroundStyle(Color.blue.opacity(0.08))

                RuleMark(x: .value("Position", km))
                    .foregroundStyle(Color.blue.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))

                PointMark(
                    x: .value("Position", km),
                    y: .value("Elevation", position.elevation)
                )
                .symbolSize(160)
                .foregroundStyle(Color.blue)
                // Below the dot, inside the filled area, so it never covers the
                // waypoint names, which sit above their points.
                .annotation(position: .bottom, spacing: 6,
                            overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                    Text("You")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.blue, in: Capsule())
                }
            }

            if let selectedKm {
                RuleMark(x: .value("Selected", selectedKm))
                    .foregroundStyle(Color.gray.opacity(0.6))
                    .annotation(position: .top, spacing: 0,
                                overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        let elevation = profile.elevation(atDistance: selectedKm * 1000)
                        Text("\(Format.km(selectedKm * 1000))  ·  \(Format.m(elevation))")
                            .font(.caption.monospacedDigit())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 6))
                    }
            }
        }
        .chartXScale(domain: 0...totalKm)
        .chartYScale(domain: domain)
        .chartXAxisLabel("km")
        .chartYAxisLabel("m")
        .chartXSelection(value: $selectedKm)
        .frame(height: 260)
    }
}
