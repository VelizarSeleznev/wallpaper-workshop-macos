import Foundation
import Testing
@testable import WallpaperWorkshopDownloader

struct WorkshopImageRepositoryTests {
    @Test
    func coalescesConcurrentRequestsForTheSameImage() async throws {
        let probe = ImageLoadProbe(delay: .milliseconds(30))
        let repository = WorkshopImageRepository(
            maxConcurrentRequests: 6,
            cacheCostLimit: 4 * 1_024 * 1_024,
            dataLoader: { url in
                try await probe.load(url)
            }
        )
        let url = URL(string: "https://example.com/shared.png")!

        try await withThrowingTaskGroup(of: WorkshopDecodedImage.self) { group in
            for _ in 0 ..< 12 {
                group.addTask {
                    try await repository.image(for: url, maxPixelSize: 320)
                }
            }
            for try await _ in group {}
        }

        #expect(await probe.requestCount == 1)
    }

    @Test
    func boundsConcurrentNetworkAndDecodeWork() async throws {
        let probe = ImageLoadProbe(delay: .milliseconds(25))
        let repository = WorkshopImageRepository(
            maxConcurrentRequests: 3,
            cacheCostLimit: 4 * 1_024 * 1_024,
            dataLoader: { url in
                try await probe.load(url)
            }
        )

        try await withThrowingTaskGroup(of: WorkshopDecodedImage.self) { group in
            for index in 0 ..< 12 {
                let url = URL(string: "https://example.com/\(index).png")!
                group.addTask {
                    try await repository.image(for: url, maxPixelSize: 320)
                }
            }
            for try await _ in group {}
        }

        #expect(await probe.maximumActiveRequests == 3)
    }

    @Test
    func memoryCacheAvoidsASecondNetworkRequest() async throws {
        let probe = ImageLoadProbe(delay: .zero)
        let repository = WorkshopImageRepository(
            maxConcurrentRequests: 2,
            cacheCostLimit: 4 * 1_024 * 1_024,
            dataLoader: { url in
                try await probe.load(url)
            }
        )
        let url = URL(string: "https://example.com/cached.png")!

        _ = try await repository.image(for: url, maxPixelSize: 320)
        _ = try await repository.image(for: url, maxPixelSize: 320)

        #expect(await probe.requestCount == 1)
    }

    @Test
    func cancelsUnderlyingRequestWhenItsOnlyConsumerLeaves() async throws {
        let probe = ImageLoadProbe(delay: .seconds(2))
        let repository = WorkshopImageRepository(
            maxConcurrentRequests: 2,
            cacheCostLimit: 4 * 1_024 * 1_024,
            dataLoader: { url in
                try await probe.load(url)
            }
        )
        let url = URL(string: "https://example.com/cancelled.png")!
        let consumer = Task {
            try await repository.image(for: url, maxPixelSize: 320)
        }

        while await probe.requestCount == 0 {
            await Task.yield()
        }
        consumer.cancel()

        do {
            _ = try await consumer.value
            Issue.record("Cancelled image consumer unexpectedly succeeded")
        } catch is CancellationError {
            // Expected: the detached request has no remaining consumers.
        }

        #expect(await probe.cancelledRequestCount == 1)
    }
}

private actor ImageLoadProbe {
    private let delay: Duration
    private(set) var requestCount = 0
    private(set) var maximumActiveRequests = 0
    private(set) var cancelledRequestCount = 0
    private var activeRequests = 0

    init(delay: Duration) {
        self.delay = delay
    }

    func load(_ url: URL) async throws -> Data {
        _ = url
        requestCount += 1
        activeRequests += 1
        maximumActiveRequests = max(maximumActiveRequests, activeRequests)
        defer { activeRequests -= 1 }
        if delay != .zero {
            do {
                try await Task.sleep(for: delay)
            } catch is CancellationError {
                cancelledRequestCount += 1
                throw CancellationError()
            }
        }
        return Self.pngData
    }

    private static let pngData = Data(
        base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwC"
            + "AAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
    )!
}
