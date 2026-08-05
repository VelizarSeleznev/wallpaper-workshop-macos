import CoreGraphics
import Testing
@testable import WallpaperWorkshopDownloader

struct WallpaperImageLayoutTests {
    @Test
    func aspectFillCoversDisplayWithoutLetterboxing() {
        let display = CGSize(width: 1_728, height: 1_117)
        let image = CGSize(width: 6_240, height: 3_840)

        let destination = WallpaperImageLayout.aspectFillRect(
            imageSize: image,
            bounds: CGRect(origin: .zero, size: display)
        )

        #expect(destination.minX <= 0)
        #expect(destination.minY <= 0)
        #expect(destination.maxX >= display.width)
        #expect(destination.maxY >= display.height)
        #expect(abs(destination.height - display.height) < 0.001)
        #expect(destination.width > display.width)
    }

    @Test
    func aspectFillCentersCropForTallDisplay() {
        let destination = WallpaperImageLayout.aspectFillRect(
            imageSize: CGSize(width: 4_264, height: 2_400),
            bounds: CGRect(x: 0, y: 0, width: 1_728, height: 1_117)
        )

        #expect(destination.minX < 0)
        #expect(abs(destination.minY) < 0.001)
        #expect(abs(destination.midX - 864) < 0.001)
        #expect(abs(destination.midY - 558.5) < 0.001)
    }
}
