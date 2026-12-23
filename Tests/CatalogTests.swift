import Foundation
import Testing

private func app(_ slug: String, name: String? = nil, tagline: String = "", version: String? = "1.0.0", published: Double = 0,
                 keywords: [String]? = nil, featured: Bool? = nil, rank: Int? = nil, preview: Bool = false,
                 category: String? = nil) -> CatalogApp {
    CatalogApp(
        slug: slug, name: name ?? slug.capitalized, tagline: tagline, icon: nil, status: "published",
        pageUrl: "https://macloving.app/apps/\(slug)", categorySlug: category,
        release: version.map { CatalogApp.Release(id: "r-\(slug)", version: $0, sizeBytes: 1000, minMacOS: "26.0", publishedAt: published) },
        keywords: keywords, featured: featured, featuredRank: rank,
        preview: preview ? Screenshot(src: "/s/\(slug).png", alt: slug, width: 1600, height: 1000) : nil)
}

@Suite struct Versions {
    @Test func comparesNumerically() {
        #expect("1.9.2".isOlderVersion(than: "1.10.0"))
        #expect(!"1.10.0".isOlderVersion(than: "1.9.2"))
        #expect(!"1.0".isOlderVersion(than: "1.0.0"))
        #expect("2.0.0-beta.1".isOlderVersion(than: "2.0.1"))
    }
}

@Suite struct Decoding {
    @Test func catalogFromOlderServer() throws {
        let json = """
        {"apps":[{"slug":"capture","name":"Capture","tagline":"Screens","icon":null,"accessModel":"free",
        "status":"published","pageUrl":"https://macloving.app/apps/capture","categorySlug":"productivity",
        "release":{"id":"abc","version":"2.1.0","sizeBytes":7300000,"minMacOS":"26.0","publishedAt":1700000000000}}],
        "categories":[{"slug":"productivity","name":"Productivity","description":""}],"collections":[]}
        """
        let catalog = try JSONDecoder().decode(Catalog.self, from: Data(json.utf8))
        let capture = try #require(catalog.apps.first)
        #expect(capture.keywords == nil && capture.preview == nil && capture.release?.summary == nil)
        #expect(capture.release?.date == Date(timeIntervalSince1970: 1_700_000_000))
    }

    @Test func catalogWithStoreFields() throws {
        let json = """
        {"apps":[{"slug":"capture","name":"Capture","tagline":"Screens","icon":"/i.png","accessModel":"free",
        "status":"published","pageUrl":"x","categorySlug":null,"summary":"Longer","keywords":["screenshot"],
        "featured":true,"featuredRank":1,"preview":{"src":"/a.png","alt":"A","width":2560,"height":1600},
        "release":{"id":"abc","version":"2.1.0","sizeBytes":1,"minMacOS":"26.0","publishedAt":1,"summary":"New"}}]}
        """
        let catalog = try JSONDecoder().decode(Catalog.self, from: Data(json.utf8))
        let capture = try #require(catalog.apps.first)
        #expect(capture.featured == true && capture.featuredRank == 1 && capture.keywords == ["screenshot"])
        #expect(capture.preview?.aspectRatio == 1.6 && capture.release?.summary == "New")
        #expect(catalog.categories == nil)
    }

    @Test func detailsFullAndMinimal() throws {
        let full = """
        {"slug":"capture","name":"Capture","summary":"S","description":["One","Two"],
        "features":[{"title":"Pin","body":"Pin it"}],"screenshots":[{"src":"/a.png","alt":"A","width":10,"height":5,"caption":null}],
        "requirements":{"minMacOS":"26.0","architectures":["apple_silicon"],"diskSpace":null,"notes":[]},
        "permissions":[{"name":"Screen Recording","reason":"To capture"}],"privacy":{"network":"None","data":"Local","ai":null},
        "faqs":[{"q":"Q","a":"A"}],"developer":"Macloving","supportUrl":null,
        "history":[{"version":"2.1.0","publishedAt":2000,"summary":"New","notes":["a","b"],"sizeBytes":5},
                   {"version":"2.0.0","publishedAt":1000,"summary":"Old","notes":[],"sizeBytes":null}]}
        """
        let details = try JSONDecoder().decode(AppDetails.self, from: Data(full.utf8))
        #expect(details.features.count == 1 && details.permissions.first?.name == "Screen Recording")
        #expect(details.history.map(\.version) == ["2.1.0", "2.0.0"])
        #expect(details.history[1].lines == ["Old"])
        #expect(details.versions(newerThan: "2.0.0").map(\.version) == ["2.1.0"])
        #expect(details.versions(newerThan: "1.0").count == 2)

        let minimal = try JSONDecoder().decode(AppDetails.self, from: Data("{}".utf8))
        #expect(minimal.history.isEmpty && minimal.features.isEmpty && minimal.privacy == nil)
    }

