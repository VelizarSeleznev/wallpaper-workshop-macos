import AppKit
import SwiftUI

struct WorkshopAutoApplyIntent: Equatable {
    struct Request: Equatable {
        let itemID: String
        let title: String
    }

    private var request: Request?

    mutating func arm(
        itemID: String,
        title: String,
        autoApply: Bool
    ) {
        request = autoApply ? Request(itemID: itemID, title: title) : nil
    }

    func matches(itemID: String) -> Bool {
        request?.itemID == itemID
    }

    mutating func consume(completedItemID: String?) -> Request? {
        guard request?.itemID == completedItemID else { return nil }
        defer { request = nil }
        return request
    }

    mutating func clear() {
        request = nil
    }
}

struct ContentView: View {
    private enum CollectionMode {
        case storefront
        case downloads
    }

    @EnvironmentObject private var download: WorkshopViewModel
    @EnvironmentObject private var player: WallpaperPlayerController
    @StateObject private var catalog = WorkshopCatalogViewModel()
    @StateObject private var library = WorkshopLibraryViewModel()
    @State private var hoveredItemID: String?
    @State private var autoApplyIntent = WorkshopAutoApplyIntent()
    @State private var collectionMode = CollectionMode.storefront
    @State private var pendingTrashItem: WorkshopLibraryItem?
    @State private var filterDraft = WorkshopCatalogFilters()
    @State private var showingFilters = false
    @State private var showingQuickLook = false
    @FocusState private var commandFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            catalogBackground

            VStack(spacing: 0) {
                topBar
                mainContent
            }

