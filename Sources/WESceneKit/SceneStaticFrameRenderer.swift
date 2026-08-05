import Compression
import Foundation

public struct SceneStaticFrame: Sendable {
    public let imageData: Data
    public let sourceEntryName: String
    public let filenameExtension: String
    public let report: ScenePackageCapabilityReport
}

public enum SceneStaticFrameResolver {
    public static func resolve(packageURL: URL) throws -> SceneStaticFrame {
        let archive = try ScenePackageArchive(url: packageURL)
        let report = try ScenePackageInspector.inspect(packageURL: packageURL)
        guard let sceneEntry = archive.entry(named: "scene.json") else {
            throw ScenePackageRuntimeError.sceneDescriptionMissing
        }
        let sceneData = try archive.data(for: sceneEntry)
        guard
            let scene = try JSONSerialization.jsonObject(with: sceneData)
                as? [String: Any],
            let objects = scene["objects"] as? [[String: Any]]
        else {
            throw ScenePackageRuntimeError.sceneDescriptionInvalid
        }

        for object in objects where object["visible"] as? Bool != false {
            guard let modelName = object["image"] as? String else { continue }
            guard let textureEntry = try resolveTextureEntry(
                modelName: modelName,
                archive: archive
            ) else {
                continue
            }
            let textureData = try archive.data(for: textureEntry)
            if let imageData = try WETextureParser.encodedImage(from: textureData) {
                return SceneStaticFrame(
                    imageData: imageData,
                    sourceEntryName: textureEntry.name,
                    filenameExtension: WETextureParser.filenameExtension(
                        for: imageData
                    ),
                    report: report
                )
            }
        }

        throw ScenePackageRuntimeError.readFailed(
            "не найден поддерживаемый статический image-layer"
        )
    }

    private static func resolveTextureEntry(
        modelName: String,
        archive: ScenePackageArchive
    ) throws -> ScenePackageEntry? {
        guard let modelEntry = archive.entry(named: modelName) else { return nil }
        let modelData = try archive.data(for: modelEntry)
        guard
            let model = try JSONSerialization.jsonObject(with: modelData)
                as? [String: Any],
            let materialName = model["material"] as? String,
            let materialEntry = archive.entry(named: materialName)
        else {
            return nil
        }

        let materialData = try archive.data(for: materialEntry)
        guard
            let material = try JSONSerialization.jsonObject(with: materialData)
                as? [String: Any],
            let passes = material["passes"] as? [[String: Any]]
        else {
            return nil
        }

        for pass in passes {
            guard let textures = pass["textures"] as? [Any] else { continue }
            for texture in textures {
                let name: String?
                if let string = texture as? String {
                    name = string
                } else if let dictionary = texture as? [String: Any] {
                    name = dictionary["name"] as? String
                } else {
                    name = nil
                }
                guard let name, !name.isEmpty else { continue }
                let entryName = "materials/\(name).tex"
                if let entry = archive.entry(named: entryName) {
                    return entry
                }
            }
        }
        return nil
    }
}

private enum WETextureParser {
    private static let maximumDecodedTextureSize: Int32 = 64 * 1024 * 1024

    private enum ContainerVersion: String {
        case v1 = "TEXB0001"
        case v2 = "TEXB0002"
        case v3 = "TEXB0003"
        case v4 = "TEXB0004"
    }

