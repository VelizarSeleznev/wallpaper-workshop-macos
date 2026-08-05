import Foundation
import Testing
@testable import WallpaperWorkshopDownloader

struct WorkshopCatalogTagTests {
    @Test
    func parsesTagsFromPublishedFileDetails() throws {
        let json = """
        {
          "response": {
            "publishedfiledetails": [
              {
                "publishedfileid": "3768472280",
                "tags": [
                  {"tag": "Video"},
                  {"tag": "Anime"},
                  {"tag": "Anime"}
                ]
              }
            ]
          }
        }
        """

        let tags = try WorkshopDetailsParser.tagsByItemID(
            from: Data(json.utf8)
        )

        #expect(tags["3768472280"] == ["Video", "Anime"])
    }

    @Test
    func tagFilterIsSentToSteamBrowse() throws {
        let url = try #require(
            WorkshopCatalogRequest.url(
                page: 2,
                search: "",
                tag: "Anime",
                sort: .trending
            )
        )
        let components = try #require(
            URLComponents(url: url, resolvingAgainstBaseURL: false)
        )

        #expect(
            components.queryItems?.contains {
                $0.name == "requiredtags[]" && $0.value == "Anime"
            } == true
        )
        #expect(
            components.queryItems?.contains {
                $0.name == "p" && $0.value == "2"
            } == true
        )
    }

    @Test
    func startsInfiniteLoadBeforeLastCardAppears() {
        let ids = (1 ... 30).map(String.init)

        #expect(
            !WorkshopCatalogPagination.shouldLoadMore(
                appearingItemID: "20",
                itemIDs: ids,
                isLoading: false,
                hasMorePages: true
            )
        )
        #expect(
            WorkshopCatalogPagination.shouldLoadMore(
                appearingItemID: "25",
                itemIDs: ids,
                isLoading: false,
                hasMorePages: true
            )
        )
        #expect(
            !WorkshopCatalogPagination.shouldLoadMore(
                appearingItemID: "30",
                itemIDs: ids,
                isLoading: true,
                hasMorePages: true
            )
        )
    }

    @Test
    func shortIntermediatePageDoesNotStopInfiniteLoading() {
        #expect(
            WorkshopCatalogPagination.hasMorePages(afterFetchedItemCount: 29)
        )
        #expect(
            !WorkshopCatalogPagination.hasMorePages(afterFetchedItemCount: 0)
        )
    }
}
