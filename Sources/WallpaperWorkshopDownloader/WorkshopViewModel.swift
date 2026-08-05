import AppKit
import Foundation

enum WorkshopAuthenticationMessages {
    static let qrInstructions = """
    1. Отсканируй свежий QR в Steam Mobile.
    2. На открывшемся экране нажми «Войти / Sign In».
    Одного сканирования недостаточно.
    """

    static let qrStatus = """
    После сканирования обязательно нажми «Войти / Sign In» на телефоне.
    """

    static func failureMessage(
        output: String,
        exitCode: Int32
    ) -> String {
        let lowercased = output.lowercased()
        if lowercased.contains("accessdenied")
            || lowercased.contains("access denied")
            || lowercased.contains("license")
        {
            return "Steam не подтвердил право на Wallpaper Engine. Проверь нужный аккаунт."
        }
        if lowercased.contains("failed to authenticate") {
            if lowercased.contains("expired")
                || lowercased.contains("timed out")
                || lowercased.contains("canceled")
                || lowercased.contains("cancelled")
            {
                return """
                QR истёк или вход не был подтверждён. Запусти ещё раз и после \
                сканирования нажми «Войти / Sign In» на телефоне.
                """
            }
            return """
            Steam не завершил QR-вход. Запусти ещё раз и после сканирования \
            нажми «Войти / Sign In» на телефоне.
            """
        }
        if lowercased.contains("failed") || lowercased.contains("error") {
            return "Steam вернул ошибку загрузки. Код процесса: \(exitCode)."
        }
        return "Загрузка завершилась без файлов. Код процесса: \(exitCode)."
    }
}

@MainActor
final class WorkshopViewModel: ObservableObject {
    enum State: Equatable {
        case idle
        case checkingAuthorization
        case authorizing
        case downloading
        case success
        case failure
    }

    enum ProcessMode {
        case cachedCredentials
        case qrAuthorization
    }

    @Published var input = ""
    @Published private(set) var state: State = .idle
    @Published private(set) var statusMessage = "Вставь ссылку на один элемент Workshop."
    @Published private(set) var progress: Double?
    @Published private(set) var qrImage: NSImage?
    @Published private(set) var logLines: [String] = []

    private let appID = "431960"
    private let loginID = "1461960"
    private let depotDownloaderPath = "/opt/homebrew/bin/DepotDownloader"
    private let fileManager = FileManager.default

    private var currentProcess: Process?
    private var currentPipe: Pipe?
    private var currentMode: ProcessMode?
    private var currentRunID: UUID?
    private var activeItemID: String?
    private var rawOutput = ""
    private var pendingText = ""
    private var steamAccountName: String?

    var itemID: String? {
        WorkshopItemParser.itemID(from: input)
    }

    var currentItemID: String? {
        activeItemID
    }

    var destinationURL: URL? {
        guard let itemID else { return nil }
        return outputRootURL.appendingPathComponent(itemID, isDirectory: true)
    }

    var isBusy: Bool {
        [.checkingAuthorization, .authorizing, .downloading].contains(state)
    }

    var canDownload: Bool {
        itemID != nil && !isBusy
    }

    var actionTitle: String {
        switch state {
        case .checkingAuthorization:
            "Проверяю Steam…"
        case .authorizing:
            "Жду подтверждения"
        case .downloading:
            "Скачиваю файлы…"
        case .success:
            "Скачать заново"
        default:
            "Скачать файлы"
        }
    }

    var outputRootURL: URL {
        fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Wallpaper Engine Workshop", isDirectory: true)
    }

    func inputChanged() {
        guard !isBusy else { return }
        if state != .idle || statusMessage != "Вставь ссылку на один элемент Workshop." {
            state = .idle
            statusMessage = "Вставь ссылку на один элемент Workshop."
            progress = nil
            qrImage = nil
            logLines = []
        }
    }

