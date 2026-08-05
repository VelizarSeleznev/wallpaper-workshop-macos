import Testing
@testable import WallpaperWorkshopDownloader

struct WorkshopAutoApplyIntentTests {
    @Test
    func preservesInstallIntentUntilMatchingDownloadCompletes() {
        var intent = WorkshopAutoApplyIntent()
        intent.arm(
            itemID: "3768472280",
            title: "Black rose among white lilies",
            autoApply: true
        )

        #expect(intent.matches(itemID: "3768472280"))
        #expect(intent.consume(completedItemID: "other") == nil)
        #expect(intent.matches(itemID: "3768472280"))

        let request = intent.consume(completedItemID: "3768472280")
        #expect(request?.itemID == "3768472280")
        #expect(request?.title == "Black rose among white lilies")
        #expect(!intent.matches(itemID: "3768472280"))
    }

    @Test
    func downloadOnlyActionClearsPreviousInstallIntent() {
        var intent = WorkshopAutoApplyIntent()
        intent.arm(itemID: "old", title: "Old", autoApply: true)
        intent.arm(itemID: "new", title: "New", autoApply: false)

        #expect(!intent.matches(itemID: "old"))
        #expect(!intent.matches(itemID: "new"))
        #expect(intent.consume(completedItemID: "new") == nil)
    }
}
