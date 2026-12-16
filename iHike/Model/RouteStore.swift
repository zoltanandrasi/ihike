import Foundation
import Observation
import UniformTypeIdentifiers

extension UTType {
    /// GPX files. Declared in Config/Info.plist so the Files app and AirDrop
    /// offer "Open in iHike" for .gpx files.
    static let gpx = UTType(importedAs: "com.topografix.gpx", conformingTo: .xml)
}

/// A GPX file saved in the app's Documents/Routes folder.
struct SavedRoute: Identifiable, Hashable {
    let url: URL
    var id: URL { url }
    var name: String { url.deletingPathExtension().lastPathComponent }
}

/// A route that has been parsed and is ready to show.
struct LoadedRoute {
    let profile: ElevationProfile
    let matcher: RouteMatcher

    init(url: URL) throws {
        let gpx = try GPXParser.parse(contentsOf: url)
        profile = ElevationProfile(route: gpx)
        matcher = RouteMatcher(points: profile.points)
    }
}

/// Keeps imported GPX files in Documents/Routes. The folder is also visible in
/// the Files app under "On My iPhone › iHike".
@MainActor
@Observable
final class RouteStore {
    private(set) var routes: [SavedRoute] = []
    var importError: String?

    private let directory: URL

    init() {
        directory = URL.documentsDirectory.appending(path: "Routes", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        reload()
    }

    func reload() {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys)) ?? []
        routes = files
            .filter { $0.pathExtension.lowercased() == "gpx" }
            .map { url in (url, (try? url.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast) }
            .sorted { $0.1 > $1.1 }
            .map { SavedRoute(url: $0.0) }
    }

    /// Validates the GPX file, copies it into the app and returns the saved route.
    @discardableResult
    func importGPX(from source: URL) -> SavedRoute? {
        let accessing = source.startAccessingSecurityScopedResource()
        defer { if accessing { source.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: source)
            let gpx = try GPXParser.parse(data: data)
            let fileName = source.deletingPathExtension().lastPathComponent
            let destination = uniqueURL(for: Self.sanitized(gpx.name ?? fileName))
            try data.write(to: destination, options: .atomic)
            reload()
            return SavedRoute(url: destination)
        } catch {
            importError = error.localizedDescription
            return nil
        }
    }

    func delete(_ route: SavedRoute) {
        try? FileManager.default.removeItem(at: route.url)
        reload()
    }

    private func uniqueURL(for baseName: String) -> URL {
        var candidate = directory.appending(path: "\(baseName).gpx")
        var counter = 2
        while FileManager.default.fileExists(atPath: candidate.path(percentEncoded: false)) {
            candidate = directory.appending(path: "\(baseName) \(counter).gpx")
            counter += 1
        }
        return candidate
    }

    private static func sanitized(_ name: String) -> String {
        let cleaned = name
            .components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|").union(.newlines))
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "Route" : String(cleaned.prefix(80))
    }
}
