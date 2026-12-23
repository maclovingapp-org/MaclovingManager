import Foundation

/// What the search popup and results page show for some text: apps first, then collections and categories.
struct SearchResults: Equatable {
    var apps: [CatalogApp] = []
    var collections: [Catalog.Collection] = []
    var categories: [Catalog.Category] = []

    var isEmpty: Bool { apps.isEmpty && collections.isEmpty && categories.isEmpty }
    var count: Int { apps.count + collections.count + categories.count }
}

/// Search and picks over the catalog. Pure functions, so they're tested without a window or a network.
enum CatalogSearch {
    /// Every word of the text has to match the app somewhere: its name, tagline, summary, keywords or category.
    /// Name matches rank first, then keywords, then the rest; ties go by name.
    static func search(
        _ text: String, apps: [CatalogApp], categories: [Catalog.Category], collections: [Catalog.Collection]
    ) -> SearchResults {
        let words = Self.words(text)
        guard !words.isEmpty else { return SearchResults() }
        let categoryNames = Dictionary(uniqueKeysWithValues: categories.map { ($0.slug, $0.name) })

        let scoredApps: [(CatalogApp, Int)] = apps.compactMap { app in
            var total = 0
            for word in words {
                guard let score = score(app, word: word, category: app.categorySlug.flatMap { categoryNames[$0] }) else {
                    return nil
                }
                total += score
            }
            return (app, total)
        }
        let rankedApps = scoredApps.sorted { a, b in
            a.1 != b.1 ? a.1 > b.1 : a.0.name.localizedStandardCompare(b.0.name) == .orderedAscending
        }.map(\.0)

        let matchingCollections = collections.filter { collection in
            words.allSatisfy { word in
                fold(collection.name).contains(word) || fold(collection.description).contains(word)
            }
        }
        let matchingCategories = categories.filter { category in
            words.allSatisfy { fold(category.name).contains($0) }
        }
        return SearchResults(apps: rankedApps, collections: matchingCollections, categories: matchingCategories)
    }

    /// How well one word matches an app, or nil if it doesn't.
    static func score(_ app: CatalogApp, word: String, category: String?) -> Int? {
        let name = fold(app.name)
        if name == word { return 120 }
        if name.hasPrefix(word) { return 100 }
        if name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { $0.hasPrefix(word) }) { return 80 }
        if name.contains(word) { return 70 }
        let keywords = (app.keywords ?? []).map(fold)
        if keywords.contains(word) { return 60 }
        if keywords.contains(where: { $0.hasPrefix(word) }) { return 50 }
        if fold(app.tagline).contains(word) { return 40 }
        if let summary = app.summary, fold(summary).contains(word) { return 30 }
        if let category, fold(category).contains(word) { return 20 }
        return nil
    }

    /// Lowercase, without accents, so "cafe" finds "Café".
    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }

    static func words(_ text: String) -> [String] {
        fold(text).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    // MARK: Picks

    /// The apps Discover features, in order: the website's featured picks by rank, then the newest releases,
    /// apps with a screenshot first so most stories have a picture. (Servers older than screenshots in the
    /// catalog have none: the newest releases then show without one.)
    static func featured(_ apps: [CatalogApp], limit: Int = 5) -> [CatalogApp] {
        let released = apps.filter { $0.release != nil }
        let picks = released.filter { $0.featured == true && $0.preview != nil }.sorted {
            ($0.featuredRank ?? .max, $0.name) < ($1.featuredRank ?? .max, $1.name)
        }
        let withPicture = newest(released.filter { $0.featured != true && $0.preview != nil }, limit: limit)
        let rest = newest(released.filter { $0.preview == nil }, limit: limit)
        return Array((picks + withPicture + rest).prefix(limit))
    }

    /// The most recently released or updated apps.
    static func newest(_ apps: [CatalogApp], limit: Int) -> [CatalogApp] {
        Array(apps.filter { $0.release != nil }.sorted(by: byNewest).prefix(limit))
    }

    static func byName(_ a: CatalogApp, _ b: CatalogApp) -> Bool {
        a.name.localizedStandardCompare(b.name) == .orderedAscending
    }

    static func byNewest(_ a: CatalogApp, _ b: CatalogApp) -> Bool {
        let x = a.release?.publishedAt ?? 0, y = b.release?.publishedAt ?? 0
        return x != y ? x > y : byName(a, b)
    }

    /// One collection for today, the same all day and a different one tomorrow.
    static func collectionOfTheDay(_ collections: [Catalog.Collection], on date: Date = Date()) -> Catalog.Collection? {
        guard !collections.isEmpty else { return nil }
        let day = Calendar(identifier: .gregorian).ordinality(of: .day, in: .era, for: date) ?? 0
        return collections[day % collections.count]
    }
}
