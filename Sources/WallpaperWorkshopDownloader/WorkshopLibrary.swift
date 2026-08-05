import AppKit
import Foundation

struct WorkshopLibraryItem: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let kind: String
    let sizeBytes: Int64
    let directoryURL: URL
    let previewURL: URL?
    let tags: [String]

    func addingTags(_ tags: [String]) -> Self {
        Self(
            id: id,
            title: title,
            kind: kind,
            sizeBytes: sizeBytes,
            directoryURL: directoryURL,
            previewURL: previewURL,
            tags: tags
        )
    }
}

enum WorkshopLibraryScanner {
    static func scan(rootDirectory: URL) -> [WorkshopLibraryItem] {
        let fileManager = FileManager.default
        guard
            let directories = try? fileManager.contentsOfDirectory(
                at: rootDirectory,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
        else {
            return []
        }

        return directories.compactMap { directory in
            guard
                (try? directory.resourceValues(
                    forKeys: [.isDirectoryKey]
                ).isDirectory) == true,
                WallpaperProjectResolver.containsDownloadedFiles(in: directory)
            else {
                return nil
            }

            return item(in: directory, fileManager: fileManager)
        }
        .sorted {
            $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
    }

    private static func item(
        in directory: URL,
        fileManager: FileManager
    ) -> WorkshopLibraryItem {
        let itemID = directory.lastPathComponent
        let projectURL = directory.appendingPathComponent("project.json")
        let project = projectDictionary(at: projectURL)
        let title = nonEmpty(project?["title"] as? String) ?? itemID
        let declaredType = nonEmpty(project?["type"] as? String)?.uppercased()
        let fileName = nonEmpty(project?["file"] as? String)
        let kind = declaredType ?? fileName.flatMap {
            kindForExtension(URL(fileURLWithPath: $0).pathExtension)
        } ?? "ФАЙЛЫ"
        let previewName = nonEmpty(project?["preview"] as? String)
        let previewURL = previewName.flatMap {
            existingURL(directory.appendingPathComponent($0), fileManager)
        } ?? existingURL(
            directory.appendingPathComponent("preview.jpg"),
            fileManager
        )

        return WorkshopLibraryItem(
            id: itemID,
            title: title,
            kind: kind,
            sizeBytes: directorySize(directory, fileManager: fileManager),
            directoryURL: directory,
            previewURL: previewURL,
            tags: []
        )
    }

    private static func projectDictionary(
        at url: URL
    ) -> [String: Any]? {
        guard
            let data = try? Data(contentsOf: url),
            let object = try? JSONSerialization.jsonObject(with: data)
        else {
            return nil
        }
        return object as? [String: Any]
    }

    private static func directorySize(
        _ directory: URL,
        fileManager: FileManager
    ) -> Int64 {
        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: []
        ) else {
            return 0
        }

        var result: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard
                let values = try? fileURL.resourceValues(
                    forKeys: [.isRegularFileKey, .fileSizeKey]
                ),
                values.isRegularFile == true
            else {
                continue
            }
            result += Int64(values.fileSize ?? 0)
        }
        return result
    }

    private static func kindForExtension(_ extensionName: String) -> String {
        switch extensionName.lowercased() {
        case "mp4", "mov", "m4v", "webm", "mkv", "avi":
            "VIDEO"
        case "gif":
            "GIF"
        case "html", "htm":
            "WEB"
        case "png", "jpg", "jpeg", "heic":
            "IMAGE"
        default:
            extensionName.isEmpty ? "ФАЙЛЫ" : extensionName.uppercased()
        }
    }

    private static func existingURL(
        _ url: URL,
        _ fileManager: FileManager
    ) -> URL? {
        fileManager.fileExists(atPath: url.path) ? url : nil
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

@MainActor
final class WorkshopLibraryViewModel: ObservableObject {
    @Published private(set) var items: [WorkshopLibraryItem] = []
    @Published var selectedItem: WorkshopLibraryItem?
    @Published var searchText = ""
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private var loadTask: Task<Void, Never>?
    private var tagsTask: Task<Void, Never>?

    var filteredItems: [WorkshopLibraryItem] {
        let query = searchText.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard !query.isEmpty else { return items }
        return items.filter { item in
            item.title.localizedCaseInsensitiveContains(query)
                || item.id.localizedCaseInsensitiveContains(query)
                || item.kind.localizedCaseInsensitiveContains(query)
                || item.tags.contains {
                    $0.localizedCaseInsensitiveContains(query)
                }
        }
    }

    var rootDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(
                "Wallpaper Engine Workshop",
                isDirectory: true
            )
    }

    func load() {
        loadTask?.cancel()
        tagsTask?.cancel()
        isLoading = true
        errorMessage = nil
        let rootDirectory = rootDirectory

        loadTask = Task { [weak self] in
            guard let self else { return }
            let scanned = await Task.detached(priority: .userInitiated) {
                WorkshopLibraryScanner.scan(rootDirectory: rootDirectory)
            }.value
            guard !Task.isCancelled else { return }

            items = scanned
            if let selectedID = selectedItem?.id {
                selectedItem = items.first { $0.id == selectedID }
            }
            isLoading = false

            let itemIDs = scanned.map(\.id)
            tagsTask = Task { [weak self] in
                guard let self else { return }
                let tagsByID = try? await WorkshopDetailsService().fetchTags(
                    itemIDs: itemIDs
                )
                guard !Task.isCancelled, let tagsByID else { return }
                items = items.map { item in
                    item.addingTags(tagsByID[item.id] ?? [])
                }
                if let selectedID = selectedItem?.id {
                    selectedItem = items.first { $0.id == selectedID }
                }
            }
        }
    }

    func reveal(_ item: WorkshopLibraryItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.directoryURL])
    }

    func moveToTrash(_ item: WorkshopLibraryItem) async {
        do {
            try await Task.detached(priority: .userInitiated) {
                var resultingURL: NSURL?
                try FileManager.default.trashItem(
                    at: item.directoryURL,
                    resultingItemURL: &resultingURL
                )
            }.value
            if selectedItem?.id == item.id {
                selectedItem = nil
            }
            load()
        } catch {
            errorMessage = "Не удалось переместить загрузку в Корзину: "
                + error.localizedDescription
        }
    }
}
