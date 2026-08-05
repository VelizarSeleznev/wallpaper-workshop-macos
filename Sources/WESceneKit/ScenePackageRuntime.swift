import Foundation
import WESceneRuntime

enum ScenePackageRuntimeError: LocalizedError, Equatable {
    case openFailed(String)
    case invalidEntry(String)
    case entryTooLarge(String, UInt64)
    case readFailed(String)
    case sceneDescriptionMissing
    case sceneDescriptionInvalid

    var errorDescription: String? {
        switch self {
        case let .openFailed(message):
            "Не удалось открыть scene.pkg: \(message)"
        case let .invalidEntry(name):
            "В scene.pkg нет файла \(name)."
        case let .entryTooLarge(name, size):
            "Файл \(name) в scene.pkg слишком большой для безопасного чтения (\(size) байт)."
        case let .readFailed(message):
            "Не удалось прочитать scene.pkg: \(message)"
        case .sceneDescriptionMissing:
            "В scene.pkg не найден scene.json."
        case .sceneDescriptionInvalid:
            "scene.json имеет неподдерживаемую структуру."
        }
    }
}

struct ScenePackageEntry: Equatable, Sendable {
    let index: UInt32
    let name: String
    let size: UInt64
}

final class ScenePackageArchive {
    private static let maximumDataReadSize: UInt64 = 64 * 1024 * 1024

    private var handle: OpaquePointer?

    let version: String
    let entries: [ScenePackageEntry]

    static var upstreamRevision: String {
        String(cString: we_scene_runtime_upstream_revision())
    }

    init(url: URL) throws {
        let opened = url.withUnsafeFileSystemRepresentation { path in
            we_scene_package_open(path)
        }
        guard let opened else {
            throw ScenePackageRuntimeError.openFailed(Self.lastError())
        }
        handle = opened

        guard let versionPointer = we_scene_package_version(opened) else {
            we_scene_package_close(opened)
            handle = nil
            throw ScenePackageRuntimeError.openFailed("package version is missing")
        }
        version = String(cString: versionPointer)

        let count = we_scene_package_entry_count(opened)
        var parsedEntries: [ScenePackageEntry] = []
        parsedEntries.reserveCapacity(Int(count))
        for index in 0 ..< count {
            guard let namePointer = we_scene_package_entry_name(opened, index) else {
                we_scene_package_close(opened)
                handle = nil
                throw ScenePackageRuntimeError.openFailed(Self.lastError())
            }
            parsedEntries.append(
                ScenePackageEntry(
                    index: index,
                    name: String(cString: namePointer),
                    size: we_scene_package_entry_size(opened, index)
                )
            )
        }
        entries = parsedEntries
    }

    deinit {
        if let handle {
            we_scene_package_close(handle)
        }
    }

    func entry(named name: String) -> ScenePackageEntry? {
        entries.first { $0.name == name }
    }

    func prefix(
        of entry: ScenePackageEntry,
        maximumLength: Int
    ) throws -> Data {
        let length = min(entry.size, UInt64(max(0, maximumLength)))
        return try data(from: entry, offset: 0, length: length)
    }

    func data(for entry: ScenePackageEntry) throws -> Data {
        guard entry.size <= Self.maximumDataReadSize else {
            throw ScenePackageRuntimeError.entryTooLarge(entry.name, entry.size)
        }
        return try data(from: entry, offset: 0, length: entry.size)
    }

    private func data(
        from entry: ScenePackageEntry,
        offset: UInt64,
        length: UInt64
    ) throws -> Data {
        guard let handle else {
            throw ScenePackageRuntimeError.readFailed("archive is closed")
        }
        guard length <= UInt64(Int.max) else {
            throw ScenePackageRuntimeError.entryTooLarge(entry.name, length)
        }
        var result = Data(count: Int(length))
        let copied = result.withUnsafeMutableBytes { bytes in
            we_scene_package_copy_entry(
                handle,
                entry.index,
                offset,
                bytes.baseAddress,
                bytes.count
            )
        }
        guard copied == 1 else {
            throw ScenePackageRuntimeError.readFailed(Self.lastError())
        }
        return result
    }

    private static func lastError() -> String {
        guard let pointer = we_scene_runtime_last_error() else {
            return "unknown runtime error"
        }
        let message = String(cString: pointer)
        return message.isEmpty ? "unknown runtime error" : message
    }
}

