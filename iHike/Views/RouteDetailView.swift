import CoreLocation
import SwiftUI

struct RouteDetailView: View {
    let savedRoute: SavedRoute

    @Environment(LocationTracker.self) private var tracker
    @State private var route: LoadedRoute?
    @State private var loadError: String?
    @State private var match: RouteMatch?
    @State private var keepScreenOn = false

    /// Further than this from the route, we warn that the marker is only the nearest point.
    private let offRouteWarning = 100.0

    var body: some View {
        Group {
            if let route {
                content(route.profile)
            } else if let loadError {
                ContentUnavailableView("Can't open this route", systemImage: "exclamationmark.triangle",
                                       description: Text(loadError))
            } else {
                ProgressView()
            }
        }
        .navigationTitle(route?.profile.name ?? savedRoute.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    tracker.isTracking ? tracker.stop() : tracker.start()
                } label: {
                    Label(tracker.isTracking ? "Stop" : "Show my position",
                          systemImage: tracker.isTracking ? "location.fill" : "location")
                }
                .disabled(route == nil)
            }
        }
        .task(id: savedRoute) { await load() }
        .onChange(of: tracker.location) { _, location in updateMatch(location) }
        .onChange(of: tracker.isTracking) { _, tracking in if !tracking { match = nil } }
        .onChange(of: keepScreenOn) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
        .onDisappear {
            tracker.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    // MARK: - Content

    private func content(_ profile: ElevationProfile) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                summary(profile)
                ElevationChartView(profile: profile, position: match)
                positionCard(profile)
                Toggle("Keep screen on", isOn: $keepScreenOn)
                if !profile.markers.isEmpty {
                    checkpoints(profile)
                }
            }
            .padding()
        }
    }

    private func summary(_ profile: ElevationProfile) -> some View {
        HStack {
            StatView(title: "Distance", value: Format.km(profile.totalDistance))
            StatView(title: "Ascent", value: "↑ " + Format.m(profile.climb.ascent))
            StatView(title: "Descent", value: "↓ " + Format.m(profile.climb.descent))
            StatView(title: "Highest", value: Format.m(profile.maxElevation))
        }
    }

    @ViewBuilder
    private func positionCard(_ profile: ElevationProfile) -> some View {
        Group {
            if tracker.isDenied {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Location access is turned off for iHike.")
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        Link("Open Settings", destination: url)
                    }
                }
            } else if !tracker.isTracking {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Show where you are on the profile. GPS works without mobile data.")
                        .foregroundStyle(.secondary)
                    Button("Show my position") { tracker.start() }
                        .buttonStyle(.borderedProminent)
                }
            } else if let match {
                VStack(alignment: .leading, spacing: 10) {
                    if match.offRouteDistance > offRouteWarning {
                        Label("You are \(Format.km(match.offRouteDistance)) from the route. The marker shows the nearest point of the route.",
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .font(.subheadline)
                    }
                    let remaining = profile.climb(from: match.distanceAlongRoute, to: profile.totalDistance)
                    HStack {
                        StatView(title: "Walked", value: Format.km(match.distanceAlongRoute))
                        StatView(title: "To go", value: Format.km(profile.totalDistance - match.distanceAlongRoute))
                        StatView(title: "Elevation", value: Format.m(match.elevation))
                    }
                    HStack {
                        StatView(title: "Climb left", value: "↑ " + Format.m(remaining.ascent))
                        StatView(title: "Descent left", value: "↓ " + Format.m(remaining.descent))
                        StatView(title: "GPS accuracy",
                                 value: tracker.location.map { "± " + Format.m($0.horizontalAccuracy) } ?? "–")
                    }
                }
            } else {
                Label("Waiting for GPS…", systemImage: "location.magnifyingglass")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }

    private func checkpoints(_ profile: ElevationProfile) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Waypoints").font(.headline)
            ForEach(profile.markers) { marker in
                HStack {
                    Text(marker.name)
                    Spacer()
                    if let match, marker.distance > match.distanceAlongRoute {
                        Text("in " + Format.km(marker.distance - match.distanceAlongRoute))
                            .foregroundStyle(.blue)
                    }
                    Text(Format.km(marker.distance))
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 64, alignment: .trailing)
                    Text(Format.m(marker.elevation))
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 56, alignment: .trailing)
                }
                .font(.subheadline.monospacedDigit())
                Divider()
            }
        }
    }

    // MARK: - Logic

    private func load() async {
        let url = savedRoute.url
        do {
            route = try await Task.detached(priority: .userInitiated) { try LoadedRoute(url: url) }.value
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func updateMatch(_ location: CLLocation?) {
        guard let route, let location else { return }
        let position = Coordinate(latitude: location.coordinate.latitude,
                                  longitude: location.coordinate.longitude)
        match = route.matcher.match(position, hint: match?.distanceAlongRoute)
    }
}

private struct StatView: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
