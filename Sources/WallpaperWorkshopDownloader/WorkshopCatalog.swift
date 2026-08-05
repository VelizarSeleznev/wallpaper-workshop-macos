import Foundation

struct WorkshopCatalogItem: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let author: String
    let previewURL: URL
    let tags: [String]

    init(
        id: String,
        title: String,
        author: String,
        previewURL: URL,
        tags: [String] = []
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.previewURL = previewURL
        self.tags = tags
    }

    func addingTags(_ tags: [String]) -> Self {
        Self(
            id: id,
            title: title,
            author: author,
            previewURL: previewURL,
            tags: tags
        )
    }

    var fullPreviewURL: URL {
        guard var components = URLComponents(
            url: previewURL,
            resolvingAgainstBaseURL: false
        ) else {
            return previewURL
        }
        components.queryItems = components.queryItems?.map { item in
            if item.name == "imw" || item.name == "imh" {
                return URLQueryItem(name: item.name, value: "768")
            }
            return item
        }
        return components.url ?? previewURL
    }

    var workshopURL: URL {
        URL(
            string: "https://steamcommunity.com/sharedfiles/filedetails/?id=\(id)"
        )!
    }
}

enum WorkshopDetailsParser {
    static func tagsByItemID(from data: Data) throws -> [String: [String]] {
        let object = try JSONSerialization.jsonObject(with: data)
        guard
            let root = object as? [String: Any],
            let response = root["response"] as? [String: Any],
            let details = response["publishedfiledetails"] as? [[String: Any]]
        else {
            return [:]
        }

        var result: [String: [String]] = [:]
        for detail in details {
            guard let id = detail["publishedfileid"] as? String else { continue }
            let rawTags = (detail["tags"] as? [[String: Any]])?
                .compactMap { $0["tag"] as? String } ?? []
            var seen = Set<String>()
            result[id] = rawTags.filter { tag in
                let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return false }
                return seen.insert(trimmed.localizedLowercase).inserted
            }
        }
        return result
    }
}

struct WorkshopDetailsService: Sendable {
    func fetchTags(itemIDs: [String]) async throws -> [String: [String]] {
        guard !itemIDs.isEmpty else { return [:] }

        let url = URL(
            string: "https://api.steampowered.com/"
                + "ISteamRemoteStorage/GetPublishedFileDetails/v1/"
        )!
        var body = URLComponents()
        body.queryItems = [
            URLQueryItem(name: "itemcount", value: String(itemIDs.count)),
        ] + itemIDs.enumerated().map { index, id in
            URLQueryItem(name: "publishedfileids[\(index)]", value: id)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = body.percentEncodedQuery?.data(using: .utf8)
        request.setValue(
            "application/x-www-form-urlencoded",
            forHTTPHeaderField: "Content-Type"
        )
        request.timeoutInterval = 25

        let (data, response) = try await URLSession.shared.data(for: request)
        guard
            let httpResponse = response as? HTTPURLResponse,
            (200 ..< 300).contains(httpResponse.statusCode)
        else {
            throw URLError(.badServerResponse)
        }
        return try WorkshopDetailsParser.tagsByItemID(from: data)
    }
}

enum WorkshopCatalogRequest {
    static func url(
        page: Int,
        search: String,
        tags: [String],
        sort: WorkshopCatalogSort
    ) -> URL? {
        var components = URLComponents(
            string: "https://steamcommunity.com/workshop/browse/"
        )!

        let trimmedSearch = search.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        let steamSort = trimmedSearch.isEmpty ? sort.steamValue : "textsearch"

        components.queryItems = [
            URLQueryItem(name: "appid", value: "431960"),
            URLQueryItem(name: "section", value: "readytouseitems"),
            URLQueryItem(name: "browsesort", value: steamSort),
            URLQueryItem(name: "actualsort", value: steamSort),
            URLQueryItem(name: "p", value: String(page)),
            URLQueryItem(name: "numperpage", value: "30"),
            URLQueryItem(name: "l", value: "english"),
        ]

        if !trimmedSearch.isEmpty {
            components.queryItems?.append(
                URLQueryItem(name: "searchtext", value: trimmedSearch)
            )
        }
        var seenTags = Set<String>()
        for tag in tags {
            let trimmedTag = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            guard
                !trimmedTag.isEmpty,
                seenTags.insert(trimmedTag.localizedLowercase).inserted
            else {
                continue
            }
            components.queryItems?.append(
                URLQueryItem(name: "requiredtags[]", value: trimmedTag)
            )
        }
        return components.url
    }
}

enum WorkshopCatalogPagination {
    static func hasMorePages(afterFetchedItemCount count: Int) -> Bool {
        // Steam can return a short intermediate page when an item is hidden,
        // removed, or otherwise unavailable. Only an empty page proves that
        // pagination is exhausted.
        count > 0
    }

