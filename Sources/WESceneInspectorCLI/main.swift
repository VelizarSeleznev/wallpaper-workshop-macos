import Foundation
import WESceneKit

guard CommandLine.arguments.count == 2 || CommandLine.arguments.count == 4 else {
    FileHandle.standardError.write(
        Data(
            "Usage: we-scene-inspect /path/to/scene.pkg\n"
                .appending(
                    "       we-scene-inspect --static-frame /path/to/scene.pkg /path/to/output\n"
                )
                .utf8
        )
    )
    exit(64)
}

do {
    if CommandLine.arguments.count == 4 {
        guard CommandLine.arguments[1] == "--static-frame" else { exit(64) }
        let packageURL = URL(fileURLWithPath: CommandLine.arguments[2])
        let outputURL = URL(fileURLWithPath: CommandLine.arguments[3])
        let frame = try SceneStaticFrameResolver.resolve(packageURL: packageURL)
        try frame.imageData.write(to: outputURL, options: .atomic)
        FileHandle.standardOutput.write(
            Data("Static frame: \(outputURL.path)\n".utf8)
        )
    } else {
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        let report = try ScenePackageInspector.inspect(packageURL: url)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(report)
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data("\n".utf8))
    }
} catch {
    FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
    exit(1)
}