    func startDownload() {
        guard let itemID, let destinationURL else {
            state = .failure
            statusMessage = "Нужна ссылка Steam Workshop или числовой Item ID."
            return
        }

        guard fileManager.isExecutableFile(atPath: depotDownloaderPath) else {
            state = .failure
            statusMessage = "DepotDownloader не найден. Установи его через Homebrew."
            return
        }

        do {
            try fileManager.createDirectory(
                at: destinationURL,
                withIntermediateDirectories: true
            )
        } catch {
            state = .failure
            statusMessage = "Не удалось создать папку: \(error.localizedDescription)"
            return
        }

        activeItemID = itemID
        steamAccountName = readSteamAccountName()
        progress = nil
        qrImage = nil
        logLines = []

        if let steamAccountName {
            state = .checkingAuthorization
            statusMessage = "Проверяю сохранённый вход Steam…"
            runDownloader(
                mode: .cachedCredentials,
                itemID: itemID,
                destinationURL: destinationURL,
                authenticationArguments: [
                    "-username", steamAccountName,
                    "-remember-password",
                ]
            )
        } else {
            beginQRAuthorization(itemID: itemID, destinationURL: destinationURL)
        }
    }

    func cancel() {
        currentRunID = nil
        currentPipe?.fileHandleForReading.readabilityHandler = nil
        currentProcess?.terminate()
        currentProcess = nil
        currentPipe = nil
        currentMode = nil
        state = .idle
        statusMessage = "Загрузка остановлена."
        progress = nil
        qrImage = nil
        logLines = []
    }

    func revealDestination() {
        guard let destinationURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([destinationURL])
    }

