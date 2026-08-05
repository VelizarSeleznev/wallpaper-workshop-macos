import AppKit
import SwiftUI

@MainActor
final class WorkshopImageLoader: ObservableObject {
    @Published private(set) var image: NSImage?
    @Published private(set) var failed = false

    func load(
        _ url: URL,
        animated: Bool,
        maxPixelSize: Int,
        delay: Duration
    ) async {
        image = nil
        failed = false

        do {
            if delay > .zero {
                try await Task.sleep(for: delay)
            }
            try Task.checkCancellation()

            if animated {
                let data = try await WorkshopImageNetwork.load(url)
                try Task.checkCancellation()
                guard let loadedImage = NSImage(data: data) else {
                    throw URLError(.cannotDecodeContentData)
                }
                image = loadedImage
            } else {
                let decoded = try await WorkshopImageRepository.shared.image(
                    for: url,
                    maxPixelSize: maxPixelSize
                )
                try Task.checkCancellation()
                image = NSImage(
                    cgImage: decoded.cgImage,
                    size: decoded.pixelSize
                )
            }
        } catch is CancellationError {
            return
        } catch {
            failed = true
        }
    }
}

struct WorkshopPreviewImage: View {
    private struct LoadID: Hashable {
        let url: URL
        let animated: Bool
        let maxPixelSize: Int
    }

    let url: URL
    let animated: Bool
    let maxPixelSize: Int
    let loadDelay: Duration
    @StateObject private var loader = WorkshopImageLoader()

    init(
        url: URL,
        animated: Bool,
        maxPixelSize: Int = 480,
        loadDelay: Duration = .zero
    ) {
        self.url = url
        self.animated = animated
        self.maxPixelSize = maxPixelSize
        self.loadDelay = loadDelay
    }

    var body: some View {
        Group {
            if let image = loader.image {
                if animated {
                    AnimatedWorkshopImage(image: image)
                } else {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                }
            } else if loader.failed {
                ZStack {
                    Color.white.opacity(0.025)
                    Image(systemName: "photo.badge.exclamationmark")
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(WorkshopVisualStyle.inkQuiet)
                }
            } else {
                ZStack {
                    Color.white.opacity(0.025)
                    ProgressView()
                        .controlSize(.small)
                        .tint(WorkshopVisualStyle.inkQuiet)
                }
            }
        }
        .clipped()
        .task(
            id: LoadID(
                url: url,
                animated: animated,
                maxPixelSize: maxPixelSize
            )
        ) {
            await loader.load(
                url,
                animated: animated,
                maxPixelSize: maxPixelSize,
                delay: loadDelay
            )
        }
    }
}

private struct AnimatedWorkshopImage: NSViewRepresentable {
    let image: NSImage

    func makeNSView(context: Context) -> NSImageView {
        let imageView = WorkshopNSImageView()
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.imageAlignment = .alignCenter
        imageView.animates = true
        imageView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        imageView.setContentHuggingPriority(.defaultLow, for: .vertical)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return imageView
    }

    func updateNSView(_ imageView: NSImageView, context: Context) {
        imageView.image = image
        imageView.animates = true
    }
}

private final class WorkshopNSImageView: NSImageView {
    override var intrinsicContentSize: NSSize {
        NSSize(
            width: NSView.noIntrinsicMetric,
            height: NSView.noIntrinsicMetric
        )
    }
}
