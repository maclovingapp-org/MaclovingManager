import Foundation

/// A screenshot from the website: its address, what it shows, and its size in pixels.
struct Screenshot: Decodable, Hashable {
    let src: String
    let alt: String
    let width: Double
    let height: Double
    var caption: String?

    var aspectRatio: Double { height > 0 ? width / height : 16 / 10 }
}

/// One app from `GET /api/v1/catalog`.
struct CatalogApp: Decodable, Identifiable, Hashable {
    struct Release: Decodable, Hashable {
        let id: String
        let version: String
        let sizeBytes: Int
        let minMacOS: String
        /// Milliseconds since 1970; nil from servers older than it in the catalog.
        let publishedAt: Double?
        /// One line on what's new; nil from servers older than it in the catalog.
        var summary: String?

        /// Whether this release opens on `macOS` ("26.1").
        func runs(on macOS: String) -> Bool { !macOS.isOlderVersion(than: minMacOS) }

        var date: Date? { publishedAt.map { Date(timeIntervalSince1970: $0 / 1000) } }
    }

    let slug: String
    let name: String
    let tagline: String
    let icon: String?
    /// "published" or "coming_soon".
    let status: String
    let pageUrl: String
    /// The website's category; nil from servers older than categories in the catalog.
    let categorySlug: String?
    /// The newest stable release with a file, or nil (coming soon, or nothing released yet).
    let release: Release?
    // From servers newer than 3.0 (nil before): a longer summary, search words, the website's featured pick,
    // and the first screenshot.
    var summary: String?
    var keywords: [String]?
    var featured: Bool?
    var featuredRank: Int?
    var preview: Screenshot?

    var id: String { slug }

    /// The release's one line on what's new, or nil when it only repeats the app's name and version
    /// ("ChatBase 1.0.2"), which releases without notes have.
    var releaseNote: String? {
        guard let release, let note = release.summary?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        return Self.isOnlyNameAndVersion(note, name: name, version: release.version) ? nil : note
    }

    /// Whether a release note says nothing beyond "ChatBase 1.0.2", "Version 1.0.2" or the like.
    static func isOnlyNameAndVersion(_ note: String, name: String, version: String) -> Bool {
        let rest = note.lowercased()
            .replacingOccurrences(of: name.lowercased(), with: "")
            .replacingOccurrences(of: version.lowercased(), with: "")
            .replacingOccurrences(of: "version", with: "")
            .trimmingCharacters(in: CharacterSet.letters.union(.decimalDigits).inverted)
        return rest.isEmpty || rest == "v"
    }
}

struct Catalog: Decodable {
    struct Category: Decodable, Identifiable, Hashable {
        let slug: String
        let name: String
        let description: String
        var id: String { slug }
    }

    struct Collection: Decodable, Identifiable, Hashable {
        let slug: String
        let name: String
        let description: String
        let appSlugs: [String]
        var id: String { slug }
    }

    let apps: [CatalogApp]
    /// Both nil from servers older than categories and collections in the catalog.
    let categories: [Category]?
    let collections: [Collection]?
}

/// Everything an app's page shows beyond the catalog, from `GET /api/v1/apps/<slug>`.
struct AppDetails: Decodable, Hashable {
    struct Feature: Decodable, Hashable {
        let title: String
        let body: String
    }

    struct Requirements: Decodable, Hashable {
        let minMacOS: String
        let architectures: [String]
        var diskSpace: String?
        var notes: [String]?
    }

    struct Permission: Decodable, Hashable {
        let name: String
        let reason: String
    }

    struct Privacy: Decodable, Hashable {
        let network: String
        let data: String
        var ai: String?
    }

    struct FAQ: Decodable, Hashable {
        let q: String
        let a: String
    }

    struct Version: Decodable, Hashable, Identifiable {
        let version: String
        /// Milliseconds since 1970.
        let publishedAt: Double
        let summary: String
        let notes: [String]
        var sizeBytes: Int?