    static func encodedImage(from data: Data) throws -> Data? {
        var reader = TextureByteReader(data: data)
        guard try reader.readMagic() == "TEXV0005" else { return nil }
        guard try reader.readMagic() == "TEXI0001" else { return nil }

        _ = try reader.readUInt32() // texture format
        _ = try reader.readUInt32() // flags
        _ = try reader.readUInt32() // texture width
        _ = try reader.readUInt32() // texture height
        _ = try reader.readUInt32() // content width
        _ = try reader.readUInt32() // content height
        _ = try reader.readUInt32() // unknown

        guard let container = ContainerVersion(rawValue: try reader.readMagic()) else {
            return nil
        }
        let imageCount = try reader.readUInt32()
        guard imageCount > 0 else { return nil }

        var freeImageFormat: Int32 = -1
        var isVideo = false
        if container == .v4 {
            freeImageFormat = Int32(bitPattern: try reader.readUInt32())
            isVideo = try reader.readUInt32() == 1
        } else if container == .v3 {
            freeImageFormat = Int32(bitPattern: try reader.readUInt32())
        }
        guard !isVideo else { return nil }

        let mipmapCount = try reader.readUInt32()
        guard mipmapCount > 0 else { return nil }

        // Upstream treats non-video TEXB0004 payloads like TEXB0003 after the
        // two TEXB0004 metadata fields have been consumed above.
        let effectiveVersion: ContainerVersion = container == .v4 ? .v3 : container
        _ = try reader.readUInt32() // mipmap width
        _ = try reader.readUInt32() // mipmap height

        var compression: UInt32 = 0
        var uncompressedSize: Int32 = 0
        if effectiveVersion != .v1 {
            compression = try reader.readUInt32()
            uncompressedSize = Int32(bitPattern: try reader.readUInt32())
        }
        let compressedSize = Int32(bitPattern: try reader.readUInt32())
        guard compressedSize >= 0 else {
            throw ScenePackageRuntimeError.readFailed("negative texture payload size")
        }

        let payload: Data
        if compression == 0 {
            payload = try reader.readData(count: Int(compressedSize))
        } else if compression == 1 {
            guard
                uncompressedSize > 0,
                uncompressedSize <= maximumDecodedTextureSize
            else {
                throw ScenePackageRuntimeError.readFailed(
                    "invalid LZ4 texture output size"
                )
            }
            let compressed = try reader.readData(count: Int(compressedSize))
            payload = try decompressLZ4(
                compressed,
                uncompressedSize: Int(uncompressedSize)
            )
        } else {
            return nil
        }

        guard freeImageFormat != -1 else { return nil }
        guard isRecognizedImage(payload) else { return nil }
        return payload
    }

    static func filenameExtension(for data: Data) -> String {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let jpeg = Data([0xFF, 0xD8, 0xFF])
        if data.starts(with: png) { return "png" }
        if data.starts(with: jpeg) { return "jpg" }
        return "gif"
    }

    private static func decompressLZ4(
        _ data: Data,
        uncompressedSize: Int
    ) throws -> Data {
        var output = Data(count: uncompressedSize)
        let decoded = output.withUnsafeMutableBytes { destination in
            data.withUnsafeBytes { source in
                compression_decode_buffer(
                    destination.bindMemory(to: UInt8.self).baseAddress!,
                    destination.count,
                    source.bindMemory(to: UInt8.self).baseAddress!,
                    source.count,
                    nil,
                    COMPRESSION_LZ4_RAW
                )
            }
        }
        guard decoded == uncompressedSize else {
            throw ScenePackageRuntimeError.readFailed(
                "LZ4 texture decompression failed"
            )
        }
        return output
    }

    private static func isRecognizedImage(_ data: Data) -> Bool {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let jpeg = Data([0xFF, 0xD8, 0xFF])
        let gif87 = Data("GIF87a".utf8)
        let gif89 = Data("GIF89a".utf8)
        return data.starts(with: png)
            || data.starts(with: jpeg)
            || data.starts(with: gif87)
            || data.starts(with: gif89)
    }
}

private struct TextureByteReader {
    let data: Data
    var offset = 0

    mutating func readUInt32() throws -> UInt32 {
        let bytes = try readData(count: 4)
        return bytes.enumerated().reduce(UInt32(0)) { result, pair in
            result | UInt32(pair.element) << UInt32(pair.offset * 8)
        }
    }

    mutating func readMagic() throws -> String {
        let bytes = try readData(count: 9)
        guard bytes.last == 0,
              let value = String(data: bytes.dropLast(), encoding: .ascii)
        else {
            throw ScenePackageRuntimeError.readFailed("invalid texture magic")
        }
        return value
    }

    mutating func readData(count: Int) throws -> Data {
        guard count >= 0, offset <= data.count, count <= data.count - offset else {
            throw ScenePackageRuntimeError.readFailed("texture data is truncated")
        }
        defer { offset += count }
        return data.subdata(in: offset ..< offset + count)
    }
}
