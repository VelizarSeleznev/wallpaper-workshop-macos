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
    func resolvesSiblingPackageWhenProjectNamesInternalSceneJSON() throws {
        let directory = temporaryDirectory()
        let projectURL = directory.appendingPathComponent("project.json")
        let packageURL = directory.appendingPathComponent("scene.pkg")
        try Data().write(to: packageURL)
        try Data(
            """
            {"type":"scene","file":"scene.json"}
            """.utf8
        ).write(to: projectURL)

        let project = try WallpaperProjectResolver.resolve(
            itemID: "43",
            title: "Scene",
            in: directory
        )

        #expect(project.kind == .scene)
        #expect(project.mediaURL == packageURL)
        #expect(project.scenePackageURL == packageURL)
    }

    @Test
    func rejectsMediaOutsideProjectDirectory() throws {
        let directory = temporaryDirectory()
        let projectURL = directory.appendingPathComponent("project.json")
        try Data(
            #"{"type":"video","file":"../loop.mp4"}"#.utf8
        ).write(to: projectURL)

        #expect(throws: WallpaperProjectError.self) {
            try WallpaperProjectResolver.resolve(
                itemID: "44",
                title: "Unsafe video",
                in: directory
            )
        }
    }

    @Test
    func rejectsScenePackageSymlinkOutsideProjectDirectory() throws {
        let directory = temporaryDirectory()
        let externalDirectory = temporaryDirectory()
        let externalPackage = externalDirectory.appendingPathComponent("scene.pkg")
        let linkedPackage = directory.appendingPathComponent("scene.pkg")
        try Data().write(to: externalPackage)
        try FileManager.default.createSymbolicLink(
            at: linkedPackage,
            withDestinationURL: externalPackage
        )
        try Data(
            #"{"type":"scene","file":"scene.pkg"}"#.utf8
        ).write(to: directory.appendingPathComponent("project.json"))

        #expect(throws: WallpaperProjectError.self) {
            try WallpaperProjectResolver.resolve(
                itemID: "45",
                title: "Symlinked scene",
                in: directory
            )
        }
    }

    @Test
    func decodesPersistedProjectFromBeforeSceneRuntime() throws {
        let data = Data(
            #"""
            {
              "itemID":"42",
              "title":"Loop",
              "kind":"video",
              "mediaURL":"file:///tmp/loop.mp4",
              "readAccessURL":"file:///tmp"
            }
            """#.utf8
        )

        let project = try JSONDecoder().decode(
            ResolvedWallpaperProject.self,
            from: data
        )

        #expect(project.kind == .video)
        #expect(project.scenePackageURL == nil)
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