    static func shouldLoadMore(
        appearingItemID: String,
        itemIDs: [String],
        isLoading: Bool,
        hasMorePages: Bool,
        prefetchDistance: Int = 6
    ) -> Bool {
        guard !isLoading, hasMorePages, !itemIDs.isEmpty else { return false }
        let triggerIndex = max(0, itemIDs.count - prefetchDistance)
        guard let appearingIndex = itemIDs.firstIndex(of: appearingItemID) else {
            return false
        }
        return appearingIndex >= triggerIndex
    }
}

enum WorkshopCatalogSort: String, CaseIterable, Identifiable, Sendable {
    case trending
    case popular
    case newest

    var id: Self { self }

    var title: String {
        switch self {
        case .trending: "В тренде"
        case .popular: "Лучшие"
        case .newest: "Новые"
        }
    }

    fileprivate var steamValue: String {
        switch self {
        case .trending: "trend"
        case .popular: "toprated"
        case .newest: "mostrecent"
        }
    }
}

enum WorkshopCatalogParser {
    static func parse(_ html: String) -> [WorkshopCatalogItem] {
        let pattern = #"<a href="https:\/\/steamcommunity\.com\/sharedfiles\/filedetails\/\?id=(\d+)"[^>]*>\s*<img src="([^"]+)" alt="([^"]*)"[\s\S]*?<a href="https:\/\/steamcommunity\.com\/(?:profiles|id)\/[^"]+\/myworkshopfiles\/\?appid=431960">By ([^<]*)<\/a>"#

        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return []
        }

        return regex.matches(
            in: html,
            range: NSRange(html.startIndex..., in: html)
        ).compactMap { match in
            guard
                let idRange = Range(match.range(at: 1), in: html),
                let previewRange = Range(match.range(at: 2), in: html),
                let titleRange = Range(match.range(at: 3), in: html),
                let authorRange = Range(match.range(at: 4), in: html)
            else {
                return nil
            }

            let id = String(html[idRange])
            let title = decodeHTML(String(html[titleRange]))
            let author = decodeHTML(String(html[authorRange]))
            let preview = decodeHTML(String(html[previewRange]))

            guard let previewURL = URL(string: preview) else { return nil }

            return WorkshopCatalogItem(
                id: id,
                title: title,
                author: author,
                previewURL: previewURL
            )
        }
    }

    private static func decodeHTML(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&#x27;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
    }
}

struct WorkshopCatalogService: Sendable {
    func fetchPage(
        page: Int,
        search: String,
        tags: [String],
        sort: WorkshopCatalogSort
    ) async throws -> [WorkshopCatalogItem] {
        guard let url = WorkshopCatalogRequest.url(
            page: page,
            search: search,
            tags: tags,
            sort: sort
        ) else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
                + "AppleWebKit/537.36 Safari/537.36",
            forHTTPHeaderField: "User-Agent"
        )
        request.timeoutInterval = 25

        let (data, response) = try await URLSession.shared.data(for: request)
        guard
            let httpResponse = response as? HTTPURLResponse,
            (200 ..< 300).contains(httpResponse.statusCode)
        else {
            throw URLError(.badServerResponse)
        }

        guard let html = String(data: data, encoding: .utf8) else {
            throw URLError(.cannotDecodeContentData)
        }

        return WorkshopCatalogParser.parse(html)
    }

    func fetchTags(itemIDs: [String]) async throws -> [String: [String]] {
        try await WorkshopDetailsService().fetchTags(itemIDs: itemIDs)
    }
}

struct WorkshopCatalogClient: Sendable {
    let fetchPage: @Sendable (
        Int,
        String,
        [String],
        WorkshopCatalogSort
    ) async throws -> [WorkshopCatalogItem]
    let fetchTags: @Sendable (
        [String]
    ) async throws -> [String: [String]]

    static let live = Self(
        fetchPage: { page, search, tags, sort in
            try await WorkshopCatalogService().fetchPage(
                page: page,
                search: search,
                tags: tags,
                sort: sort
            )
        },
        fetchTags: { itemIDs in
            try await WorkshopCatalogService().fetchTags(itemIDs: itemIDs)
        }
    )
}

private enum WorkshopTagEnrichmentState {
    case idle
    case loading
    case unavailable
}

@MainActor
final class WorkshopCatalogViewModel: ObservableObject {
    @Published private(set) var items: [WorkshopCatalogItem] = []
    @Published var selectedItem: WorkshopCatalogItem?
    @Published var searchText = ""
    @Published var selectedSort: WorkshopCatalogSort = .trending
    @Published private(set) var filters = WorkshopCatalogFilters()
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var page = 1
    @Published private(set) var hasMorePages = true
    @Published private var tagEnrichmentState: WorkshopTagEnrichmentState = .idle