public struct ScenePackageCapabilityReport: Codable, Equatable, Sendable {
    public let packageVersion: String
    public let upstreamRevision: String
    public let entryCount: Int
    public let jsonEntryCount: Int
    public let textureEntryCount: Int
    public let texb0004Count: Int
    public let objectCount: Int
    public let imageObjectCount: Int
    public let particleObjectCount: Int
    public let textObjectCount: Int
    public let effectCount: Int
    public let scriptCount: Int
    public let referencedAssetCount: Int
    public let warnings: [String]

    public var statusDescription: String {
        let features = [
            "\(objectCount) объектов",
            "\(effectCount) эффектов",
            "\(particleObjectCount) particle-систем",
            "\(scriptCount) скриптов",
            "\(textureEntryCount) текстур",
        ].joined(separator: ", ")
        return "scene.pkg распознан: \(features)."
    }
}

public enum ScenePackageInspector {
    private static let assetKeys: Set<String> = [
        "file", "font", "image", "material", "model", "particle", "texture",
    ]

    public static func inspect(packageURL: URL) throws -> ScenePackageCapabilityReport {
        let archive = try ScenePackageArchive(url: packageURL)
        let jsonEntries = archive.entries.filter {
            $0.name.lowercased().hasSuffix(".json")
                || $0.name.lowercased().hasSuffix(".jsonp")
        }
        let textureEntries = archive.entries.filter {
            $0.name.lowercased().hasSuffix(".tex")
        }
        var texb0004Count = 0
        for entry in textureEntries {
            let prefix = try archive.prefix(of: entry, maximumLength: 96)
            if prefix.range(of: Data("TEXB0004".utf8)) != nil {
                texb0004Count += 1
            }
        }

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

        let imageObjectCount = objects.count { $0["image"] != nil }
        let particleObjectCount = objects.count { $0["particle"] != nil }
        let textObjectCount = objects.count { $0["text"] != nil }
        let effectCount = objects.reduce(0) { count, object in
            count + ((object["effects"] as? [Any])?.count ?? 0)
        }
        let scriptCount = countScripts(in: scene)
        var assetReferences = Set<String>()
        collectAssetReferences(in: scene, key: nil, into: &assetReferences)

        var warnings: [String] = []
        if archive.version != "PKGV0024" {
            warnings.append("Версия \(archive.version) ещё не проверена на macOS.")
        }
        if particleObjectCount > 0 {
            warnings.append("Particle renderer пока не подключён.")
        }
        if scriptCount > 0 {
            warnings.append("SceneScript sandbox пока не подключён.")
        }
        if effectCount > 0 {
            warnings.append("Эффекты требуют совместимого shader runtime.")
        }

        return ScenePackageCapabilityReport(
            packageVersion: archive.version,
            upstreamRevision: ScenePackageArchive.upstreamRevision,
            entryCount: archive.entries.count,
            jsonEntryCount: jsonEntries.count,
            textureEntryCount: textureEntries.count,
            texb0004Count: texb0004Count,
            objectCount: objects.count,
            imageObjectCount: imageObjectCount,
            particleObjectCount: particleObjectCount,
            textObjectCount: textObjectCount,
            effectCount: effectCount,
            scriptCount: scriptCount,
            referencedAssetCount: assetReferences.count,
            warnings: warnings
        )
    }

    private static func countScripts(in value: Any) -> Int {
        if let dictionary = value as? [String: Any] {
            return dictionary.reduce(0) { result, pair in
                let direct = pair.key.lowercased() == "script"
                    && pair.value is String ? 1 : 0
                return result + direct + countScripts(in: pair.value)
            }
        }
        if let array = value as? [Any] {
            return array.reduce(0) { $0 + countScripts(in: $1) }
        }
        return 0
    }

    private static func collectAssetReferences(
        in value: Any,
        key: String?,
        into result: inout Set<String>
    ) {
        if let string = value as? String,
           let key,
           assetKeys.contains(key.lowercased()),
           !string.isEmpty
        {
            result.insert(string)
            return
        }
        if let dictionary = value as? [String: Any] {
            for (childKey, childValue) in dictionary {
                collectAssetReferences(
                    in: childValue,
                    key: childKey,
                    into: &result
                )
            }
        } else if let array = value as? [Any] {
            for child in array {
                collectAssetReferences(in: child, key: key, into: &result)
            }
        }
    }
}