            if showingQuickLook {
                quickLookOverlay
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .scale(scale: 0.985).combined(with: .opacity)
                    )
                    .zIndex(20)
            }
        }
        .background(WallpaperTerminalWindowConfigurator())
        .background(
            WallpaperTerminalKeyHandler(
                onSpace: {
                    guard hasQuickLookItem else { return false }
                    showingQuickLook.toggle()
                    return true
                },
                onEscape: {
                    if showingQuickLook {
                        showingQuickLook = false
                        return true
                    }
                    return false
                },
                onFocusSearch: {
                    commandFocused = true
                }
            )
        )
        .preferredColorScheme(.dark)
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.14),
            value: showingQuickLook
        )
        .onAppear {
            if catalog.items.isEmpty {
                catalog.load()
            }
        }
        .onChange(of: download.state) { _, newState in
            handleDownloadState(newState)
        }
        .confirmationDialog(
            "Переместить загрузку в Корзину?",
            isPresented: Binding(
                get: { pendingTrashItem != nil },
                set: { if !$0 { pendingTrashItem = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingTrashItem
        ) { item in
            Button("В Корзину", role: .destructive) {
                if player.activeItemID == item.id {
                    player.stop()
                }
                Task {
                    await library.moveToTrash(item)
                }
                pendingTrashItem = nil
            }
            Button("Отмена", role: .cancel) {
                pendingTrashItem = nil
            }
        } message: { item in
            Text("\(item.title)\nФайлы можно будет восстановить из Корзины.")
        }
    }

    private var catalogBackground: some View {
        ZStack {
            WallpaperTerminalBackdrop()
            WorkshopVisualStyle.canvas.opacity(0.72)
        }
        .ignoresSafeArea()
    }

    private var topBar: some View {
        HStack(spacing: 9) {
            searchField

            if collectionMode == .storefront {
                Menu {
                    ForEach(WorkshopCatalogSort.allCases) { sort in
                        Button {
                            catalog.changeSort(to: sort)
                        } label: {
                            if catalog.selectedSort == sort {
                                Label(sort.title, systemImage: "checkmark")
                            } else {
                                Text(sort.title)
                            }
                        }
                    }
                } label: {
                    Label(catalog.selectedSort.title, systemImage: "arrow.up.arrow.down")
                        .lineLimit(1)
                        .padding(.horizontal, 9)
                        .frame(height: 32)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Button {
                    filterDraft = catalog.filters
                    showingFilters = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "line.3.horizontal.decrease")
                        if catalog.filters.activeCount > 0 {
                            Text("\(catalog.filters.activeCount)")
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        }
                    }
                    .frame(minWidth: 34, minHeight: 32)
                }
                .buttonStyle(GlassIconButtonStyle())
                .popover(isPresented: $showingFilters, arrowEdge: .bottom) {
                    WorkshopFilterPopover(filters: $filterDraft) {
                        catalog.applyFilters(filterDraft)
                    }
                }
                .help("Фильтры Workshop")
            }

            Button {
                if collectionMode == .storefront {
                    catalog.load()
                } else {
                    library.load()
                }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 34, height: 32)
            }
            .buttonStyle(GlassIconButtonStyle())
            .help("Обновить каталог")

            if player.activeItemID != nil {
                Button {
                    if player.state == .paused {
                        player.resume()
                    } else {
                        player.pause()
                    }
                } label: {
                    Image(
                        systemName: player.state == .paused
                            ? "play.fill"
                            : "pause.fill"
                    )
                    .frame(width: 34, height: 32)
                }
                .buttonStyle(GlassIconButtonStyle())
                .help(player.activeTitle ?? "Текущие живые обои")
            }

            Button {
                if collectionMode == .storefront {
                    collectionMode = .downloads
                    library.load()
                } else {
                    collectionMode = .storefront
                }
            } label: {
                ViewThatFits(in: .horizontal) {
                    Label(
                        collectionMode == .storefront ? "Загрузки" : "Витрина",
                        systemImage: collectionMode == .storefront
                            ? "square.stack.3d.up"
                            : "square.grid.2x2"
                    )
                    .padding(.horizontal, 9)

                    Image(
                        systemName: collectionMode == .storefront
                            ? "square.stack.3d.up"
                            : "square.grid.2x2"
                    )
                    .frame(width: 34)
                }
                .frame(height: 32)
            }
            .buttonStyle(GlassButtonStyle())
        }
        .padding(.horizontal, 14)
        .frame(height: 54)
        .background(Color.black.opacity(0.08))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(WorkshopVisualStyle.hairline)
                .frame(height: 0.5)
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Text(collectionMode == .storefront ? "workshop ›" : "downloads ›")
                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(WorkshopVisualStyle.accent)

            TextField(
                collectionMode == .storefront
                    ? "search wallpapers"
                    : "search local files",
                text: searchTextBinding
            )
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(WorkshopVisualStyle.ink)
                .focused($commandFocused)
                .onSubmit {
                    if collectionMode == .storefront {
                        catalog.submitSearch()
                    }
                }

            if !searchTextBinding.wrappedValue.isEmpty {
                Button {
                    if collectionMode == .storefront {
                        catalog.clearSearch()
                    } else {
                        library.searchText = ""
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(WorkshopVisualStyle.inkQuiet)
                }
                .buttonStyle(.plain)
            }

            if collectionMode == .storefront {
                Text("⌘K")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(WorkshopVisualStyle.inkQuiet)
            }
        }
        .padding(.horizontal, 11)
        .frame(minWidth: 260, maxWidth: .infinity, minHeight: 34)
        .background(Color.black.opacity(0.13))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(
                    commandFocused
                        ? WorkshopVisualStyle.accent.opacity(0.65)
                        : WorkshopVisualStyle.hairline,
                    lineWidth: 0.75
                )
        }
    }

    private var searchTextBinding: Binding<String> {
        Binding(
            get: {
                collectionMode == .storefront
                    ? catalog.searchText
                    : library.searchText
            },
            set: { value in
                if collectionMode == .storefront {
                    catalog.searchText = value
                } else {
                    library.searchText = value
                }
            }
        )
    }

    private var mainContent: some View {
        HStack(spacing: 0) {
            if collectionMode == .storefront {
                catalogColumn
            } else {
                libraryColumn
            }

            if hasQuickLookItem {
                Divider()
                    .overlay(WorkshopVisualStyle.hairline)

                selectionSidebar
                    .frame(width: 388)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.18),
            value: hasQuickLookItem
        )
    }

    private var hasQuickLookItem: Bool {
        if collectionMode == .storefront {
            return catalog.selectedItem != nil
        }
        return library.selectedItem != nil
    }

    @ViewBuilder
    private var quickLookOverlay: some View {
        if collectionMode == .storefront, let item = catalog.selectedItem {
            catalogQuickLook(item)
        } else if collectionMode == .downloads, let item = library.selectedItem {
            libraryQuickLook(item)
        }
    }

    @ViewBuilder
    private var selectionSidebar: some View {
        if collectionMode == .storefront, let item = catalog.selectedItem {
            catalogSidebar(item)
        } else if collectionMode == .downloads,
                  let item = library.selectedItem
        {
            librarySidebar(item)
        }
    }

    private func catalogSidebar(_ item: WorkshopCatalogItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                sidebarHeader(label: "selection")

                Button {
                    showingQuickLook = true
                } label: {
                    Group {
                        if player.hasDownloadedItem(item.id) {
                            WorkshopLocalProjectPreview(
                                itemID: item.id,
                                title: item.title,
                                fallbackURL: item.fullPreviewURL
                            )
                        } else {
                            WorkshopPreviewImage(
                                url: item.fullPreviewURL,
                                animated: false,
                                maxPixelSize: 900,
                                loadDelay: .milliseconds(90)
                            )
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .aspectRatio(16 / 10, contentMode: .fit)
                    .background(Color.black.opacity(0.38))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(alignment: .bottomTrailing) {
                        Label("Space", systemImage: "eye")
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .padding(.horizontal, 8)
                            .frame(height: 24)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(9)
                    }
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 6) {
                    Text(item.title)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(WorkshopVisualStyle.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(item.author) · #\(item.id)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(WorkshopVisualStyle.secondaryText)
                    if !item.tags.isEmpty {
                        Text(item.tags.joined(separator: " · "))
                            .font(.system(size: 9.5, design: .monospaced))
                            .foregroundStyle(WorkshopVisualStyle.inkQuiet)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if download.currentItemID == item.id, download.state != .idle {
                    downloadActivity(item)
                } else {
                    Button {
                        installOrDownload(item)
                    } label: {
                        Label(
                            player.hasDownloadedItem(item.id)
                                ? "Поставить как обои"
                                : "Скачать и поставить",
                            systemImage: "play.display"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(TerminalPrimaryButtonStyle())
                    .disabled(download.isBusy)

                    HStack(spacing: 8) {
                        Button {
                            startDownload(item, autoApply: false)
                        } label: {
                            Label("Скачать", systemImage: "arrow.down")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GlassButtonStyle())
                        .disabled(download.isBusy)

                        Button {
                            NSWorkspace.shared.open(item.workshopURL)
                        } label: {
                            Image(systemName: "arrow.up.right.square")
                                .frame(width: 22)
                        }
                        .buttonStyle(GlassButtonStyle())
                        .help("Открыть в Steam")
                    }
                }

                if player.displayedItemID == item.id {
                    playerActivity
                }
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .background(.ultraThinMaterial.opacity(0.5))
        .background(WorkshopVisualStyle.canvas.opacity(0.58))
    }

    private func librarySidebar(_ item: WorkshopLibraryItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                sidebarHeader(label: "downloaded")

                Button {
                    showingQuickLook = true
                } label: {
                    WorkshopLocalProjectPreview(
                        itemID: item.id,
                        title: item.title,
                        fallbackURL: item.previewURL
                    )
                    .frame(maxWidth: .infinity)
                    .aspectRatio(16 / 10, contentMode: .fit)
                    .background(Color.black.opacity(0.38))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(alignment: .bottomTrailing) {
                        Label("Space", systemImage: "eye")
                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                            .padding(.horizontal, 8)
                            .frame(height: 24)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(9)
                    }
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 6) {
                    Text(item.title)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(WorkshopVisualStyle.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(item.kind.lowercased()) · \(formattedSize(item.sizeBytes)) · #\(item.id)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(WorkshopVisualStyle.secondaryText)
                }

                Button {
                    Task {
                        await player.install(itemID: item.id, title: item.title)
                    }
                } label: {
                    Label("Поставить как обои", systemImage: "play.display")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(TerminalPrimaryButtonStyle())

                HStack(spacing: 8) {
                    Button {
                        library.reveal(item)
                    } label: {
                        Label("Показать файлы", systemImage: "folder")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GlassButtonStyle())

                    Button {
                        pendingTrashItem = item
                    } label: {
                        Image(systemName: "trash")
                            .frame(width: 22)
                    }
                    .buttonStyle(GlassButtonStyle())
                    .help("Переместить в Корзину")
                }

                if player.displayedItemID == item.id {
                    playerActivity
                }
            }
            .padding(16)
        }
        .scrollIndicators(.hidden)
        .background(.ultraThinMaterial.opacity(0.5))
        .background(WorkshopVisualStyle.canvas.opacity(0.58))
    }

    private func sidebarHeader(label: String) -> some View {
        HStack {
            HStack(spacing: 7) {
                Rectangle()
                    .fill(WorkshopVisualStyle.accent)
                    .frame(width: 5, height: 13)
                Text(label)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(WorkshopVisualStyle.secondaryText)
            }
            Spacer()
            Button {
                if collectionMode == .storefront {
                    catalog.selectedItem = nil
                } else {
                    library.selectedItem = nil
                }
            } label: {
                Image(systemName: "sidebar.trailing")
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(GlassIconButtonStyle())
            .help("Закрыть панель")
        }
    }

    private func downloadActivity(_ item: WorkshopCatalogItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                Image(systemName: downloadStateIcon)
                    .foregroundStyle(
                        download.state == .failure
                            ? WorkshopVisualStyle.mature
                            : WorkshopVisualStyle.accent
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(downloadStateTitle)
                        .font(.system(size: 12.5, weight: .semibold))
                    Text(download.statusMessage)
                        .font(.system(size: 10.5))
                        .foregroundStyle(WorkshopVisualStyle.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if download.state == .authorizing {
                VStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(.white)
                        if let qrImage = download.qrImage {
                            Image(nsImage: qrImage)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .padding(10)
                        } else {
                            ProgressView()
                        }
                    }
                    .frame(width: 188, height: 188)

                    Text(WorkshopAuthenticationMessages.qrInstructions)
                        .font(.system(size: 10.5))
                        .foregroundStyle(WorkshopVisualStyle.secondaryText)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }

            if download.state == .checkingAuthorization || download.state == .downloading {
                if let progress = download.progress {
                    ProgressView(value: progress)
                        .tint(WorkshopVisualStyle.accent)
                } else {
                    ProgressView()
                        .controlSize(.small)
                        .tint(WorkshopVisualStyle.accent)
                }
            }

            if download.isBusy {
                Button("Остановить") {
                    autoApplyIntent.clear()
                    download.cancel()
                }
                .buttonStyle(GlassButtonStyle())
            } else if download.state == .success {
                HStack(spacing: 8) {
                    Button {
                        download.revealDestination()
                    } label: {
                        Label("Показать файлы", systemImage: "folder")
                    }
                    .buttonStyle(GlassButtonStyle())

                    Button {
                        Task {
                            await player.install(itemID: item.id, title: item.title)
                        }
                    } label: {
                        Label("Поставить", systemImage: "play.display")
                    }
                    .buttonStyle(TerminalPrimaryButtonStyle())
                }
            } else {
                Button("Повторить") {
                    startDownload(
                        item,
                        autoApply: autoApplyIntent.matches(itemID: item.id)
                    )
                }
                .buttonStyle(TerminalPrimaryButtonStyle())
            }
        }
        .padding(12)
        .background(WorkshopVisualStyle.raised.opacity(0.74))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(WorkshopVisualStyle.hairline, lineWidth: 0.75)
        }
    }

    private var playerActivity: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(
                    systemName: player.state == .failure
                        ? "exclamationmark.triangle"
                        : "play.display"
                )
                .foregroundStyle(
                    player.state == .failure
                        ? WorkshopVisualStyle.mature
                        : WorkshopVisualStyle.success
                )
                Text(player.statusMessage)
                    .font(.system(size: 10.5))
                    .foregroundStyle(WorkshopVisualStyle.secondaryText)
            }

            if player.activeItemID != nil {
                HStack(spacing: 8) {
                    Button {
                        player.state == .paused ? player.resume() : player.pause()
                    } label: {
                        Label(
                            player.state == .paused ? "Продолжить" : "Пауза",
                            systemImage: player.state == .paused ? "play" : "pause"
                        )
                    }
                    .buttonStyle(GlassButtonStyle())

                    Button("Выключить") {
                        player.stop()
                    }
                    .buttonStyle(GlassButtonStyle())
                }
            }
        }
        .padding(12)
        .background(WorkshopVisualStyle.success.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var downloadStateTitle: String {
        switch download.state {
        case .checkingAuthorization: "Проверяю Steam"
        case .authorizing: "Нужно подтвердить вход"
        case .downloading: "Загружаю файлы"
        case .success: "Файлы готовы"
        case .failure: "Загрузка не удалась"
        case .idle: "Готово"
        }
    }

    private var downloadStateIcon: String {
        switch download.state {
        case .checkingAuthorization, .downloading: "arrow.down.circle"
        case .authorizing: "qrcode"
        case .success: "checkmark.circle"
        case .failure: "exclamationmark.triangle"
        case .idle: "circle"
        }
    }

    private func catalogQuickLook(_ item: WorkshopCatalogItem) -> some View {
        ZStack {
            Color.black.opacity(0.54)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    showingQuickLook = false
                }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    HStack(spacing: 7) {
                        Rectangle()
                            .fill(WorkshopVisualStyle.accent)
                            .frame(width: 5, height: 13)
                        Text(
                            player.hasDownloadedItem(item.id)
                                ? "local preview"
                                : "Steam preview"
                        )
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(WorkshopVisualStyle.secondaryText)
                    }

                    Spacer()

                    Text("space")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(WorkshopVisualStyle.inkQuiet)

                    Button {
                        showingQuickLook = false
                    } label: {
                        Image(systemName: "xmark")
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(GlassIconButtonStyle())
                }
                .padding(.horizontal, 14)
                .frame(height: 44)

                Divider().opacity(0.38)

                localOrRemotePreview(for: item)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.38))

                Divider().opacity(0.38)

                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(WorkshopVisualStyle.ink)
                            .lineLimit(2)

                        HStack(spacing: 8) {
                            Text(item.author)
                            Text("#\(item.id)")
                                .fontDesign(.monospaced)
                        }
                        .font(.system(size: 11.5))
                        .foregroundStyle(WorkshopVisualStyle.secondaryText)

                        if !item.tags.isEmpty {
                            Text(item.tags.prefix(5).joined(separator: " · "))
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(WorkshopVisualStyle.inkQuiet)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 14)

                    Button {
                        startDownload(item, autoApply: false)
                    } label: {
                        Label("Скачать", systemImage: "arrow.down")
                    }
                    .buttonStyle(GlassButtonStyle())
                    .disabled(download.isBusy)

                    Button {
                        installOrDownload(item)
                    } label: {
                        Label(
                            player.hasDownloadedItem(item.id)
                                ? "Поставить"
                                : "Скачать и поставить",
                            systemImage: "play.display"
                        )
                    }
                    .buttonStyle(TerminalPrimaryButtonStyle())
                    .disabled(download.isBusy)
                }
                .padding(16)
                .frame(minHeight: 88)
            }
            .frame(maxWidth: 920, maxHeight: 680)
            .background(.ultraThinMaterial)
            .background(WorkshopVisualStyle.raised.opacity(0.9))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(0.13), lineWidth: 0.75)
            }
            .shadow(color: .black.opacity(0.52), radius: 42, y: 18)
            .padding(32)
        }
    }

    private func libraryQuickLook(_ item: WorkshopLibraryItem) -> some View {
        ZStack {
            Color.black.opacity(0.54)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { showingQuickLook = false }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Rectangle()
                        .fill(WorkshopVisualStyle.accent)
                        .frame(width: 5, height: 13)
                    Text("local preview")
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(WorkshopVisualStyle.secondaryText)
                    Spacer()
                    Text("space")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(WorkshopVisualStyle.inkQuiet)
                    Button {
                        showingQuickLook = false
                    } label: {
                        Image(systemName: "xmark")
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(GlassIconButtonStyle())
                }
                .padding(.horizontal, 14)
                .frame(height: 44)

                Divider().opacity(0.38)

                WorkshopLocalProjectPreview(
                    itemID: item.id,
                    title: item.title,
                    fallbackURL: item.previewURL
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.opacity(0.38))

                Divider().opacity(0.38)

                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(WorkshopVisualStyle.ink)
                            .lineLimit(2)
                        Text("\(item.kind.lowercased()) · \(formattedSize(item.sizeBytes)) · #\(item.id)")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(WorkshopVisualStyle.secondaryText)
                    }

                    Spacer(minLength: 14)

                    Button {
                        library.reveal(item)
                    } label: {
                        Label("Файлы", systemImage: "folder")
                    }
                    .buttonStyle(GlassButtonStyle())

                    Button {
                        Task {
                            await player.install(itemID: item.id, title: item.title)
                        }
                    } label: {
                        Label("Поставить", systemImage: "play.display")
                    }
                    .buttonStyle(TerminalPrimaryButtonStyle())
                }
                .padding(16)
                .frame(minHeight: 88)
            }
            .frame(maxWidth: 920, maxHeight: 680)
            .background(.ultraThinMaterial)
            .background(WorkshopVisualStyle.raised.opacity(0.9))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(0.13), lineWidth: 0.75)
            }
            .shadow(color: .black.opacity(0.52), radius: 42, y: 18)
            .padding(32)
        }
    }

    @ViewBuilder
    private func localOrRemotePreview(
        for item: WorkshopCatalogItem
    ) -> some View {
        if player.hasDownloadedItem(item.id) {
            WorkshopLocalProjectPreview(
                itemID: item.id,
                title: item.title,
                fallbackURL: item.fullPreviewURL
            )
        } else {
            WorkshopPreviewImage(
                url: item.fullPreviewURL,
                animated: false,
                maxPixelSize: 1_600,
                loadDelay: .milliseconds(120)
            )
            .aspectRatio(contentMode: .fit)
        }
    }

    private var catalogColumn: some View {
        VStack(spacing: 0) {
            catalogToolbar

            Group {
                if catalog.items.isEmpty, catalog.isLoading {
                    loadingGrid
                } else if let errorMessage = catalog.errorMessage,
                          catalog.items.isEmpty
                {
                    catalogError(errorMessage)
                } else {
                    wallpaperGrid
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var catalogStatusText: String {
        if catalog.items.isEmpty, catalog.isLoading {
            return "connecting to Steam Workshop…"
        }
        if catalog.isLoading {
            return "\(catalog.items.count) results · refreshing…"
        }
        if catalog.isEnrichingTags {
            return "\(catalog.items.count) results · loading tags…"
        }
        if catalog.tagEnrichmentUnavailable {
            return "\(catalog.items.count) results · tags unavailable"
        }
        return "\(catalog.items.count) results"
    }

    private var catalogToolbar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(catalogStatusText)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(WorkshopVisualStyle.inkQuiet)

                if catalog.isLoading || catalog.isEnrichingTags {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(WorkshopVisualStyle.accent)
                }

                Spacer()

                if let error = catalog.errorMessage, !catalog.items.isEmpty {
                    Button("catalog unavailable · retry") {
                        catalog.load()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(WorkshopVisualStyle.mature)
                    .help(error)
                }
            }

            if !catalog.filters.activeFilters.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 7) {
                        ForEach(catalog.filters.activeFilters) { filter in
                            activeFilterChip(filter)
                        }

                        Button("Сбросить") {
                            catalog.clearFilters()
                        }
                        .font(.system(size: 11, weight: .medium))
                        .buttonStyle(.plain)
                        .foregroundStyle(WorkshopVisualStyle.secondaryText)
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private func activeFilterChip(_ filter: WorkshopActiveFilter) -> some View {
        let tint = filter.isMature
            ? WorkshopVisualStyle.mature
            : WorkshopVisualStyle.accent

        return Button {
            catalog.removeFilter(tag: filter.steamTag)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: filter.systemImage)
                Text(filter.title)
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(tint.opacity(0.12), in: Capsule())
            .overlay {
                Capsule().stroke(tint.opacity(0.25), lineWidth: 0.75)
            }
        }
        .buttonStyle(.plain)
        .help("Снять фильтр \(filter.title)")
    }

    private var wallpaperGrid: some View {
        ScrollView {
            LazyVGrid(
                columns: [
                    GridItem(
                        .adaptive(minimum: 210, maximum: 310),
                        spacing: 14
                    ),
                ],
                spacing: 18
            ) {
                ForEach(catalog.items) { item in
                    wallpaperCard(item)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 26)
        }
        .scrollIndicators(.hidden)
    }

    private func wallpaperCard(_ item: WorkshopCatalogItem) -> some View {
        let isSelected = catalog.selectedItem?.id == item.id
        let isHovered = hoveredItemID == item.id

        return Button {
            guard !download.isBusy else { return }
            catalog.selectedItem = item
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                ZStack(alignment: .topLeading) {
                    WorkshopPreviewImage(
                        url: item.previewURL,
                        animated: false,
                        maxPixelSize: 480
                    )

                    if isSelected {
                        HStack(spacing: 5) {
                            Rectangle()
                                .fill(WorkshopVisualStyle.accent)
                                .frame(width: 5, height: 12)
                            Text("selected")
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                        }
                        .foregroundStyle(WorkshopVisualStyle.ink)
                        .padding(.horizontal, 7)
                        .frame(height: 24)
                        .background(Color.black.opacity(0.58), in: Capsule())
                        .padding(8)
                    }
                }
                .aspectRatio(16 / 10, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(
                            isSelected
                                ? WorkshopVisualStyle.accent.opacity(0.9)
                                : Color.white.opacity(isHovered ? 0.19 : 0.07),
                            lineWidth: isSelected ? 1.25 : 0.75
                        )
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(WorkshopVisualStyle.ink)
                        .lineLimit(1)
                    Text(cardMetadata(for: item))
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(WorkshopVisualStyle.secondaryText)
                        .lineLimit(1)
                }
            }
            .shadow(
                color: .black.opacity(isHovered ? 0.34 : 0.2),
                radius: isHovered ? 10 : 4,
                y: isHovered ? 5 : 2
            )
            .offset(y: isHovered && !download.isBusy ? -1 : 0)
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.18),
                value: isHovered
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredItemID = hovering ? item.id : nil
        }
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                catalog.selectedItem = item
                showingQuickLook = true
            }
        )
        .onAppear {
            catalog.loadMoreIfNeeded(appearingItemID: item.id)
        }
    }

    private func cardMetadata(for item: WorkshopCatalogItem) -> String {
        let type = item.tags.first {
            WorkshopProjectType.allCases.map(\.steamTag).contains($0)
        }
        return [item.author, type]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    private var libraryColumn: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("\(library.filteredItems.count) local projects")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(WorkshopVisualStyle.inkQuiet)

                if library.isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(WorkshopVisualStyle.accent)
                }

                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            if library.isLoading, library.items.isEmpty {
                loadingGrid
            } else if library.filteredItems.isEmpty {
                libraryEmptyState
            } else {
                libraryGrid
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var libraryGrid: some View {
        ScrollView {
            LazyVGrid(
                columns: [
                    GridItem(
                        .adaptive(minimum: 210, maximum: 310),
                        spacing: 14
                    ),
                ],
                spacing: 18
            ) {
                ForEach(library.filteredItems) { item in
                    libraryCard(item)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 26)
        }
        .scrollIndicators(.hidden)
    }

    private func libraryCard(_ item: WorkshopLibraryItem) -> some View {
        let isSelected = library.selectedItem?.id == item.id
        let isHovered = hoveredItemID == item.id

        return Button {
            library.selectedItem = item
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                ZStack(alignment: .topLeading) {
                    if let previewURL = item.previewURL {
                        WorkshopPreviewImage(
                            url: previewURL,
                            animated: false,
                            maxPixelSize: 480
                        )
                    } else {
                        ZStack {
                            Color.white.opacity(0.025)
                            Image(systemName: "shippingbox")
                                .font(.system(size: 26, weight: .regular))
                                .foregroundStyle(WorkshopVisualStyle.inkQuiet)
                        }
                    }

                    if isSelected {
                        Rectangle()
                            .fill(WorkshopVisualStyle.accent)
                            .frame(width: 5, height: 13)
                            .padding(10)
                    }
                }
                .aspectRatio(16 / 10, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(
                            isSelected
                                ? WorkshopVisualStyle.accent.opacity(0.9)
                                : Color.white.opacity(isHovered ? 0.19 : 0.07),
                            lineWidth: isSelected ? 1.25 : 0.75
                        )
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(WorkshopVisualStyle.ink)
                        .lineLimit(1)
                    HStack(spacing: 7) {
                        Text(item.kind.lowercased())
                        Text(formattedSize(item.sizeBytes))
                    }
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(WorkshopVisualStyle.secondaryText)
                }
            }
            .shadow(
                color: .black.opacity(isHovered ? 0.32 : 0.18),
                radius: isHovered ? 10 : 4,
                y: isHovered ? 5 : 2
            )
            .offset(y: isHovered ? -1 : 0)
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.16),
                value: isHovered
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredItemID = hovering ? item.id : nil
        }
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                library.selectedItem = item
                showingQuickLook = true
            }
        )
    }

    private var libraryEmptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "square.stack.3d.up.slash")
                .font(.system(size: 36, weight: .medium))
                .foregroundStyle(Color(hex: 0x66C0F4))
            Text(
                library.items.isEmpty
                    ? "Загрузок пока нет"
                    : "Ничего не найдено"
            )
            .font(.system(size: 20, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            Text(
                library.items.isEmpty
                    ? "Скачай обои из витрины — они появятся здесь."
                    : "Измени запрос или очисти поиск."
            )
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Color(hex: 0x8EA1AF))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func formattedSize(_ bytes: Int64) -> String {
        ByteCountFormatter.string(
            fromByteCount: bytes,
            countStyle: .file
        )
    }

    private var loadingGrid: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 210, maximum: 310), spacing: 14)],
                spacing: 18
            ) {
                ForEach(0 ..< 12, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 7) {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                Color.white.opacity(
                                    index.isMultiple(of: 3) ? 0.055 : 0.03
                                )
                            )
                            .aspectRatio(16 / 10, contentMode: .fit)

                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.white.opacity(0.055))
                            .frame(width: 120, height: 10)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.white.opacity(0.03))
                            .frame(width: 82, height: 8)
                    }
                    .redacted(reason: .placeholder)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func catalogError(_ message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(Color(hex: 0x66C0F4))
            Text("Каталог не загрузился")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color(hex: 0x8EA1AF))
            Button("Попробовать ещё раз") {
                catalog.load()
            }
            .buttonStyle(GlassButtonStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func installOrDownload(_ item: WorkshopCatalogItem) {
        if player.hasDownloadedItem(item.id) {
            Task {
                await player.install(itemID: item.id, title: item.title)
            }
        } else {
            startDownload(item, autoApply: true)
        }
    }

    private func startDownload(
        _ item: WorkshopCatalogItem,
        autoApply: Bool
    ) {
        download.input = item.id
        download.inputChanged()
        autoApplyIntent.arm(
            itemID: item.id,
            title: item.title,
            autoApply: autoApply
        )
        download.startDownload()
    }

    private func handleDownloadState(_ newState: WorkshopViewModel.State) {
        if newState == .success {
            let request = autoApplyIntent.consume(
                completedItemID: download.currentItemID
            )

            Task {
                if let request {
                    await player.install(
                        itemID: request.itemID,
                        title: request.title
                    )
                }
            }
        }
    }

}

