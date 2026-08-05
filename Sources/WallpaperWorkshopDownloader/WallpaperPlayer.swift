import AppKit
import AVFoundation
import CoreGraphics
import Darwin
import Foundation
import QuartzCore
import WebKit

// Desktop-level window and looping playback architecture adapted from Luviosa
// by Shubi (ibuhs/Luviosa), GPL-3.0. This local integration was substantially
// modified on 2026-07-27 to resolve Wallpaper Engine projects, support web/GIF
// playback, convert unsupported video containers, and use one storefront UI.

enum WallpaperPlaybackKind: String, Codable, Sendable {
    case video
    case gif
    case image
    case web
}

struct ResolvedWallpaperProject: Codable, Equatable, Sendable {
    let itemID: String
    let title: String
    let kind: WallpaperPlaybackKind
    let mediaURL: URL
    let readAccessURL: URL
}

enum WallpaperProjectError: LocalizedError, Equatable {
    case noDownloadedFiles
    case missingMedia(String)
    case unsupportedScene
    case unsupportedApplication
    case unsupportedFormat(String)
    case conversionUnavailable
    case conversionFailed(String)

    var errorDescription: String? {
        switch self {
        case .noDownloadedFiles:
            "В папке нет проекта Wallpaper Engine."
        case let .missingMedia(name):
            "В проекте указан файл \(name), но его нет в загрузке."
        case .unsupportedScene:
            "Это сцена Wallpaper Engine (scene.pkg). "
                + "Этот билд пока не содержит совместимый scene runtime."
        case .unsupportedApplication:
            "Этот проект запускает Windows-приложение и не работает на macOS."
        case let .unsupportedFormat(extensionName):
            "Формат .\(extensionName) пока не поддерживается плеером."
        case .conversionUnavailable:
            "Для этого видео нужен FFmpeg, но он не найден."
        case let .conversionFailed(details):
            "FFmpeg не смог подготовить видео. \(details)"
        }
    }
}

enum WallpaperProjectResolver {
    private static let directVideoExtensions = ["mp4", "mov", "m4v"]
    private static let convertibleVideoExtensions = [
        "webm", "mkv", "avi", "wmv", "flv", "mpeg", "mpg",
    ]

    static func resolve(
        itemID: String,
        title: String,
        in itemDirectory: URL
    ) throws -> ResolvedWallpaperProject {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: itemDirectory.path) else {
            throw WallpaperProjectError.noDownloadedFiles
        }

        let directProjectJSON = itemDirectory
            .appendingPathComponent("project.json")
        let projectJSON = fileManager.fileExists(
            atPath: directProjectJSON.path
        )
            ? directProjectJSON
            : firstFile(named: "project.json", inside: itemDirectory)

        if let projectJSON {
            let data = try Data(contentsOf: projectJSON)
            let object = try JSONSerialization.jsonObject(with: data)
            guard let dictionary = object as? [String: Any] else {
                throw WallpaperProjectError.noDownloadedFiles
            }

            let projectType = (dictionary["type"] as? String)?
                .lowercased() ?? ""
            let fileName = dictionary["file"] as? String

            switch projectType {
            case "scene":
                throw WallpaperProjectError.unsupportedScene
            case "application":
                throw WallpaperProjectError.unsupportedApplication
            case "video", "web":
                guard let fileName, !fileName.isEmpty else {
                    throw WallpaperProjectError.missingMedia("<не указан>")
                }
                let mediaURL = projectJSON.deletingLastPathComponent()
                    .appendingPathComponent(fileName)
                guard fileManager.fileExists(atPath: mediaURL.path) else {
                    throw WallpaperProjectError.missingMedia(fileName)
                }
                return try project(
                    itemID: itemID,
                    title: title,
                    mediaURL: mediaURL,
                    readAccessURL: projectJSON.deletingLastPathComponent(),
                    declaredType: projectType
                )
            default:
                break
            }
        }

        let candidates = allFiles(inside: itemDirectory)
        let preference = [
            "mp4", "mov", "m4v", "webm", "mkv", "gif", "html", "htm",
        ]

        for extensionName in preference {
            if let mediaURL = candidates.first(where: {
                $0.pathExtension.lowercased() == extensionName
            }) {
                return try project(
                    itemID: itemID,
                    title: title,
                    mediaURL: mediaURL,
                    readAccessURL: itemDirectory,
                    declaredType: ""
                )
            }
        }