        var id: String { version }
        var date: Date { Date(timeIntervalSince1970: publishedAt / 1000) }
        /// The notes, or the summary when a release has no list of notes.
        var lines: [String] { notes.isEmpty ? [summary].filter { !$0.isEmpty } : notes }

        /// The lines worth reading on `name`'s page: without one that only repeats the name and version.
        func lines(for name: String) -> [String] {
            lines.filter { !CatalogApp.isOnlyNameAndVersion($0, name: name, version: version) }
        }
    }

    var summary: String?
    var description: [String] = []
    var features: [Feature] = []
    var screenshots: [Screenshot] = []
    var requirements: Requirements?
    var permissions: [Permission] = []
    var privacy: Privacy?
    var faqs: [FAQ] = []
    var developer: String?
    var supportUrl: String?
    var history: [Version] = []

    enum CodingKeys: String, CodingKey {
        case summary, description, features, screenshots, requirements, permissions, privacy, faqs, developer,
             supportUrl, history
    }

    init(history: [Version] = []) {
        self.history = history
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        summary = try c.decodeIfPresent(String.self, forKey: .summary)
        description = try c.decodeIfPresent([String].self, forKey: .description) ?? []
        features = try c.decodeIfPresent([Feature].self, forKey: .features) ?? []
        screenshots = try c.decodeIfPresent([Screenshot].self, forKey: .screenshots) ?? []
        requirements = try c.decodeIfPresent(Requirements.self, forKey: .requirements)
        permissions = try c.decodeIfPresent([Permission].self, forKey: .permissions) ?? []
        privacy = try c.decodeIfPresent(Privacy.self, forKey: .privacy)
        faqs = try c.decodeIfPresent([FAQ].self, forKey: .faqs) ?? []
        developer = try c.decodeIfPresent(String.self, forKey: .developer)
        supportUrl = try c.decodeIfPresent(String.self, forKey: .supportUrl)
        history = try c.decodeIfPresent([Version].self, forKey: .history) ?? []
    }

    /// The releases newer than `installed`, newest first: what an update brings.
    func versions(newerThan installed: String) -> [Version] {
        history.filter { installed.isOlderVersion(than: $0.version) }
    }
}

/// `GET /api/v1/apps/<slug>/releases`: the release history on servers without the details endpoint.
struct ReleaseFeed: Decodable {
    struct Entry: Decodable {
        let version: String
        let releasedAt: String
        let status: String
        let summary: String
        let notes: [String]
        let sizeBytes: Int?
    }

    let releases: [Entry]

    var versions: [AppDetails.Version] {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return releases
            .filter { $0.status == "published" }
            .map { entry in
                let date = iso.date(from: entry.releasedAt) ?? ISO8601DateFormatter().date(from: entry.releasedAt) ?? .distantPast
                return AppDetails.Version(version: entry.version, publishedAt: date.timeIntervalSince1970 * 1000,
                                          summary: entry.summary, notes: entry.notes, sizeBytes: entry.sizeBytes)
            }
            // Newest first.
            .sorted { $1.version.isOlderVersion(than: $0.version) }
    }
}

/// A Macloving app found in /Applications or ~/Applications.
struct InstalledApp: Hashable {
    let url: URL
    let bundleId: String
    let version: String
    /// Lowercased bundle name, display name and file name, for apps from before their Macloving bundle ID.
    let names: Set<String>
}

/// An update this app installed, kept on this Mac for Updates › Recently Updated.
struct UpdateRecord: Codable, Hashable, Identifiable {
    let slug: String
    let version: String
    let date: Date
    var id: String { "\(slug)-\(version)" }
}

extension String {
    /// "1.10.0" is newer than "1.9.2", and "1.0" is the same as "1.0.0".
    func isOlderVersion(than other: String) -> Bool {
        let a = split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
        let b = other.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x < y }
        }
        return false
    }
}
