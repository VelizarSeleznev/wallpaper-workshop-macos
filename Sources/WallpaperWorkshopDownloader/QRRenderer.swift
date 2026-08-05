import AppKit

enum QRRenderer {
    static func render(asciiRows: [String], scale: Int = 7, quietZone: Int = 4) -> NSImage? {
        let rows = asciiRows.filter { $0.contains("█") }
        guard rows.count >= 21 else { return nil }

        let characters = rows.map(Array.init)
        let blackRanges = characters.compactMap { row -> ClosedRange<Int>? in
            guard
                let first = row.firstIndex(of: "█"),
                let last = row.lastIndex(of: "█")
            else {
                return nil
            }
            return first ... last
        }

        guard
            let left = blackRanges.map(\.lowerBound).min(),
            let right = blackRanges.map(\.upperBound).max()
        else {
            return nil
        }

        let characterWidth = right - left + 1
        let moduleWidth = Int(ceil(Double(characterWidth) / 2.0))
        let moduleHeight = rows.count
        let pixelWidth = (moduleWidth + quietZone * 2) * scale
        let pixelHeight = (moduleHeight + quietZone * 2) * scale

        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelWidth,
            pixelsHigh: pixelHeight,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return nil
        }

        let white = NSColor.white
        let ink = NSColor(calibratedRed: 0.04, green: 0.09, blue: 0.14, alpha: 1)

        for y in 0 ..< pixelHeight {
            for x in 0 ..< pixelWidth {
                bitmap.setColor(white, atX: x, y: y)
            }
        }

        for (rowIndex, row) in characters.enumerated() {
            for moduleIndex in 0 ..< moduleWidth {
                let firstCharacter = left + moduleIndex * 2
                let secondCharacter = firstCharacter + 1
                let isBlack =
                    (firstCharacter < row.count && row[firstCharacter] == "█")
                    || (secondCharacter < row.count && row[secondCharacter] == "█")

                guard isBlack else { continue }

                let startX = (quietZone + moduleIndex) * scale
                let startY = pixelHeight - ((quietZone + rowIndex + 1) * scale)
                for y in startY ..< startY + scale {
                    for x in startX ..< startX + scale {
                        bitmap.setColor(ink, atX: x, y: y)
                    }
                }
            }
        }

        let image = NSImage(size: NSSize(width: pixelWidth, height: pixelHeight))
        image.addRepresentation(bitmap)
        return image
    }
}
