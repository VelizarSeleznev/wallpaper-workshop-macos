import Foundation
import Testing
@testable import WallpaperWorkshopDownloader

struct WorkshopLibraryTests {
    @Test
    func scansDownloadedProjectsAndReadsMetadata() throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let itemDirectory = root
            .appendingPathComponent("3768472280", isDirectory: true)
        try fileManager.createDirectory(
            at: itemDirectory,
            withIntermediateDirectories: true
        )
        defer { try? fileManager.removeItem(at: root) }

        let project = """
        {
          "title": "Black rose among white lilies",
          "type": "video",
          "file": "wallpaper.mp4",
          "preview": "preview.jpg"
        }
        """
        try Data(project.utf8).write(
            to: itemDirectory.appendingPathComponent("project.json")
        )
        try Data(repeating: 1, count: 128).write(
            to: itemDirectory.appendingPathComponent("wallpaper.mp4")
        )
        try Data(repeating: 2, count: 32).write(
            to: itemDirectory.appendingPathComponent("preview.jpg")
        )

        let items = WorkshopLibraryScanner.scan(rootDirectory: root)
        let item = try #require(items.first)

        #expect(item.id == "3768472280")
        #expect(item.title == "Black rose among white lilies")
        #expect(item.kind == "VIDEO")
        #expect(item.previewURL?.lastPathComponent == "preview.jpg")
        #expect(item.sizeBytes >= 160)
    }
}
