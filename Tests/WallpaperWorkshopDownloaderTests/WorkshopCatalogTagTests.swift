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
    func tagFiltersAreSentToSteamBrowseInStableOrder() throws {
        let url = try #require(
            WorkshopCatalogRequest.url(
                page: 2,
                search: "",
                tags: ["Scene", "Anime", "Mature"],
                sort: .trending
            )
        )
        let components = try #require(
            URLComponents(url: url, resolvingAgainstBaseURL: false)
        )

        let requiredTags = components.queryItems?
            .filter { $0.name == "requiredtags[]" }
            .compactMap(\.value)
        #expect(requiredTags == ["Scene", "Anime", "Mature"])
        #expect(
            components.queryItems?.contains {
                $0.name == "p" && $0.value == "2"
            } == true
        )
    }

    @Test
    func matureRatingMapsToSteamTag() {
        #expect(WorkshopAgeRating.mature.title == "18+")
        #expect(WorkshopAgeRating.mature.steamTag == "Mature")
    }

    @Test
    func filtersComposeCanonicalTagsWithoutDuplicates() {
        var filters = WorkshopCatalogFilters()
        filters.projectType = .scene
        filters.ageRating = .mature
        filters.genre = .anime
        filters.features = [.audioResponsive, .customizable]
        filters.addCustomTag("Anime")
        filters.addCustomTag("Portrait")

        #expect(
            filters.requiredTags == [
                "Scene",
                "Mature",
                "Anime",
                "Audio responsive",
                "Customizable",
                "Portrait",
            ]
        )
        #expect(filters.activeCount == 6)
    }

    @Test
    func knownItemTagUpdatesTypedFilter() {
        var filters = WorkshopCatalogFilters()

        filters.selectItemTag("Video")
        filters.selectItemTag("Cyberpunk")
        filters.selectItemTag("HDR")

        #expect(filters.projectType == .video)
        #expect(filters.genre == .cyberpunk)
        #expect(filters.features == [.hdr])
        #expect(filters.customTags.isEmpty)
    }

    @Test
    func removingMatureChipClearsOnlyAgeRating() {
        var filters = WorkshopCatalogFilters(
            projectType: .scene,
            ageRating: .mature,
            genre: .anime
        )

        filters.removeTag("Mature")

        #expect(filters.projectType == .scene)
        #expect(filters.ageRating == nil)
        #expect(filters.genre == .anime)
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
