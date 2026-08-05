import Foundation
import Testing
@testable import WallpaperWorkshopDownloader

struct WallpaperProjectResolverTests {
    @Test
    func resolvesVideoProject() throws {
        let directory = temporaryDirectory()
        let videoURL = directory.appendingPathComponent("loop.mp4")
        let projectURL = directory.appendingPathComponent("project.json")
        try Data().write(to: videoURL)
        try Data(
            """
            {"type":"video","file":"loop.mp4"}
            """.utf8
        ).write(to: projectURL)

        let project = try WallpaperProjectResolver.resolve(
            itemID: "42",
            title: "Loop",
            in: directory
        )

        #expect(project.itemID == "42")
        #expect(project.kind == .video)
        #expect(project.mediaURL.lastPathComponent == "loop.mp4")
    }

    @Test
    func rejectsProprietarySceneProject() throws {
        let directory = temporaryDirectory()
        let projectURL = directory.appendingPathComponent("project.json")
        try Data(
            """
            {"type":"scene","file":"scene.pkg"}
            """.utf8
        ).write(to: projectURL)

        #expect(throws: WallpaperProjectError.unsupportedScene) {
            try WallpaperProjectResolver.resolve(
                itemID: "43",
                title: "Scene",
                in: directory
            )
        }
        #expect(
            WallpaperProjectError.unsupportedScene.errorDescription?
                .contains("пока не содержит совместимый scene runtime") == true
        )
    }

    @Test
    func downloadedFileDetectionIgnoresEmptyFolders() throws {
        let emptyDirectory = temporaryDirectory()
        #expect(
            WallpaperProjectResolver.containsDownloadedFiles(
                in: emptyDirectory
            ) == false
        )

        try Data().write(
            to: emptyDirectory.appendingPathComponent("wallpaper.mp4")
        )
        #expect(
            WallpaperProjectResolver.containsDownloadedFiles(
                in: emptyDirectory
            )
        )
    }

    private func temporaryDirectory() -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        return directory
    }
}