        throw WallpaperProjectError.noDownloadedFiles
    }

    static func containsDownloadedFiles(in directory: URL) -> Bool {
        allFiles(inside: directory).contains { fileURL in
            let name = fileURL.lastPathComponent
            return name != "depot.config" && name != ".DS_Store"
        }
    }

    private static func project(
        itemID: String,
        title: String,
        mediaURL: URL,
        readAccessURL: URL,
        declaredType: String
    ) throws -> ResolvedWallpaperProject {
        let extensionName = mediaURL.pathExtension.lowercased()
        let kind: WallpaperPlaybackKind

        if declaredType == "web" || ["html", "htm"].contains(extensionName) {
            kind = .web
        } else if extensionName == "gif" {
            kind = .gif
        } else if directVideoExtensions.contains(extensionName)
                    || convertibleVideoExtensions.contains(extensionName)
        {
            kind = .video
        } else if ["png", "jpg", "jpeg", "heic"].contains(extensionName) {
            kind = .image
        } else {
            throw WallpaperProjectError.unsupportedFormat(extensionName)
        }

        return ResolvedWallpaperProject(
            itemID: itemID,
            title: title,
            kind: kind,
            mediaURL: mediaURL,
            readAccessURL: readAccessURL
        )
    }

    private static func firstFile(named name: String, inside directory: URL) -> URL? {
        allFiles(inside: directory).first {
            $0.lastPathComponent.caseInsensitiveCompare(name) == .orderedSame
        }
    }

    private static func allFiles(inside directory: URL) -> [URL] {
        var results: [URL] = []
        collectFilesPOSIX(inside: directory, into: &results)
        return results
    }

    private static func collectFilesPOSIX(
        inside directory: URL,
        into results: inout [URL]
    ) {
        guard let handle = opendir(directory.path) else { return }
        defer { closedir(handle) }

        while let entry = readdir(handle) {
            let name = withUnsafePointer(to: entry.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: 1) {
                    String(cString: $0)
                }
            }
            guard name != ".", name != "..", !name.hasPrefix(".") else {
                continue
            }

            let child = directory.appendingPathComponent(name)
            var metadata = stat()
            guard lstat(child.path, &metadata) == 0 else { continue }
            let fileType = metadata.st_mode & S_IFMT
            if fileType == S_IFDIR {
                collectFilesPOSIX(inside: child, into: &results)
            } else if fileType == S_IFREG {
                results.append(child)
            }
        }
    }
}

@MainActor
final class WallpaperPlayerController: ObservableObject {
    enum State: Equatable {
        case idle
        case preparing
        case playing
        case paused
        case failure
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var statusMessage = "Живые обои не выбраны."
    @Published private(set) var activeItemID: String?
    @Published private(set) var activeTitle: String?
    @Published private(set) var activeKind: WallpaperPlaybackKind?
    @Published private(set) var lastRequestedItemID: String?
    @Published private(set) var downloadedItemIDs: Set<String> = []

    var displayedItemID: String? {
        switch state {
        case .preparing, .failure:
            lastRequestedItemID
        default:
            activeItemID
        }
    }

    private var playbacks: [IntegratedWallpaperPlayback] = []
    private var screenObserver: NSObjectProtocol?
    private var activeProject: ResolvedWallpaperProject?

    private enum Keys {
        static let activeProject = "WallpaperWorkshop.activeProject"
    }

    init() {
        observeScreens()
        restoreActiveWallpaper()
    }

    func hasDownloadedItem(_ itemID: String) -> Bool {
        downloadedItemIDs.contains(itemID)
            || WallpaperProjectResolver.containsDownloadedFiles(
                in: itemDirectory(for: itemID)
            )
    }

    func install(itemID: String, title: String) async {
        lastRequestedItemID = itemID
        state = .preparing
        statusMessage = "Проверяю формат проекта…"

        do {
            let itemDirectory = itemDirectory(for: itemID)
            var project = try await Task.detached(priority: .userInitiated) {
                try WallpaperProjectResolver.resolve(
                    itemID: itemID,
                    title: title,
                    in: itemDirectory
                )
            }.value

            if project.kind == .video,
               !["mp4", "mov", "m4v"].contains(
                   project.mediaURL.pathExtension.lowercased()
               )
            {
                statusMessage = "Готовлю видео для macOS через FFmpeg…"
                project = try await prepareVideo(project)
            }

            downloadedItemIDs.insert(itemID)
            apply(project)
            persist(project)
            state = .playing
            statusMessage = playbackDescription(for: project)
        } catch {
            state = .failure
            statusMessage = error.localizedDescription
        }
    }

    func pause() {
        guard state == .playing else { return }
        playbacks.forEach { $0.pause() }
        state = .paused
        statusMessage = "Обои на паузе."
    }

    func resume() {
        guard state == .paused else { return }
        playbacks.forEach { $0.resume() }
        state = .playing
        if let activeProject {
            statusMessage = playbackDescription(for: activeProject)
        }
    }

    func stop() {
        tearDownPlaybacks()
        activeProject = nil
        activeItemID = nil
        activeTitle = nil
        activeKind = nil
        lastRequestedItemID = nil
        state = .idle
        statusMessage = "Живые обои выключены."
        UserDefaults.standard.removeObject(forKey: Keys.activeProject)
    }

