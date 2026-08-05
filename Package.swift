// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "WallpaperWorkshopDownloader",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(
            name: "WallpaperWorkshopDownloader",
            targets: ["WallpaperWorkshopDownloader"]
        ),
        .executable(
            name: "we-scene-inspect",
            targets: ["WESceneInspectorCLI"]
        ),
    ],
    targets: [
        .executableTarget(
            name: "WallpaperWorkshopDownloader",
            dependencies: ["WESceneKit"]
        ),
        .target(
            name: "WESceneRuntime",
            publicHeadersPath: "include"
        ),
        .target(
            name: "WESceneKit",
            dependencies: ["WESceneRuntime"]
        ),
        .executableTarget(
            name: "WESceneInspectorCLI",
            dependencies: ["WESceneKit"]
        ),
        .testTarget(
            name: "WallpaperWorkshopDownloaderTests",
            dependencies: ["WallpaperWorkshopDownloader", "WESceneKit"]
        ),
    ],
    cxxLanguageStandard: .cxx20
)
