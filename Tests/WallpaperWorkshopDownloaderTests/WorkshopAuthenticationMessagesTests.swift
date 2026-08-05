import Testing
@testable import WallpaperWorkshopDownloader

struct WorkshopAuthenticationMessagesTests {
    @Test
    func qrInstructionsRequirePhoneConfirmation() {
        #expect(
            WorkshopAuthenticationMessages.qrInstructions
                .contains("Sign In")
        )
        #expect(
            WorkshopAuthenticationMessages.qrInstructions
                .contains("сканирования недостаточно")
        )
    }

    @Test
    func explainsExpiredAuthenticationSession() {
        let message = WorkshopAuthenticationMessages.failureMessage(
            output: "Failed to authenticate with Steam: Authentication session has expired",
            exitCode: 1
        )

        #expect(message.contains("QR истёк"))
        #expect(message.contains("Sign In"))
    }
}
