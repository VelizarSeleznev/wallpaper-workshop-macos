import Foundation
import Testing
@testable import WallpaperWorkshopDownloader

struct WorkshopCatalogLoadingTests {
    @Test @MainActor
    func publishesCardsBeforeTagEnrichmentCompletes() async {
        let tagsGate = AsyncTestGate()
        let item = testItem(id: "first")
        let client = WorkshopCatalogClient(
            fetchPage: { _, _, _, _ in [item] },
            fetchTags: { _ in
                await tagsGate.wait()
                return [item.id: ["Scene", "Anime"]]
            }
        )
        let model = WorkshopCatalogViewModel(client: client)

        await model.loadPage(reset: true)

        #expect(model.items == [item])
        #expect(model.isLoading == false)
        #expect(model.isEnrichingTags)

        await tagsGate.open()
        await model.waitForTagEnrichment()

        #expect(model.items.first?.tags == ["Scene", "Anime"])
        #expect(model.isEnrichingTags == false)
    }

    @Test @MainActor
    func tagFailureLeavesPublishedCardsUsable() async {
        let item = testItem(id: "usable")
        let client = WorkshopCatalogClient(
            fetchPage: { _, _, _, _ in [item] },
            fetchTags: { _ in throw URLError(.cannotConnectToHost) }
        )
        let model = WorkshopCatalogViewModel(client: client)

        await model.loadPage(reset: true)
        await model.waitForTagEnrichment()

        #expect(model.items == [item])
        #expect(model.errorMessage == nil)
        #expect(model.tagEnrichmentUnavailable)
    }

    @Test @MainActor
    func reloadKeepsOldCardsUntilReplacementArrives() async {
        let replacementGate = AsyncTestGate()
        let oldItem = testItem(id: "old")
        let newItem = testItem(id: "new")
        let client = WorkshopCatalogClient(
            fetchPage: { _, search, _, _ in
                if search == "new" {
                    await replacementGate.wait()
                    return [newItem]
                }
                return [oldItem]
            },
            fetchTags: { _ in [:] }
        )
        let model = WorkshopCatalogViewModel(client: client)

        await model.loadPage(reset: true)
        model.searchText = "new"
        let replacement = Task { @MainActor in
            await model.loadPage(reset: true)
        }
        await Task.yield()

        #expect(model.items == [oldItem])
        #expect(model.isLoading)

        await replacementGate.open()
        await replacement.value

        #expect(model.items == [newItem])
    }

    @Test @MainActor
    func staleGenerationCannotReplaceNewerSearch() async {
        let slowGate = AsyncTestGate()
        let oldItem = testItem(id: "old")
        let newItem = testItem(id: "new")
        let client = WorkshopCatalogClient(
            fetchPage: { _, search, _, _ in
                if search == "old" {
                    await slowGate.wait()
                    return [oldItem]
                }
                return [newItem]
            },
            fetchTags: { _ in [:] }
        )
        let model = WorkshopCatalogViewModel(client: client)

        model.searchText = "old"
        let stale = Task { @MainActor in
            await model.loadPage(reset: true)
        }
        await Task.yield()

        model.searchText = "new"
        await model.loadPage(reset: true)
        await slowGate.open()
        await stale.value

        #expect(model.items == [newItem])
    }

    private func testItem(id: String) -> WorkshopCatalogItem {
        WorkshopCatalogItem(
            id: id,
            title: "Wallpaper \(id)",
            author: "Author",
            previewURL: URL(string: "https://example.com/\(id).jpg")!
        )
    }
}

private actor AsyncTestGate {
    private var isOpen = false
    private var continuations: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { continuation in
            continuations.append(continuation)
        }
    }

    func open() {
        isOpen = true
        continuations.forEach { $0.resume() }
        continuations.removeAll()
    }
}
