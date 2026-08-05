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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            catalogBackground

            VStack(spacing: 0) {
                topBar
                Rectangle()
                    .fill(Color.white.opacity(0.07))
                    .frame(height: 1)
                mainContent
            }
        }
        .preferredColorScheme(.dark)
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
            WorkshopVisualStyle.canvas

            LinearGradient(
                colors: [
                    Color(red: 0.11, green: 0.23, blue: 0.36).opacity(0.7),
                    Color(red: 0.07, green: 0.10, blue: 0.17).opacity(0.45),
                    Color(red: 0.03, green: 0.04, blue: 0.07),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(WorkshopVisualStyle.accent.opacity(0.11))
                .frame(width: 520, height: 520)
                .blur(radius: 110)
                .offset(x: 380, y: -260)
        }
        .ignoresSafeArea()
    }

    private var topBar: some View {
        HStack(spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(WorkshopVisualStyle.accent)
                    .frame(width: 42, height: 42)
                    .workshopGlass(cornerRadius: 12, emphasized: true)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Wallpaper Workshop")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(WorkshopVisualStyle.secondaryText)
                    Text(
                        collectionMode == .storefront
                            ? "Витрина"
                            : "Мои загрузки"
                    )
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 220, alignment: .leading)

            searchField

            Button {
                if collectionMode == .storefront {
                    catalog.load()
                } else {
                    library.load()
                }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 38, height: 38)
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
                    Label(
                        player.state == .paused ? "Продолжить" : "На паузу",
                        systemImage: player.state == .paused
                            ? "play.fill"
                            : "pause.fill"
                    )
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 12)
                    .frame(height: 38)
                }
                .buttonStyle(GlassButtonStyle())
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
                Label(
                    collectionMode == .storefront
                        ? "Мои загрузки"
                        : "Витрина",
                    systemImage: collectionMode == .storefront
                        ? "square.stack.3d.up.fill"
                        : "square.grid.2x2.fill"
                )
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 14)
                    .frame(height: 38)
            }
            .buttonStyle(GlassButtonStyle())
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 13)
        .background(.ultraThinMaterial)
        .background(Color.black.opacity(0.1))
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color(hex: 0x7F93A3))

            TextField(
                collectionMode == .storefront
                    ? "Название, автор или выбери #тег…"
                    : "Название, ID, формат или тег…",
                text: searchTextBinding
            )
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(.white)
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
                        .foregroundStyle(Color(hex: 0x7F93A3))
                }
                .buttonStyle(.plain)
            }

            if collectionMode == .storefront {
                Text("↵")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(hex: 0x627583))
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
        .workshopGlass(cornerRadius: 12, emphasized: true)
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

            Rectangle()
                .fill(Color.white.opacity(0.07))
                .frame(width: 1)

            Group {
                if collectionMode == .storefront {
                    inspector
                } else {
                    libraryInspector
                }
            }
            .frame(width: 365)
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

    private var catalogToolbar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Picker("Сортировка", selection: sortBinding) {
                    ForEach(WorkshopCatalogSort.allCases) { sort in
                        Text(sort.title).tag(sort)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 274)

                Button {
                    filterDraft = catalog.filters
                    showingFilters = true
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "line.3.horizontal.decrease")
                        Text("Фильтры")
                        if catalog.filters.activeCount > 0 {
                            Text("\(catalog.filters.activeCount)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(minWidth: 19, minHeight: 19)
                                .background(
                                    WorkshopVisualStyle.accent,
                                    in: Circle()
                                )
                        }
                    }
                    .padding(.horizontal, 11)
                    .frame(height: 32)
                }
                .buttonStyle(GlassButtonStyle())
                .popover(isPresented: $showingFilters, arrowEdge: .bottom) {
                    WorkshopFilterPopover(filters: $filterDraft) {
                        catalog.applyFilters(filterDraft)
                    }
                }

                Spacer()

                if catalog.isLoading, !catalog.items.isEmpty {
                    ProgressView()
                        .controlSize(.small)
                }

                Text(
                    catalog.items.isEmpty
                        ? "STEAM WORKSHOP"
                        : "\(catalog.items.count) ЗАГРУЖЕНО"
                )
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .tracking(0.8)
                .foregroundStyle(WorkshopVisualStyle.tertiaryText)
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
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var sortBinding: Binding<WorkshopCatalogSort> {
        Binding(
            get: { catalog.selectedSort },
            set: { catalog.changeSort(to: $0) }
        )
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
                        .adaptive(minimum: 180, maximum: 250),
                        spacing: 14
                    ),
                ],
                spacing: 14
            ) {
                ForEach(catalog.items) { item in
                    wallpaperCard(item)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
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
            ZStack(alignment: .bottomLeading) {
                WorkshopPreviewImage(url: item.previewURL, animated: false)

                LinearGradient(
                    colors: [
                        .clear,
                        Color(hex: 0x060A0F).opacity(0.12),
                        Color(hex: 0x060A0F).opacity(0.92),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text(item.author)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(WorkshopVisualStyle.secondaryText)
                        .lineLimit(1)
                }
                .padding(13)

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(WorkshopVisualStyle.accent, in: Circle())
                        .padding(10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .stroke(
                        isSelected
                            ? WorkshopVisualStyle.accent.opacity(0.82)
                            : Color.white.opacity(isHovered ? 0.22 : 0.08),
                        lineWidth: isSelected ? 1.25 : 0.75
                    )
            }
            .shadow(
                color: .black.opacity(isHovered ? 0.34 : 0.2),
                radius: isHovered ? 16 : 8,
                y: isHovered ? 9 : 5
            )
            .offset(y: isHovered && !download.isBusy ? -2 : 0)
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.18),
                value: isHovered
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredItemID = hovering ? item.id : nil
        }
        .onAppear {
            catalog.loadMoreIfNeeded(appearingItemID: item.id)
        }
    }

    private func tagRail(
        _ tags: [String],
        action: @escaping (String) -> Void
    ) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 7) {
                ForEach(tags, id: \.self) { tag in
                    Button {
                        action(tag)
                    } label: {
                        Label(tag, systemImage: "tag")
                            .font(.system(size: 10, weight: .medium))
                            .padding(.horizontal, 9)
                            .frame(height: 25)
                            .foregroundStyle(WorkshopVisualStyle.accent)
                            .background(WorkshopVisualStyle.accent.opacity(0.1))
                            .clipShape(Capsule())
                            .overlay {
                                Capsule()
                                    .stroke(
                                        WorkshopVisualStyle.accent.opacity(0.2),
                                        lineWidth: 1
                                    )
                            }
                    }
                    .buttonStyle(.plain)
                    .help("Показать обои с тегом \(tag)")
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private var libraryColumn: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Label("Локальная библиотека", systemImage: "internaldrive.fill")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: 0xB6C4CE))

                Spacer()

                if library.isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Color(hex: 0x66C0F4))
                }

                Text("\(library.filteredItems.count) ЗАГРУЖЕНО")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(Color(hex: 0x738897))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)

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
                        .adaptive(minimum: 180, maximum: 250),
                        spacing: 14
                    ),
                ],
                spacing: 14
            ) {
                ForEach(library.filteredItems) { item in
                    libraryCard(item)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }

    private func libraryCard(_ item: WorkshopLibraryItem) -> some View {
        let isSelected = library.selectedItem?.id == item.id
        let isHovered = hoveredItemID == item.id

        return Button {
            library.selectedItem = item
        } label: {
            ZStack(alignment: .bottomLeading) {
                if let previewURL = item.previewURL {
                    WorkshopPreviewImage(url: previewURL, animated: false)
                } else {
                    ZStack {
                        Color(hex: 0x14212B)
                        Image(systemName: "shippingbox.fill")
                            .font(.system(size: 34, weight: .semibold))
                            .foregroundStyle(Color(hex: 0x5C7483))
                    }
                }

                LinearGradient(
                    colors: [
                        .clear,
                        Color(hex: 0x060A0F).opacity(0.12),
                        Color(hex: 0x060A0F).opacity(0.94),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    HStack(spacing: 7) {
                        Text(item.kind)
                        Text(formattedSize(item.sizeBytes))
                    }
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xA7BCC9))
                }
                .padding(13)
            }
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(
                        isSelected
                            ? Color(hex: 0x66C0F4)
                            : Color.white.opacity(isHovered ? 0.24 : 0.07),
                        lineWidth: isSelected ? 2 : 1
                    )
            }
            .shadow(
                color: isSelected
                    ? Color(hex: 0x2C9AD2).opacity(0.24)
                    : .black.opacity(0.2),
                radius: isSelected ? 18 : 8,
                y: 6
            )
            .scaleEffect(isHovered ? 1.012 : 1)
            .animation(.easeOut(duration: 0.16), value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredItemID = hovering ? item.id : nil
        }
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

    @ViewBuilder
    private var libraryInspector: some View {
        if let item = library.selectedItem {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    libraryPreview(item)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.title)
                            .font(
                                .system(
                                    size: 24,
                                    weight: .bold,
                                    design: .rounded
                                )
                            )
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack {
                            Label(item.kind, systemImage: "doc.fill")
                            Spacer()
                            Text(formattedSize(item.sizeBytes))
                        }
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(hex: 0x879BA9))

                        Text("#\(item.id)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color(hex: 0x647987))

                        if !item.tags.isEmpty {
                            tagRail(item.tags) { tag in
                                library.searchText = tag
                            }
                        }
                    }

                    Button {
                        Task {
                            await player.install(
                                itemID: item.id,
                                title: item.title
                            )
                        }
                    } label: {
                        Label(
                            player.activeItemID == item.id
                                ? "Переустановить обои"
                                : "Поставить как обои",
                            systemImage: "play.display"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DownloadButtonStyle())

                    HStack(spacing: 10) {
                        Button {
                            library.reveal(item)
                        } label: {
                            Label("Показать файлы", systemImage: "folder.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GlassButtonStyle())

                        Button {
                            pendingTrashItem = item
                        } label: {
                            Image(systemName: "trash.fill")
                                .frame(width: 32)
                        }
                        .buttonStyle(GlassButtonStyle())
                        .help("Переместить загрузку в Корзину")
                    }

                    if player.displayedItemID == item.id {
                        libraryPlayerStatus
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .background(Color(hex: 0x0B121B).opacity(0.82))
        } else {
            VStack(spacing: 13) {
                Image(systemName: "square.stack.3d.up.fill")
                    .font(.system(size: 34, weight: .medium))
                    .foregroundStyle(Color(hex: 0x66C0F4))
                Text("Выбери загрузку")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x8EA1AF))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(hex: 0x0B121B).opacity(0.72))
        }
    }

    private func libraryPreview(_ item: WorkshopLibraryItem) -> some View {
        ZStack {
            if let previewURL = item.previewURL {
                WorkshopPreviewImage(url: previewURL, animated: false)
                    .scaleEffect(1.28)
                    .blur(radius: 26)
                    .opacity(0.52)

                Color(hex: 0x08101A).opacity(0.26)

                WorkshopPreviewImage(url: previewURL, animated: true)
                    .padding(14)
            } else {
                Color(hex: 0x14212B)
                Image(systemName: "shippingbox.fill")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x5C7483))
            }
        }
        .frame(height: 315)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(alignment: .topLeading) {
            Text("DOWNLOADED")
                .font(.system(size: 9, weight: .black, design: .monospaced))
                .tracking(1.4)
                .foregroundStyle(Color(hex: 0xD8F3FF))
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(Color(hex: 0x0A1822).opacity(0.82), in: Capsule())
                .padding(12)
        }
    }

    private var libraryPlayerStatus: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: playerStatusIcon)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(playerStatusColor)
                    .frame(width: 38, height: 38)
                    .background(playerStatusColor.opacity(0.12), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(playerStatusTitle)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(player.statusMessage)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(hex: 0x91A5B2))
                }
            }

            if player.activeItemID != nil {
                HStack(spacing: 10) {
                    Button {
                        if player.state == .paused {
                            player.resume()
                        } else {
                            player.pause()
                        }
                    } label: {
                        Label(
                            player.state == .paused ? "Продолжить" : "Пауза",
                            systemImage: player.state == .paused
                                ? "play.fill"
                                : "pause.fill"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GlassButtonStyle())

                    Button("Выключить") {
                        player.stop()
                    }
                    .buttonStyle(GlassButtonStyle())
                }
            }
        }
        .padding(15)
        .background(Color(hex: 0x7DE2D1).opacity(0.055))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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
                columns: [GridItem(.adaptive(minimum: 180, maximum: 250), spacing: 14)],
                spacing: 14
            ) {
                ForEach(0 ..< 12, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(Color.white.opacity(index.isMultiple(of: 3) ? 0.06 : 0.035))
                        .aspectRatio(1, contentMode: .fit)
                        .overlay {
                            ProgressView()
                                .controlSize(.small)
                                .tint(Color(hex: 0x536A79))
                        }
                }
            }
            .padding(.horizontal, 20)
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

    @ViewBuilder
    private var inspector: some View {
        if let item = catalog.selectedItem {
            selectedItemInspector(item)
        } else {
            VStack(spacing: 14) {
                ProgressView()
                    .controlSize(.large)
                    .tint(Color(hex: 0x66C0F4))
                Text("Собираю витрину…")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x8EA1AF))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(hex: 0x0B121B).opacity(0.72))
        }
    }

    private func selectedItemInspector(_ item: WorkshopCatalogItem) -> some View {
        ZStack {
            WorkshopPreviewImage(url: item.previewURL, animated: false)
                .scaleEffect(1.8)
                .blur(radius: 72)
                .opacity(0.2)
                .ignoresSafeArea()

            Color.black.opacity(0.24)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    cinematicPreview(item)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.title)
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack {
                            Label(item.author, systemImage: "person.crop.circle")
                                .lineLimit(1)
                            Spacer()
                            Text("#\(item.id)")
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                        }
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(WorkshopVisualStyle.secondaryText)

                        if !item.tags.isEmpty {
                            tagRail(item.tags) { tag in
                                catalog.selectTag(tag)
                            }
                        }
                    }

                    if download.currentItemID == item.id, download.state != .idle {
                        downloadStatus(for: item)
                    } else {
                        downloadActions(for: item)
                    }

                    if player.displayedItemID == item.id {
                        playerStatus(for: item)
                    }
                }
                .padding(18)
            }
            .scrollIndicators(.hidden)
        }
        .background(.ultraThinMaterial.opacity(0.72))
    }

    private func cinematicPreview(_ item: WorkshopCatalogItem) -> some View {
        ZStack {
            WorkshopPreviewImage(url: item.previewURL, animated: false)
                .scaleEffect(1.28)
                .blur(radius: 26)
                .opacity(0.52)

            Color(hex: 0x08101A).opacity(0.26)

            WorkshopPreviewImage(url: item.fullPreviewURL, animated: true)
                .padding(12)
        }
        .frame(height: 305)
        .workshopGlass(cornerRadius: 22, emphasized: true)
        .overlay(alignment: .topLeading) {
            Text("PREVIEW")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .tracking(1.1)
                .foregroundStyle(Color(hex: 0xD8F3FF))
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(12)
        }
        .shadow(color: Color(hex: 0x66C0F4).opacity(0.13), radius: 25, y: 10)
    }

    private func downloadActions(for item: WorkshopCatalogItem) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            Button {
                installOrDownload(item)
            } label: {
                Label(
                    primaryActionTitle(for: item),
                    systemImage: player.activeItemID == item.id
                        ? "arrow.triangle.2.circlepath"
                        : "display.and.arrow.down"
                )
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(DownloadButtonStyle())

            HStack(spacing: 10) {
                Button {
                    startDownload(item, autoApply: false)
                } label: {
                    Label("Только скачать", systemImage: "arrow.down.to.line")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(GlassButtonStyle())

                Button {
                    NSWorkspace.shared.open(item.workshopURL)
                } label: {
                    Image(systemName: "arrow.up.right.square")
                        .frame(width: 32)
                }
                .buttonStyle(GlassButtonStyle())
                .help("Страница Steam")

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(item.id, forType: .string)
                } label: {
                    Image(systemName: "number")
                        .frame(width: 34)
                }
                .buttonStyle(GlassButtonStyle())
                .help("Скопировать Item ID")
            }

            Label(
                "scene.pkg: первый статический image-layer уже работает; "
                    + "эффекты, частицы и SceneScript — следующий этап.",
                systemImage: "play.rectangle.on.rectangle"
            )
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Color(hex: 0x718796))
            .padding(.top, 3)
        }
    }

    @ViewBuilder
    private func downloadStatus(for item: WorkshopCatalogItem) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 10) {
                statusIcon
                VStack(alignment: .leading, spacing: 2) {
                    Text(statusTitle)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(download.statusMessage)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(hex: 0x91A5B2))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if download.state == .authorizing {
                VStack(spacing: 11) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 17, style: .continuous)
                            .fill(.white)

                        if let qrImage = download.qrImage {
                            Image(nsImage: qrImage)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .padding(12)
                        } else {
                            ProgressView()
                                .tint(Color(hex: 0x2C72AA))
                        }
                    }
                    .frame(width: 220, height: 220)

                    Text(WorkshopAuthenticationMessages.qrInstructions)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: 0xBFD0DA))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }

            if download.state == .checkingAuthorization
                || download.state == .downloading
            {
                if let progress = download.progress {
                    ProgressView(value: progress)
                        .tint(Color(hex: 0x66C0F4))
                } else {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Color(hex: 0x66C0F4))
                }
            }

            if download.isBusy {
                Button("Остановить") {
                    autoApplyIntent.clear()
                    download.cancel()
                }
                .buttonStyle(GlassButtonStyle())
                .frame(maxWidth: .infinity)
            } else if download.state == .success {
                Button {
                    download.revealDestination()
                } label: {
                    Label("Показать файлы в Finder", systemImage: "folder.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(DownloadButtonStyle())
            } else {
                Button("Попробовать снова") {
                    startDownload(
                        item,
                        autoApply: autoApplyIntent.matches(itemID: item.id)
                    )
                }
                .buttonStyle(DownloadButtonStyle())
            }
        }
        .padding(15)
        .background(Color.white.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.07), lineWidth: 1)
        }
    }

    private func playerStatus(
        for item: WorkshopCatalogItem
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: playerStatusIcon)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(playerStatusColor)
                    .frame(width: 38, height: 38)
                    .background(playerStatusColor.opacity(0.12), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(playerStatusTitle)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(player.statusMessage)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(hex: 0x91A5B2))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if player.state == .preparing {
                ProgressView()
                    .controlSize(.small)
                    .tint(Color(hex: 0x7DE2D1))
            }

            if player.activeItemID == item.id {
                HStack(spacing: 10) {
                    Button {
                        if player.state == .paused {
                            player.resume()
                        } else {
                            player.pause()
                        }
                    } label: {
                        Label(
                            player.state == .paused ? "Продолжить" : "Пауза",
                            systemImage: player.state == .paused
                                ? "play.fill"
                                : "pause.fill"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GlassButtonStyle())

                    Button("Выключить") {
                        player.stop()
                    }
                    .buttonStyle(GlassButtonStyle())
                }
            }
        }
        .padding(15)
        .background(Color(hex: 0x7DE2D1).opacity(0.055))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(playerStatusColor.opacity(0.16), lineWidth: 1)
        }
    }

    private func primaryActionTitle(
        for item: WorkshopCatalogItem
    ) -> String {
        if player.activeItemID == item.id {
            return "Переустановить обои"
        }
        return player.hasDownloadedItem(item.id)
            ? "Поставить как обои"
            : "Скачать и поставить"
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

    private var playerStatusTitle: String {
        switch player.state {
        case .idle: "Плеер выключен"
        case .preparing: "Готовлю живые обои"
        case .playing: "Сейчас на рабочем столе"
        case .paused: "Живые обои на паузе"
        case .failure: "Этот проект не запустился"
        }
    }

    private var playerStatusIcon: String {
        switch player.state {
        case .idle: "display"
        case .preparing: "gearshape.2.fill"
        case .playing: "play.display"
        case .paused: "pause.circle.fill"
        case .failure: "exclamationmark.triangle.fill"
        }
    }

    private var playerStatusColor: Color {
        player.state == .failure
            ? Color(hex: 0xFF786B)
            : Color(hex: 0x7DE2D1)
    }

    private var statusTitle: String {
        switch download.state {
        case .checkingAuthorization: "Проверяю Steam"
        case .authorizing: "Разреши доступ один раз"
        case .downloading: "Файлы в пути"
        case .success: "Файлы готовы"
        case .failure: "Не удалось скачать"
        case .idle: "Готов к загрузке"
        }
    }

    private var statusIcon: some View {
        let icon: String = switch download.state {
        case .checkingAuthorization, .downloading: "arrow.down.circle.fill"
        case .authorizing: "qrcode.viewfinder"
        case .success: "checkmark.circle.fill"
        case .failure: "exclamationmark.triangle.fill"
        case .idle: "shippingbox.fill"
        }
        let color = download.state == .failure
            ? Color(hex: 0xFF786B)
            : Color(hex: 0x66C0F4)

        return Image(systemName: icon)
            .font(.system(size: 19, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: 38, height: 38)
            .background(color.opacity(0.12), in: Circle())
    }
}

@MainActor
private final class WorkshopImageLoader: ObservableObject {
    @Published private(set) var image: NSImage?
    @Published private(set) var failed = false

    private static let cache = NSCache<NSURL, NSImage>()

    func load(_ url: URL) async {
        if let cached = Self.cache.object(forKey: url as NSURL) {
            image = cached
            failed = false
            return
        }

        if url.isFileURL {
            guard let loadedImage = NSImage(contentsOf: url) else {
                failed = true
                return
            }
            Self.cache.setObject(loadedImage, forKey: url as NSURL)
            image = loadedImage
            failed = false
            return
        }

        do {
            var request = URLRequest(url: url)
            request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
            request.timeoutInterval = 20

            let (data, response) = try await URLSession.shared.data(for: request)
            guard
                let httpResponse = response as? HTTPURLResponse,
                (200 ..< 300).contains(httpResponse.statusCode),
                let loadedImage = NSImage(data: data)
            else {
                failed = true
                return
            }

            Self.cache.setObject(loadedImage, forKey: url as NSURL)
            image = loadedImage
            failed = false
        } catch is CancellationError {
            return
        } catch {
            failed = true
        }
    }
}

private struct WorkshopPreviewImage: View {
    let url: URL
    let animated: Bool
    @StateObject private var loader = WorkshopImageLoader()

    var body: some View {
        Group {
            if let image = loader.image {
                if animated {
                    AnimatedWorkshopImage(image: image)
                } else {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                }
            } else if loader.failed {
                ZStack {
                    Color(hex: 0x16212B)
                    Image(systemName: "photo")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(Color(hex: 0x526775))
                }
            } else {
                ZStack {
                    Color(hex: 0x111B25)
                    ProgressView()
                        .controlSize(.small)
                        .tint(Color(hex: 0x5C7483))
                }
            }
        }
        .clipped()
        .task(id: url) {
            await loader.load(url)
        }
    }
}

private struct AnimatedWorkshopImage: NSViewRepresentable {
    let image: NSImage

    func makeNSView(context: Context) -> NSImageView {
        let imageView = WorkshopNSImageView()
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.imageAlignment = .alignCenter
        imageView.animates = true
        imageView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        imageView.setContentHuggingPriority(.defaultLow, for: .vertical)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return imageView
    }

    func updateNSView(_ imageView: NSImageView, context: Context) {
        imageView.image = image
        imageView.animates = true
    }
}

private final class WorkshopNSImageView: NSImageView {
    override var intrinsicContentSize: NSSize {
        NSSize(
            width: NSView.noIntrinsicMetric,
            height: NSView.noIntrinsicMetric
        )
    }
}

struct DownloadButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(height: 46)
            .background(
                LinearGradient(
                    colors: isEnabled
                        ? [Color(red: 0.26, green: 0.67, blue: 1), Color(red: 0.10, green: 0.48, blue: 0.95)]
                        : [Color.gray.opacity(0.55), Color.gray.opacity(0.4)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .shadow(
                color: isEnabled
                    ? Color(hex: 0x2C9AD2).opacity(0.22)
                    : .clear,
                radius: 14,
                y: 7
            )
    }
}

struct GlassButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color.white.opacity(0.84))
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(.ultraThinMaterial)
            .background(Color.white.opacity(configuration.isPressed ? 0.09 : 0.025))
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(Color.white.opacity(0.07), lineWidth: 1)
            }
    }
}

struct GlassIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.white.opacity(0.78))
            .background(.ultraThinMaterial)
            .background(Color.white.opacity(configuration.isPressed ? 0.09 : 0.025))
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(Color.white.opacity(0.07), lineWidth: 1)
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
