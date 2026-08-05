import CoreGraphics
import Foundation
import ImageIO

final class WorkshopDecodedImage: @unchecked Sendable {
    let cgImage: CGImage
    let pixelSize: CGSize
    let memoryCost: Int

    init(cgImage: CGImage) {
        self.cgImage = cgImage
        pixelSize = CGSize(width: cgImage.width, height: cgImage.height)
        memoryCost = cgImage.bytesPerRow * cgImage.height
    }
}

actor WorkshopImageRepository {
    typealias DataLoader = @Sendable (URL) async throws -> Data

    static let shared = WorkshopImageRepository()

    private struct RequestKey: Hashable, Sendable {
        let url: URL
        let maxPixelSize: Int

        var cacheKey: NSString {
            "\(url.absoluteString)|\(maxPixelSize)" as NSString
        }
    }

    private struct InFlightRequest {
        let id: UUID
        let task: Task<WorkshopDecodedImage, Error>
        var consumerCount: Int
    }

    private let requestGate: WorkshopRequestGate
    private let dataLoader: DataLoader
    private let cache = NSCache<NSString, WorkshopDecodedImage>()
    private var inFlight: [RequestKey: InFlightRequest] = [:]

    init(
        maxConcurrentRequests: Int = 6,
        cacheCostLimit: Int = 96 * 1_024 * 1_024,
        dataLoader: @escaping DataLoader = WorkshopImageNetwork.load
    ) {
        requestGate = WorkshopRequestGate(
            limit: max(1, maxConcurrentRequests)
        )
        self.dataLoader = dataLoader
        cache.totalCostLimit = max(1, cacheCostLimit)
        cache.countLimit = 240
    }

    func image(
        for url: URL,
        maxPixelSize: Int
    ) async throws -> WorkshopDecodedImage {
        let key = RequestKey(
            url: url,
            maxPixelSize: max(32, maxPixelSize)
        )
        if let cached = cache.object(forKey: key.cacheKey) {
            return cached
        }

        let request: InFlightRequest
        if var existing = inFlight[key] {
            existing.consumerCount += 1
            inFlight[key] = existing
            request = existing
        } else {
            let requestID = UUID()
            let gate = requestGate
            let loader = dataLoader
            let requestedURL = key.url
            let requestedPixelSize = key.maxPixelSize
            let task = Task.detached(priority: .userInitiated) {
                try await gate.run {
                    let data = try await loader(requestedURL)
                    try Task.checkCancellation()
                    return try WorkshopImageDecoder.decode(
                        data,
                        maxPixelSize: requestedPixelSize
                    )
                }
            }
            request = InFlightRequest(
                id: requestID,
                task: task,
                consumerCount: 1
            )
            inFlight[key] = request
        }

        return try await withTaskCancellationHandler {
            do {
                let decoded = try await request.task.value
                try Task.checkCancellation()
                cache.setObject(
                    decoded,
                    forKey: key.cacheKey,
                    cost: decoded.memoryCost
                )
                removeRequest(key, id: request.id)
                return decoded
            } catch {
                removeRequest(key, id: request.id)
                throw error
            }
        } onCancel: {
            Task {
                await self.cancelConsumer(key, requestID: request.id)
            }
        }
    }

    func removeAllCachedImages() {
        cache.removeAllObjects()
    }

    private func removeRequest(_ key: RequestKey, id: UUID) {
        guard inFlight[key]?.id == id else { return }
        inFlight[key] = nil
    }

    private func cancelConsumer(_ key: RequestKey, requestID: UUID) {
        guard var request = inFlight[key], request.id == requestID else {
            return
        }
        request.consumerCount -= 1
        if request.consumerCount <= 0 {
            request.task.cancel()
            inFlight[key] = nil
        } else {
            inFlight[key] = request
        }
    }
}

private actor WorkshopRequestGate {
    private let limit: Int
    private var activeCount = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(limit: Int) {
        self.limit = limit
    }

    func run<Value: Sendable>(
        _ operation: @Sendable () async throws -> Value
    ) async throws -> Value {
        await acquire()
        do {
            let value = try await operation()
            release()
            return value
        } catch {
            release()
            throw error
        }
    }

    private func acquire() async {
        if activeCount < limit {
            activeCount += 1
            return
        }

        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    private func release() {
        if waiters.isEmpty {
            activeCount -= 1
        } else {
            waiters.removeFirst().resume()
        }
    }
}

private enum WorkshopImageDecoder {
    static func decode(
        _ data: Data,
        maxPixelSize: Int
    ) throws -> WorkshopDecodedImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw URLError(.cannotDecodeContentData)
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        let cgImage = CGImageSourceCreateThumbnailAtIndex(
            source,
            0,
            options as CFDictionary
        ) ?? CGImageSourceCreateImageAtIndex(source, 0, nil)

        guard let cgImage else {
            throw URLError(.cannotDecodeContentData)
        }
        return WorkshopDecodedImage(cgImage: cgImage)
    }
}

enum WorkshopImageNetwork {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.httpMaximumConnectionsPerHost = 6
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        configuration.urlCache = URLCache(
            memoryCapacity: 64 * 1_024 * 1_024,
            diskCapacity: 256 * 1_024 * 1_024
        )
        return URLSession(configuration: configuration)
    }()

    static func load(_ url: URL) async throws -> Data {
        if url.isFileURL {
            return try Data(contentsOf: url)
        }

        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20
        let (data, response) = try await session.data(for: request)
        guard
            let httpResponse = response as? HTTPURLResponse,
            (200 ..< 300).contains(httpResponse.statusCode)
        else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}