struct DownloadButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Color(red: 0.10, green: 0.09, blue: 0.13))
            .padding(.horizontal, 16)
            .frame(height: 46)
            .background(
                isEnabled
                    ? WorkshopVisualStyle.accent
                    : WorkshopVisualStyle.inkQuiet.opacity(0.45)
            )
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .shadow(
                color: .black.opacity(isEnabled ? 0.2 : 0),
                radius: 10,
                y: 5
            )
    }
}

struct TerminalPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(Color(red: 0.10, green: 0.09, blue: 0.13))
            .padding(.horizontal, 11)
            .frame(height: 32)
            .background(
                isEnabled
                    ? WorkshopVisualStyle.accent.opacity(
                        configuration.isPressed ? 0.75 : 1
                    )
                    : WorkshopVisualStyle.inkQuiet.opacity(0.36)
            )
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct GlassButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(WorkshopVisualStyle.ink.opacity(0.88))
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(Color.black.opacity(configuration.isPressed ? 0.24 : 0.13))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(WorkshopVisualStyle.hairline, lineWidth: 0.75)
            }
    }
}

struct GlassIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(WorkshopVisualStyle.ink.opacity(0.8))
            .background(Color.black.opacity(configuration.isPressed ? 0.24 : 0.13))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(WorkshopVisualStyle.hairline, lineWidth: 0.75)
            }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}