    private func itemDirectory(for itemID: String) -> URL {
        Self.downloadRootDirectory()
            .appendingPathComponent(itemID, isDirectory: true)
    }

    nonisolated private static func downloadRootDirectory() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(
                "Wallpaper Engine Workshop",
                isDirectory: true
            )
    }

    private func apply(_ project: ResolvedWallpaperProject) {
        tearDownPlaybacks()
        activeProject = project
        activeItemID = project.itemID
        lastRequestedItemID = project.itemID
        activeTitle = project.title
        activeKind = project.kind

        for screen in NSScreen.screens {
            let playback = IntegratedWallpaperPlayback(project: project)
            playback.install(on: screen)
            playbacks.append(playback)
        }
    }

    private func tearDownPlaybacks() {
        playbacks.forEach { $0.tearDown() }
        playbacks.removeAll()
    }

    private func persist(_ project: ResolvedWallpaperProject) {
        if let data = try? JSONEncoder().encode(project) {
            UserDefaults.standard.set(data, forKey: Keys.activeProject)
        }
    }

    private func restoreActiveWallpaper() {
        guard
            let data = UserDefaults.standard.data(forKey: Keys.activeProject),
            let project = try? JSONDecoder().decode(
                ResolvedWallpaperProject.self,
                from: data
            ),
            FileManager.default.fileExists(atPath: project.mediaURL.path)
        else {
            return
        }

        apply(project)
        state = .playing
        statusMessage = playbackDescription(for: project)
    }

    private func observeScreens() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let project = self.activeProject else { return }
                self.apply(project)
            }
        }
    }

    private func playbackDescription(
        for project: ResolvedWallpaperProject
    ) -> String {
        let kind = switch project.kind {
        case .video: "Видео играет на рабочем столе."
        case .gif: "GIF играет на рабочем столе."
        case .image: "Изображение установлено на рабочий стол."
        case .web: "Web-обои работают на рабочем столе."
        }
        return kind
    }

    private func prepareVideo(
        _ project: ResolvedWallpaperProject
    ) async throws -> ResolvedWallpaperProject {
        let outputURL = playerCacheDirectory()
            .appendingPathComponent("\(project.itemID).mp4")

        if FileManager.default.fileExists(atPath: outputURL.path) {
            return ResolvedWallpaperProject(
                itemID: project.itemID,
                title: project.title,
                kind: .video,
                mediaURL: outputURL,
                readAccessURL: outputURL.deletingLastPathComponent()
            )
        }

        let preparedURL = try await Self.convertVideo(
            inputURL: project.mediaURL,
            outputURL: outputURL
        )
        return ResolvedWallpaperProject(
            itemID: project.itemID,
            title: project.title,
            kind: .video,
            mediaURL: preparedURL,
            readAccessURL: preparedURL.deletingLastPathComponent()
        )
    }

    private func playerCacheDirectory() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support", isDirectory: true)
            .appendingPathComponent("Wallpaper Workshop", isDirectory: true)
            .appendingPathComponent("PlayerCache", isDirectory: true)
    }

    nonisolated private static func convertVideo(
        inputURL: URL,
        outputURL: URL
    ) async throws -> URL {
        try await Task.detached(priority: .utility) {
            let fileManager = FileManager.default
            try fileManager.createDirectory(
                at: outputURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )

            let ffmpegCandidates = [
                "/opt/homebrew/bin/ffmpeg",
                "/usr/local/bin/ffmpeg",
            ]
            guard let ffmpeg = ffmpegCandidates.first(where: {
                fileManager.isExecutableFile(atPath: $0)
            }) else {
                throw WallpaperProjectError.conversionUnavailable
            }

            let hardwareArguments = [
                "-hide_banner", "-loglevel", "error", "-y",
                "-i", inputURL.path,
                "-map", "0:v:0",
                "-c:v", "h264_videotoolbox",
                "-b:v", "18M",
                "-pix_fmt", "yuv420p",
                "-an",
                outputURL.path,
            ]

            var result = try runFFmpeg(
                executable: ffmpeg,
                arguments: hardwareArguments
            )

            if result.status != 0 {
                let softwareArguments = [
                    "-hide_banner", "-loglevel", "error", "-y",
                    "-i", inputURL.path,
                    "-map", "0:v:0",
                    "-c:v", "libx264",
                    "-preset", "medium",
                    "-crf", "18",
                    "-pix_fmt", "yuv420p",
                    "-an",
                    outputURL.path,
                ]
                result = try runFFmpeg(
                    executable: ffmpeg,
                    arguments: softwareArguments
                )
            }

            guard result.status == 0,
                  fileManager.fileExists(atPath: outputURL.path)
            else {
                throw WallpaperProjectError.conversionFailed(
                    result.error.trimmingCharacters(in: .whitespacesAndNewlines)
                )
            }
            return outputURL
        }.value
    }

    nonisolated private static func runFFmpeg(
        executable: String,
        arguments: [String]
    ) throws -> (status: Int32, error: String) {
        let process = Process()
        let errorPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errorPipe
        try process.run()
        process.waitUntilExit()
        let data = errorPipe.fileHandleForReading.readDataToEndOfFile()
        return (
            process.terminationStatus,
            String(data: data, encoding: .utf8) ?? ""
        )
    }
}

