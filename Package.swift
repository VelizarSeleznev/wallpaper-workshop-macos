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
    ],
    targets: [
        .executableTarget(
            name: "WallpaperWorkshopDownloader"
        ),
        .testTarget(
            name: "WallpaperWorkshopDownloaderTests",
            dependencies: ["WallpaperWorkshopDownloader"]
        ),
    ]
)