    func openWorkshop() {
        guard let url = URL(string: "https://steamcommunity.com/app/431960/workshop/") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    private func beginQRAuthorization(itemID: String, destinationURL: URL) {
        state = .authorizing
        statusMessage = WorkshopAuthenticationMessages.qrStatus
        progress = nil
        qrImage = nil
        logLines = []

        runDownloader(
            mode: .qrAuthorization,
            itemID: itemID,
            destinationURL: destinationURL,
            authenticationArguments: [
                "-qr",
                "-remember-password",
            ]
        )
    }

    private func runDownloader(
        mode: ProcessMode,
        itemID: String,
        destinationURL: URL,
        authenticationArguments: [String]
    ) {
        currentProcess?.terminate()
        rawOutput = ""
        pendingText = ""
        currentMode = mode
        let runID = UUID()
        currentRunID = runID

        let process = Process()
        let pipe = Pipe()

        process.executableURL = URL(fileURLWithPath: depotDownloaderPath)
        process.arguments = [
            "-app", appID,
            "-pubfile", itemID,
        ] + authenticationArguments + [
            "-loginid", loginID,
            "-dir", destinationURL.path,
        ]
        process.standardOutput = pipe
        process.standardError = pipe
        process.environment = ProcessInfo.processInfo.environment

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else {
                return
            }
            Task { @MainActor [weak self] in
                self?.consumeOutput(chunk)
            }
        }

        process.terminationHandler = { [weak self] terminatedProcess in
            Task { @MainActor [weak self] in
                self?.processFinished(
                    exitCode: terminatedProcess.terminationStatus,
                    mode: mode,
                    runID: runID,
                    itemID: itemID,
                    destinationURL: destinationURL
                )
            }
        }

        do {
            try process.run()
            currentProcess = process
            currentPipe = pipe
        } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            currentProcess = nil
            currentPipe = nil
            currentMode = nil
            currentRunID = nil
            state = .failure
            statusMessage = "Не удалось запустить загрузчик: \(error.localizedDescription)"
        }
    }

    private func consumeOutput(_ chunk: String) {
        let cleanChunk = stripANSI(from: chunk)
        rawOutput += cleanChunk
        pendingText += cleanChunk.replacingOccurrences(of: "\r", with: "\n")

        let fragments = pendingText.components(separatedBy: "\n")
        pendingText = fragments.last ?? ""

        for line in fragments.dropLast() {
            consumeLine(line)
        }

        updateQRImage()
        updateProgress(from: cleanChunk)
    }

    private func consumeLine(_ rawLine: String) {
        let line = redact(rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { return }
        guard !line.contains("█") else { return }
        guard line != "Use the Steam Mobile App to sign in with this QR code:" else {
            return
        }

        if line.localizedCaseInsensitiveContains("downloading")
            || line.localizedCaseInsensitiveContains("processing depot")
        {
            if state == .authorizing || state == .checkingAuthorization {
                state = .downloading
                statusMessage = "Steam подтвердил доступ. Получаю файлы…"
            }
        }

        let hiddenPrefixes = [
            "Connecting to Steam3",
            "Logging '",
            "Got AppInfo",
            "Got depot key",
            "Got manifest request code",
            "Using Steam3",
        ]
        guard !hiddenPrefixes.contains(where: { line.hasPrefix($0) }) else { return }

        logLines.append(line)
        if logLines.count > 8 {
            logLines.removeFirst(logLines.count - 8)
        }
    }

    private func updateQRImage() {
        let marker = "Use the Steam Mobile App to sign in with this QR code:"
        guard let markerRange = rawOutput.range(of: marker, options: .backwards) else {
            return
        }

        let tail = String(rawOutput[markerRange.upperBound...])
        let rows = tail
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
            .filter { $0.contains("█") }

        if let image = QRRenderer.render(asciiRows: rows) {
            qrImage = image
        }
    }

    private func updateProgress(from chunk: String) {
        guard
            let regex = try? NSRegularExpression(
                pattern: #"([0-9]{1,3}(?:\.[0-9]+)?)%"#
            ),
            let match = regex.matches(
                in: chunk,
                range: NSRange(chunk.startIndex..., in: chunk)
            ).last,
            let percentRange = Range(match.range(at: 1), in: chunk),
            let percent = Double(chunk[percentRange])
        else {
            return
        }

        progress = min(max(percent / 100.0, 0), 1)
        if state != .authorizing {
            state = .downloading
            statusMessage = "Скачиваю файлы — \(Int(percent.rounded()))%"
        }
    }

    private func processFinished(
        exitCode: Int32,
        mode: ProcessMode,
        runID: UUID,
        itemID: String,
        destinationURL: URL
    ) {
        guard currentRunID == runID else { return }

        currentPipe?.fileHandleForReading.readabilityHandler = nil
        currentProcess = nil
        currentPipe = nil
        currentMode = nil
        currentRunID = nil

        if exitCode == 0, containsDownloadedFiles(at: destinationURL) {
            state = .success
            progress = 1
            qrImage = nil
            statusMessage = "Файлы \(itemID) готовы."
            return
        }

        if mode == .cachedCredentials {
            beginQRAuthorization(itemID: itemID, destinationURL: destinationURL)
            return
        }

        state = .failure
        progress = nil
        qrImage = nil
        statusMessage = WorkshopAuthenticationMessages.failureMessage(
            output: rawOutput,
            exitCode: exitCode
        )
    }

    private func containsDownloadedFiles(at destinationURL: URL) -> Bool {
        WallpaperProjectResolver.containsDownloadedFiles(in: destinationURL)
    }

    private func readSteamAccountName() -> String? {
        let url = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Steam/config/loginusers.vdf")

        guard
            let contents = try? String(contentsOf: url, encoding: .utf8),
            let regex = try? NSRegularExpression(
                pattern: #""AccountName"\s*"([^"]+)""#
            ),
            let match = regex.firstMatch(
                in: contents,
                range: NSRange(contents.startIndex..., in: contents)
            ),
            let range = Range(match.range(at: 1), in: contents)
        else {
            return nil
        }

        return String(contents[range])
    }

    private func redact(_ value: String) -> String {
        guard let steamAccountName, !steamAccountName.isEmpty else { return value }
        return value.replacingOccurrences(of: steamAccountName, with: "[Steam account]")
    }

    private func stripANSI(from value: String) -> String {
        value.replacingOccurrences(
            of: #"\u{001B}\[[0-9;?]*[ -/]*[@-~]"#,
            with: "",
            options: .regularExpression
        )
    }
}
