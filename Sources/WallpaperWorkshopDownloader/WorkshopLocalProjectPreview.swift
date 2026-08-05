import AppKit
import AVFoundation
import QuartzCore
import SwiftUI
import WebKit
import WESceneKit

private enum WorkshopLocalPreviewPayload: Sendable {
    case video(URL)
    case encodedImage(Data)
    case web(URL, readAccessURL: URL)
}

@MainActor
private final class WorkshopLocalPreviewModel: ObservableObject {
    enum State {
        case loading
        case video(URL)
        case image(NSImage)
        case web(URL, readAccessURL: URL)
        case failure(String)
    }

    @Published private(set) var state: State = .loading

    func load(itemID: String, title: String) async {
        state = .loading
        let directory = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(
                "Wallpaper Engine Workshop",
                isDirectory: true
            )
            .appendingPathComponent(itemID, isDirectory: true)

        do {
            let payload = try await Task.detached(priority: .userInitiated) {
                let project = try WallpaperProjectResolver.resolve(
                    itemID: itemID,
                    title: title,
                    in: directory
                )
                switch project.kind {
                case .video:
                    guard ["mp4", "mov", "m4v"].contains(
                        project.mediaURL.pathExtension.lowercased()
                    ) else {
                        throw WallpaperProjectError.unsupportedFormat(
                            project.mediaURL.pathExtension.lowercased()
                        )
                    }
                    return WorkshopLocalPreviewPayload.video(project.mediaURL)
                case .gif, .image:
                    return .encodedImage(try Data(contentsOf: project.mediaURL))
                case .web:
                    return .web(
                        project.mediaURL,
                        readAccessURL: project.readAccessURL
                    )
                case .scene:
                    let frame = try SceneStaticFrameResolver.resolve(
                        packageURL: project.scenePackageURL ?? project.mediaURL
                    )
                    return .encodedImage(frame.imageData)
                }
            }.value

            try Task.checkCancellation()
            switch payload {
            case let .video(url):
                state = .video(url)
            case let .encodedImage(data):
                guard let image = NSImage(data: data) else {
                    throw URLError(.cannotDecodeContentData)
                }
                state = .image(image)
            case let .web(url, readAccessURL):
                state = .web(url, readAccessURL: readAccessURL)
            }
        } catch is CancellationError {
            return
        } catch {
            state = .failure(error.localizedDescription)
        }
    }
}

struct WorkshopLocalProjectPreview: View {
    let itemID: String
    let title: String
    let fallbackURL: URL?
    @StateObject private var model = WorkshopLocalPreviewModel()

    var body: some View {
        Group {
            switch model.state {
            case .loading:
                ZStack {
                    fallbackPoster
                        .opacity(0.36)
                    ProgressView()
                        .controlSize(.small)
                }
            case let .video(url):
                WorkshopLoopingVideoPreview(url: url)
            case let .image(image):
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case let .web(url, readAccessURL):
                WorkshopWebPreview(
                    url: url,
                    readAccessURL: readAccessURL
                )
            case let .failure(message):
                ZStack {
                    fallbackPoster
                        .opacity(0.38)
                    Text("local preview unavailable · \(message)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(WorkshopVisualStyle.secondaryText)
                        .padding(10)
                        .background(Color.black.opacity(0.7), in: Capsule())
                        .padding(20)
                }
            }
        }
        .task(id: itemID) {
            await model.load(itemID: itemID, title: title)
        }
    }

    @ViewBuilder
    private var fallbackPoster: some View {
        if let fallbackURL {
            WorkshopPreviewImage(
                url: fallbackURL,
                animated: false,
                maxPixelSize: 1_200
            )
        } else {
            ZStack {
                WorkshopVisualStyle.canvas
                Image(systemName: "photo")
                    .font(.system(size: 32, weight: .light))
                    .foregroundStyle(WorkshopVisualStyle.inkQuiet)
            }
        }
    }
}

private struct WorkshopLoopingVideoPreview: NSViewRepresentable {
    let url: URL

    final class Coordinator {
        var player: AVQueuePlayer?
        var looper: AVPlayerLooper?
        var currentURL: URL?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> WorkshopVideoPreviewView {
        WorkshopVideoPreviewView()
    }

    func updateNSView(
        _ view: WorkshopVideoPreviewView,
        context: Context
    ) {
        if context.coordinator.currentURL != url {
            let item = AVPlayerItem(url: url)
            let player = AVQueuePlayer()
            player.isMuted = true
            let looper = AVPlayerLooper(
                player: player,
                templateItem: item
            )
            context.coordinator.player = player
            context.coordinator.looper = looper
            context.coordinator.currentURL = url
            view.playerLayer.player = player
            player.play()
        }
    }

    static func dismantleNSView(
        _ view: WorkshopVideoPreviewView,
        coordinator: Coordinator
    ) {
        coordinator.player?.pause()
        coordinator.looper?.disableLooping()
        coordinator.player = nil
        coordinator.looper = nil
        coordinator.currentURL = nil
        view.playerLayer.player = nil
    }
}

private final class WorkshopVideoPreviewView: NSView {
    let playerLayer = AVPlayerLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        playerLayer.videoGravity = .resizeAspect
        layer?.addSublayer(playerLayer)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }
}

private struct WorkshopWebPreview: NSViewRepresentable {
    let url: URL
    let readAccessURL: URL

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.setValue(false, forKey: "drawsBackground")
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        if view.url != url {
            view.loadFileURL(url, allowingReadAccessTo: readAccessURL)
        }
    }

    static func dismantleNSView(_ view: WKWebView, coordinator: Void) {
        view.stopLoading()
        view.loadHTMLString("", baseURL: nil)
    }
}
