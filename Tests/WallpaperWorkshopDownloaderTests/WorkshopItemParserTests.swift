import Testing
@testable import WallpaperWorkshopDownloader

struct WorkshopItemParserTests {
    @Test
    func parsesNumericItemID() {
        #expect(WorkshopItemParser.itemID(from: "2696451767") == "2696451767")
    }

    @Test
    func parsesWorkshopURL() {
        #expect(
            WorkshopItemParser.itemID(
                from: "https://steamcommunity.com/sharedfiles/filedetails/?id=2696451767"
            ) == "2696451767"
        )
    }

    @Test
    func parsesURLWithExtraQueryItems() {
        #expect(
            WorkshopItemParser.itemID(
                from: "https://steamcommunity.com/sharedfiles/filedetails/?id=2696451767&searchtext=studio"
            ) == "2696451767"
        )
    }

    @Test
    func rejectsInvalidInput() {
        #expect(WorkshopItemParser.itemID(from: "not a workshop link") == nil)
        #expect(WorkshopItemParser.itemID(from: "") == nil)
    }
}
