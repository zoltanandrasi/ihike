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

/// Keeps imported GPX files in Application Support/Routes.
///
/// The routes are deliberately not in Documents: an app's Documents folder shows
/// up in the Files app, and the file picker then opens in that (iHike) folder
/// instead of where the user's GPX files are.
@MainActor
@Observable
final class RouteStore {
    private(set) var routes: [SavedRoute] = []
    private(set) var isImporting = false
    var importError: String?
    /// Shown once after a route was rebuilt from a Google Maps link.
    var importNotice: String?

    private let directory: URL

    init() {
        directory = URL.applicationSupportDirectory.appending(path: "Routes", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        Self.moveLegacyRoutes(to: directory)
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
    /// Reading and parsing run off the main thread, because a file in iCloud
    /// Drive may first have to be downloaded.
    func importGPX(from source: URL) async -> SavedRoute? {
        isImporting = true
        defer { isImporting = false }
        let directory = directory
        do {
            let destination = try await Task.detached(priority: .userInitiated) {
                try Self.copyValidGPX(from: source, into: directory)
            }.value
            reload()
            return SavedRoute(url: destination)
        } catch {
            importError = error.localizedDescription
            return nil
        }
    }

    /// Rebuilds a route from a Google Maps directions link (see `MapsLinkImporter`)
    /// and saves it as a GPX file, like an imported one.
    func importMapsLink(_ text: String) async -> SavedRoute? {
        isImporting = true
        defer { isImporting = false }
        let directory = directory
        do {
            let result = try await MapsLinkImporter.importRoute(from: text)
            let destination = try await Task.detached(priority: .userInitiated) {
                let url = Self.uniqueURL(for: Self.sanitized(result.route.name ?? "Route"), in: directory)
                try GPXWriter.data(for: result.route).write(to: url, options: .atomic)
                return url
            }.value
            reload()
            var notice = "The path between the stops was drawn with Apple Maps walking directions, so it can differ from the one Google Maps showed."
            if result.straightLegs == 1 {
                notice += " Apple Maps found no footpath for one leg, so it is drawn as a straight line."
            } else if result.straightLegs > 1 {
                notice += " Apple Maps found no footpath for \(result.straightLegs) legs, so they are drawn as straight lines."
            }
            importNotice = notice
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

    // MARK: - File handling (runs off the main thread)

    nonisolated private static func copyValidGPX(from source: URL, into directory: URL) throws -> URL {
        let accessing = source.startAccessingSecurityScopedResource()
        defer { if accessing { source.stopAccessingSecurityScopedResource() } }

        var data: Data?
        var coordinationError: NSError?
        var readError: Error?
        // Coordinated reading makes iCloud Drive download the file if needed.
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordinationError) { url in
            do { data = try Data(contentsOf: url) } catch { readError = error }
        }
        if let error = coordinationError ?? readError { throw error }
        guard let data else { throw CocoaError(.fileReadUnknown) }

        let gpx = try GPXParser.parse(data: data)
        let fileName = source.deletingPathExtension().lastPathComponent
        let destination = uniqueURL(for: sanitized(gpx.name ?? fileName), in: directory)
        try data.write(to: destination, options: .atomic)
        return destination
    }

    /// Version 0.1 kept routes in Documents/Routes. Move them to the new place once.
    nonisolated private static func moveLegacyRoutes(to directory: URL) {
        let fileManager = FileManager.default
        let legacy = URL.documentsDirectory.appending(path: "Routes", directoryHint: .isDirectory)
        guard let files = try? fileManager.contentsOfDirectory(at: legacy, includingPropertiesForKeys: nil) else { return }
        for file in files where file.pathExtension.lowercased() == "gpx" {
            let name = file.deletingPathExtension().lastPathComponent
            try? fileManager.moveItem(at: file, to: uniqueURL(for: name, in: directory))
        }
        try? fileManager.removeItem(at: legacy)
    }

    nonisolated private static func uniqueURL(for baseName: String, in directory: URL) -> URL {
        var candidate = directory.appending(path: "\(baseName).gpx")
        var counter = 2
        while FileManager.default.fileExists(atPath: candidate.path(percentEncoded: false)) {
            candidate = directory.appending(path: "\(baseName) \(counter).gpx")
            counter += 1
        }
        return candidate
    }

    nonisolated private static func sanitized(_ name: String) -> String {
        let cleaned = name
            .components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|").union(.newlines))
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "Route" : String(cleaned.prefix(80))
    }
}