    var isEnrichingTags: Bool { tagEnrichmentState == .loading }
    var tagEnrichmentUnavailable: Bool {
        tagEnrichmentState == .unavailable
    }

    private let client: WorkshopCatalogClient
    private var loadTask: Task<Void, Never>?
    private var tagTask: Task<Void, Never>?
    private var committedSearch = ""
    private var committedFilters = WorkshopCatalogFilters()
    private var generation = 0

    init(client: WorkshopCatalogClient = .live) {
        self.client = client
    }

    func load(reset: Bool = true) {
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            await self?.loadPage(reset: reset)
        }
    }

    func loadPage(reset: Bool = true) async {
        if reset {
            generation += 1
            tagTask?.cancel()
            tagEnrichmentState = .idle
            page = 1
            committedSearch = searchText
            committedFilters = filters
            hasMorePages = true
        }

        let requestedGeneration = generation
        let requestedPage = page
        let requestedSearch = committedSearch
        let requestedFilters = committedFilters
        let requestedSort = selectedSort

        isLoading = true
        errorMessage = nil

        do {
            let fetched = try await client.fetchPage(
                requestedPage,
                requestedSearch,
                requestedFilters.requiredTags,
                requestedSort
            )
            guard
                !Task.isCancelled,
                requestedGeneration == generation
            else {
                return
            }

            if reset {
                let previousSelectionID = selectedItem?.id
                items = fetched
                selectedItem = previousSelectionID.flatMap { selectedID in
                    items.first { $0.id == selectedID }
                }
            } else {
                let existingIDs = Set(items.map(\.id))
                items.append(contentsOf: fetched.filter {
                    !existingIDs.contains($0.id)
                })
            }

            hasMorePages = WorkshopCatalogPagination.hasMorePages(
                afterFetchedItemCount: fetched.count
            )
            if reset, items.isEmpty {
                errorMessage = "По этому запросу ничего не найдено."
            }
            isLoading = false
            beginTagEnrichment(
                for: fetched,
                generation: requestedGeneration
            )
        } catch is CancellationError {
            return
        } catch {
            guard
                !Task.isCancelled,
                requestedGeneration == generation
            else {
                return
            }
            errorMessage = error.localizedDescription
            isLoading = false
        }
    }

    func waitForTagEnrichment() async {
        await tagTask?.value
    }

    private func beginTagEnrichment(
        for fetched: [WorkshopCatalogItem],
        generation requestedGeneration: Int
    ) {
        guard !fetched.isEmpty else {
            tagEnrichmentState = .idle
            return
        }

        tagEnrichmentState = .loading
        let itemIDs = fetched.map(\.id)
        tagTask = Task { [weak self, client] in
            do {
                let tagsByID = try await client.fetchTags(itemIDs)
                guard
                    !Task.isCancelled,
                    let self,
                    requestedGeneration == self.generation
                else {
                    return
                }
                self.mergeTags(tagsByID)
                self.tagEnrichmentState = .idle
            } catch is CancellationError {
                return
            } catch {
                guard
                    !Task.isCancelled,
                    let self,
                    requestedGeneration == self.generation
                else {
                    return
                }
                self.tagEnrichmentState = .unavailable
            }
        }
    }

    private func mergeTags(_ tagsByID: [String: [String]]) {
        items = items.map { item in
            guard let tags = tagsByID[item.id] else { return item }
            return item.addingTags(tags)
        }
        if let selectedID = selectedItem?.id {
            selectedItem = items.first { $0.id == selectedID }
        }
    }

    func changeSort(to sort: WorkshopCatalogSort) {
        guard selectedSort != sort else { return }
        selectedSort = sort
        load()
    }

    func submitSearch() {
        load()
    }

    func clearSearch() {
        searchText = ""
        load()
    }

    func selectTag(_ tag: String) {
        filters.selectItemTag(tag)
        load()
    }

    func applyFilters(_ filters: WorkshopCatalogFilters) {
        guard self.filters != filters else { return }
        self.filters = filters
        load()
    }

    func removeFilter(tag: String) {
        filters.removeTag(tag)
        load()
    }

    func clearFilters() {
        guard filters.activeCount > 0 else { return }
        filters.reset()
        load()
    }

    func loadMoreIfNeeded(appearingItemID: String) {
        guard WorkshopCatalogPagination.shouldLoadMore(
            appearingItemID: appearingItemID,
            itemIDs: items.map(\.id),
            isLoading: isLoading,
            hasMorePages: hasMorePages
        ) else {
            return
        }
        page += 1
        load(reset: false)
    }
}
