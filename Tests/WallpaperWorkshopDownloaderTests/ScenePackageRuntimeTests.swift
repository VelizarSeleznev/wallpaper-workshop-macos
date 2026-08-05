import Foundation
import Testing
@testable import WallpaperWorkshopDownloader
@testable import WESceneKit

struct ScenePackageRuntimeTests {
    @Test
    func inspectsSyntheticScenePackage() throws {
        let scene = """
        {
          "objects": [
            {
              "image": "models/image.json",
              "effects": [{"file":"effects/shake/effect.json"}]
            },
            {
              "particle": "particles/rain.json"
            },
            {
              "text": {"value":"Clock","script":"export function update(){}"}
            }
          ]
        }
        """
        let texture = Data(
            ("TEXV0005\0TEXI0001\0" + String(repeating: "x", count: 24)
                + "TEXB0004\0").utf8
        )
        let packageURL = try writePackage(
            entries: [
                ("scene.json", Data(scene.utf8)),
                ("materials/test.tex", texture),
            ]
        )

        let report = try ScenePackageInspector.inspect(packageURL: packageURL)

        #expect(report.packageVersion == "PKGV0024")
        #expect(report.entryCount == 2)
        #expect(report.jsonEntryCount == 1)
        #expect(report.objectCount == 3)
        #expect(report.imageObjectCount == 1)
        #expect(report.particleObjectCount == 1)
        #expect(report.textObjectCount == 1)
        #expect(report.effectCount == 1)
        #expect(report.scriptCount == 1)
        #expect(report.textureEntryCount == 1)
        #expect(report.texb0004Count == 1)
    }

    @Test
    func rejectsUnsafeVirtualPaths() throws {
        let packageURL = try writePackage(
            entries: [("../scene.json", Data("{}".utf8))]
        )

        #expect(throws: ScenePackageRuntimeError.self) {
            try ScenePackageArchive(url: packageURL)
        }
    }

    @Test
    func readsEntryWithoutExtractingIt() throws {
        let expected = Data("read-only payload".utf8)
        let packageURL = try writePackage(
            entries: [("scene.json", expected)]
        )
        let archive = try ScenePackageArchive(url: packageURL)
        let entry = try #require(archive.entry(named: "scene.json"))

        #expect(try archive.data(for: entry) == expected)
        #expect(try archive.prefix(of: entry, maximumLength: 4) == expected.prefix(4))
    }

    @Test
    func readsLargeTextureWithinRuntimeSafetyLimit() throws {
        let expected = Data(count: 16 * 1024 * 1024 + 1)
        let packageURL = try writePackage(
            entries: [("materials/large.tex", expected)]
        )
        let archive = try ScenePackageArchive(url: packageURL)
        let entry = try #require(archive.entry(named: "materials/large.tex"))

        #expect(try archive.data(for: entry).count == expected.count)
    }

    @Test
    func resolvesStaticImageLayerFromSceneGraph() throws {
        let scene = Data(
            #"{"objects":[{"image":"models/image.json"}]}"#.utf8
        )
        let model = Data(
            #"{"material":"materials/image.json"}"#.utf8
        )
        let material = Data(
            #"{"passes":[{"textures":["image"]}]}"#.utf8
        )
        let encodedImage = Data([
            0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x01, 0x02,
        ])
        let texture = makeEncodedTexture(payload: encodedImage)
        let packageURL = try writePackage(
            entries: [
                ("scene.json", scene),
                ("models/image.json", model),
                ("materials/image.json", material),
                ("materials/image.tex", texture),
            ]
        )

        let frame = try SceneStaticFrameResolver.resolve(packageURL: packageURL)

        #expect(frame.imageData == encodedImage)
        #expect(frame.sourceEntryName == "materials/image.tex")
        #expect(frame.filenameExtension == "png")
    }

    private func writePackage(
        entries: [(name: String, data: Data)]
    ) throws -> URL {
        var package = Data()
        appendSizedString("PKGV0024", to: &package)
        appendUInt32(UInt32(entries.count), to: &package)

        var payloadOffset: UInt32 = 0
        for entry in entries {
            appendSizedString(entry.name, to: &package)
            appendUInt32(payloadOffset, to: &package)
            appendUInt32(UInt32(entry.data.count), to: &package)
            payloadOffset += UInt32(entry.data.count)
        }
        for entry in entries {
            package.append(entry.data)
        }

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let url = directory.appendingPathComponent("scene.pkg")
        try package.write(to: url, options: .atomic)
        return url
    }

    private func appendSizedString(_ value: String, to data: inout Data) {
        let bytes = Data(value.utf8)
        appendUInt32(UInt32(bytes.count), to: &data)
        data.append(bytes)
    }

    private func appendUInt32(_ value: UInt32, to data: inout Data) {
        var littleEndian = value.littleEndian
        withUnsafeBytes(of: &littleEndian) { data.append(contentsOf: $0) }
    }

    private func makeEncodedTexture(payload: Data) -> Data {
        var result = Data()
        result.append(Data("TEXV0005\0".utf8))
        result.append(Data("TEXI0001\0".utf8))
        appendUInt32(0, to: &result)
        appendUInt32(0, to: &result)
        appendUInt32(1, to: &result)
        appendUInt32(1, to: &result)
        appendUInt32(1, to: &result)
        appendUInt32(1, to: &result)
        appendUInt32(0, to: &result)
        result.append(Data("TEXB0004\0".utf8))
        appendUInt32(1, to: &result)
        appendUInt32(13, to: &result)
        appendUInt32(0, to: &result)
        appendUInt32(1, to: &result)
        appendUInt32(1, to: &result)
        appendUInt32(1, to: &result)
        appendUInt32(0, to: &result)
        appendUInt32(0, to: &result)
        appendUInt32(UInt32(payload.count), to: &result)
        result.append(payload)
        return result
    }
}
