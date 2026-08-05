import Testing
@testable import WallpaperWorkshopDownloader

struct WorkshopCatalogParserTests {
    @Test
    func parsesWorkshopCards() {
        let html = """
        <div>
          <a href="https://steamcommunity.com/sharedfiles/filedetails/?id=123456" class="card">
            <img src="https://images.steamusercontent.com/ugc/example/?imw=288&amp;imh=288" alt="Night &amp; Rain"/>
          </a>
          <div>
            <a href="https://steamcommunity.com/id/artist/myworkshopfiles/?appid=431960">By North &amp; West</a>
          </div>
        </div>
        """

        let items = WorkshopCatalogParser.parse(html)

        #expect(items.count == 1)
        #expect(items.first?.id == "123456")
        #expect(items.first?.title == "Night & Rain")
        #expect(items.first?.author == "North & West")
        #expect(items.first?.previewURL.absoluteString.contains("imw=288") == true)
        #expect(items.first?.fullPreviewURL.absoluteString.contains("imw=768") == true)
    }
}