    @Test func releaseFeedFallback() throws {
        let json = """
        {"app":{"slug":"t","name":"T"},"releases":[
        {"version":"2.2.0","releasedAt":"2026-11-10T02:38:15.560Z","status":"published","summary":"B","notes":["b"],"sizeBytes":1},
        {"version":"2.3.0","releasedAt":"2026-11-14T02:38:15Z","status":"published","summary":"C","notes":[],"sizeBytes":2},
        {"version":"2.1.0","releasedAt":"2026-11-01T00:00:00.000Z","status":"withdrawn","summary":"A","notes":[],"sizeBytes":null}]}
        """
        let versions = try JSONDecoder().decode(ReleaseFeed.self, from: Data(json.utf8)).versions
        #expect(versions.map(\.version) == ["2.3.0", "2.2.0"])
        #expect(versions[0].date > versions[1].date)
        #expect(versions[0].lines == ["C"])
    }
}

@Suite struct Search {
    let apps = [
        app("dietpdf", name: "DietPDF", tagline: "Make PDFs smaller without losing what matters.", category: "files"),
        app("maestropdf", name: "Maestro PDF", tagline: "Read, edit and sign PDFs.", category: "files"),
        app("textpick", name: "TextPick", tagline: "Grab text from anywhere.", keywords: ["ocr", "screen text"], category: "utils"),
        app("cafe", name: "Café", tagline: "Coffee.", category: "utils"),
    ]
    let categories = [Catalog.Category(slug: "files", name: "Files & Documents", description: ""),
                      Catalog.Category(slug: "utils", name: "Mac Utilities", description: "")]
    let collections = [Catalog.Collection(slug: "smaller", name: "Make it smaller", description: "Shrink PDFs and images.", appSlugs: ["dietpdf"])]

    func run(_ text: String) -> SearchResults {
        CatalogSearch.search(text, apps: apps, categories: categories, collections: collections)
    }

    @Test func nameMatchesRankFirst() {
        #expect(run("pdf").apps.map(\.slug) == ["maestropdf", "dietpdf"] || run("pdf").apps.map(\.slug) == ["dietpdf", "maestropdf"])
        #expect(run("diet").apps.first?.slug == "dietpdf")
        #expect(run("pdf").collections.map(\.slug) == ["smaller"])
    }

    @Test func keywordsCategoriesAndAccents() {
        #expect(run("ocr").apps.map(\.slug) == ["textpick"])
        #expect(run("utilities").apps.map(\.slug).sorted() == ["cafe", "textpick"])
        #expect(run("utilities").categories.map(\.slug) == ["utils"])
        #expect(run("cafe").apps.map(\.slug) == ["cafe"])
    }

    @Test func everyWordMustMatch() {
        #expect(run("pdf sign").apps.map(\.slug) == ["maestropdf"])
        #expect(run("pdf coffee").isEmpty)
        #expect(run("   ").isEmpty)
    }
}

@Suite struct Picks {
    @Test func featuredOrder() {
        let apps = [
            app("old", published: 1, preview: true),
            app("new", published: 9, preview: true),
            app("bare", published: 99),
            app("pick2", published: 2, featured: true, rank: 2, preview: true),
            app("pick1", published: 3, featured: true, rank: 1, preview: true),
            app("soon", version: nil, featured: true, rank: 0, preview: true),
        ]
        #expect(CatalogSearch.featured(apps).map(\.slug) == ["pick1", "pick2", "new", "old", "bare"])
        #expect(CatalogSearch.featured(apps, limit: 2).map(\.slug) == ["pick1", "pick2"])
        // Without screenshots in the catalog (older servers), the newest releases still make stories.
        #expect(CatalogSearch.featured([app("a", published: 1), app("b", published: 2)]).map(\.slug) == ["b", "a"])
    }

    @Test func collectionOfTheDayIsStableForADay() {
        let collections = (1...5).map { Catalog.Collection(slug: "c\($0)", name: "C\($0)", description: "", appSlugs: []) }
        let morning = Date(timeIntervalSince1970: 1_800_000_000)
        let picked = CatalogSearch.collectionOfTheDay(collections, on: morning)
        #expect(picked == CatalogSearch.collectionOfTheDay(collections, on: morning.addingTimeInterval(3600)))
        #expect(picked != CatalogSearch.collectionOfTheDay(collections, on: morning.addingTimeInterval(86_400)))
        #expect(CatalogSearch.collectionOfTheDay([]) == nil)
    }
}
