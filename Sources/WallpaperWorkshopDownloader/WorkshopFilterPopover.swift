import SwiftUI

struct WorkshopFilterPopover: View {
    @Binding var filters: WorkshopCatalogFilters
    let onApply: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var genreSearch = ""

    private let columns = [
        GridItem(.adaptive(minimum: 112), spacing: 7),
    ]

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    projectTypeSection
                    ageSection
                    genreSection
                    featuresSection
                }
                .padding(18)
            }
            .scrollIndicators(.hidden)

            footer
        }
        .frame(width: 462, height: 610)
        .background(WorkshopVisualStyle.canvas.opacity(0.58))
        .background(.ultraThinMaterial)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "line.3.horizontal.decrease.circle.fill")
                .font(.system(size: 24, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(WorkshopVisualStyle.accent)

            VStack(alignment: .leading, spacing: 2) {
                Text("Фильтры Workshop")
                    .font(.system(size: 17, weight: .semibold))
                Text("Можно сочетать несколько категорий")
                    .font(.system(size: 11.5))
                    .foregroundStyle(WorkshopVisualStyle.secondaryText)
            }

            Spacer()

            if filters.activeCount > 0 {
                Text("\(filters.activeCount)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(minWidth: 24, minHeight: 24)
                    .background(WorkshopVisualStyle.accent, in: Circle())
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(WorkshopVisualStyle.hairline)
                .frame(height: 0.5)
        }
    }

    private var projectTypeSection: some View {
        filterSection("Тип проекта", systemImage: "rectangle.3.group") {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 7) {
                ForEach(WorkshopProjectType.allCases) { type in
                    filterChip(
                        type.title,
                        systemImage: type.systemImage,
                        selected: filters.projectType == type
                    ) {
                        filters.projectType = filters.projectType == type
                            ? nil
                            : type
                    }
                }
            }
        }
    }

    private var ageSection: some View {
        filterSection("Возраст", systemImage: "person.crop.circle.badge.checkmark") {
            HStack(spacing: 7) {
                ForEach(WorkshopAgeRating.allCases) { rating in
                    filterChip(
                        rating.title,
                        systemImage: rating.systemImage,
                        selected: filters.ageRating == rating,
                        tint: rating == .mature
                            ? WorkshopVisualStyle.mature
                            : WorkshopVisualStyle.accent
                    ) {
                        filters.ageRating = filters.ageRating == rating
                            ? nil
                            : rating
                    }
                }
            }
        }
    }

    private var genreSection: some View {
        filterSection("Жанр", systemImage: "tag") {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(WorkshopVisualStyle.tertiaryText)
                    TextField("Найти жанр", text: $genreSearch)
                        .textFieldStyle(.plain)
                    if !genreSearch.isEmpty {
                        Button {
                            genreSearch = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(WorkshopVisualStyle.tertiaryText)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .workshopGlass(cornerRadius: 9)

                LazyVGrid(columns: columns, alignment: .leading, spacing: 7) {
                    ForEach(filteredGenres) { genre in
                        filterChip(
                            genre.title,
                            systemImage: genre.systemImage,
                            selected: filters.genre == genre
                        ) {
                            filters.genre = filters.genre == genre ? nil : genre
                        }
                    }
                }
            }
        }
    }

    private var featuresSection: some View {
        filterSection("Возможности", systemImage: "wand.and.stars") {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 7) {
                ForEach(WorkshopFeature.allCases) { feature in
                    filterChip(
                        feature.title,
                        systemImage: feature.systemImage,
                        selected: filters.features.contains(feature)
                    ) {
                        if filters.features.contains(feature) {
                            filters.features.remove(feature)
                        } else {
                            filters.features.insert(feature)
                        }
                    }
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button("Сбросить") {
                filters.reset()
            }
            .buttonStyle(GlassButtonStyle())
            .disabled(filters.activeCount == 0)

            Spacer()

            Button("Отмена") {
                dismiss()
            }
            .buttonStyle(GlassButtonStyle())

            Button {
                onApply()
                dismiss()
            } label: {
                Text(filters.activeCount == 0
                     ? "Показать все"
                     : "Показать результаты")
            }
            .buttonStyle(DownloadButtonStyle())
        }
        .padding(14)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(WorkshopVisualStyle.hairline)
                .frame(height: 0.5)
        }
    }

    private var filteredGenres: [WorkshopGenre] {
        let query = genreSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return Array(WorkshopGenre.allCases) }
        return WorkshopGenre.allCases.filter {
            $0.title.localizedCaseInsensitiveContains(query)
        }
    }

    private func filterSection<Content: View>(
        _ title: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(WorkshopVisualStyle.secondaryText)
            content()
        }
    }

    private func filterChip(
        _ title: String,
        systemImage: String,
        selected: Bool,
        tint: Color = WorkshopVisualStyle.accent,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: selected ? "checkmark" : systemImage)
                .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .frame(height: 31)
                .foregroundStyle(selected ? .white : WorkshopVisualStyle.secondaryText)
                .background(selected ? tint.opacity(0.27) : Color.white.opacity(0.035))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(selected ? tint.opacity(0.68) : WorkshopVisualStyle.hairline)
                }
        }
        .buttonStyle(.plain)
    }
}