private final class IntegratedWallpaperWindow: NSWindow {
    init(screen: NSScreen) {
        super.init(
            contentRect: screen.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        setFrame(screen.frame, display: false)
        level = NSWindow.Level(
            Int(CGWindowLevelForKey(.desktopWindow)) - 1
        )
        collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle,
            .fullScreenAuxiliary,
        ]
        isOpaque = false
        backgroundColor = .black
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        sharingType = .readOnly
        animationBehavior = .none

        let view = NSView(
            frame: CGRect(origin: .zero, size: screen.frame.size)
        )
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.black.cgColor
        contentView = view
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
private final class IntegratedWallpaperPlayback {
    let project: ResolvedWallpaperProject

    private var window: IntegratedWallpaperWindow?
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var playerLayer: AVPlayerLayer?
    private var imageView: NSImageView?
    private var webView: WKWebView?

    init(project: ResolvedWallpaperProject) {
        self.project = project
    }

    func install(on screen: NSScreen) {
        let wallpaperWindow = IntegratedWallpaperWindow(screen: screen)
        window = wallpaperWindow
        guard let contentView = wallpaperWindow.contentView else { return }

        switch project.kind {
        case .video:
            installVideo(in: contentView, screen: screen)
        case .gif, .image:
            installImage(in: contentView)
        case .web:
            installWeb(in: contentView)
        }

        wallpaperWindow.setFrame(screen.frame, display: true)
        wallpaperWindow.orderFrontRegardless()
    }

    func pause() {
        player?.pause()
        imageView?.animates = false
        webView?.evaluateJavaScript(
            "document.querySelectorAll('video,audio').forEach(m => m.pause());"
        )
    }

    func resume() {
        player?.play()
        if project.kind == .gif {
            imageView?.animates = true
        }
        webView?.evaluateJavaScript(
            "document.querySelectorAll('video,audio').forEach(m => m.play());"
        )
    }

    func tearDown() {
        player?.pause()
        playerLayer?.removeFromSuperlayer()
        webView?.stopLoading()
        webView?.removeFromSuperview()
        imageView?.removeFromSuperview()
        looper = nil
        player = nil
        playerLayer = nil
        webView = nil
        imageView = nil
        window?.orderOut(nil)
        window?.close()
        window = nil
    }

    private func installVideo(in contentView: NSView, screen: NSScreen) {
        let item = AVPlayerItem(url: project.mediaURL)
        let queuePlayer = AVQueuePlayer()
        queuePlayer.actionAtItemEnd = .advance
        queuePlayer.isMuted = true
        let playerLooper = AVPlayerLooper(
            player: queuePlayer,
            templateItem: item
        )

        let layer = AVPlayerLayer(player: queuePlayer)
        layer.frame = contentView.bounds
        layer.videoGravity = .resizeAspectFill
        layer.contentsScale = screen.backingScaleFactor
        layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        contentView.layer?.addSublayer(layer)

        player = queuePlayer
        looper = playerLooper
        playerLayer = layer
        queuePlayer.play()
    }

    private func installImage(in contentView: NSView) {
        guard let image = NSImage(contentsOf: project.mediaURL) else { return }
        let view = NSImageView(frame: contentView.bounds)
        view.autoresizingMask = [.width, .height]
        view.image = image
        view.imageAlignment = .alignCenter
        view.imageScaling = .scaleProportionallyUpOrDown
        view.animates = project.kind == .gif
        contentView.addSubview(view)
        imageView = view
    }

    private func installWeb(in contentView: NSView) {
        let configuration = WKWebViewConfiguration()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.userContentController.addUserScript(
            WKUserScript(
                source: """
                addEventListener('DOMContentLoaded', () => {
                  document.querySelectorAll('video,audio').forEach(media => {
                    media.muted = true;
                    media.loop = true;
                    media.play().catch(() => {});
                  });
                });
                """,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: false
            )
        )

        let view = WKWebView(
            frame: contentView.bounds,
            configuration: configuration
        )
        view.autoresizingMask = [.width, .height]
        view.setValue(false, forKey: "drawsBackground")
        view.loadFileURL(
            project.mediaURL,
            allowingReadAccessTo: project.readAccessURL
        )
        contentView.addSubview(view)
        webView = view
    }
}
