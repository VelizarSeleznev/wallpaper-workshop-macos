import Foundation

enum WorkshopProjectType: String, CaseIterable, Identifiable, Sendable {
    case scene = "Scene"
    case video = "Video"
    case application = "Application"
    case web = "Web"

    var id: Self { self }
    var steamTag: String { rawValue }

    var title: String {
        switch self {
        case .scene: "Сцена"
        case .video: "Видео"
        case .application: "Приложение"
        case .web: "Веб"
        }
    }

    var systemImage: String {
        switch self {
        case .scene: "sparkles.rectangle.stack"
        case .video: "play.rectangle"
        case .application: "app.window"
        case .web: "globe"
        }
    }
}

enum WorkshopAgeRating: String, CaseIterable, Identifiable, Sendable {
    case everyone = "Everyone"
    case questionable = "Questionable"
    case mature = "Mature"

    var id: Self { self }
    var steamTag: String { rawValue }

    var title: String {
        switch self {
        case .everyone: "Для всех"
        case .questionable: "Сомнительное"
        case .mature: "18+"
        }
    }

    var systemImage: String {
        switch self {
        case .everyone: "checkmark.shield"
        case .questionable: "exclamationmark.triangle"
        case .mature: "18.circle"
        }
    }
}

enum WorkshopGenre: String, CaseIterable, Identifiable, Sendable {
    case abstract = "Abstract"
    case animal = "Animal"
    case anime = "Anime"
    case cartoon = "Cartoon"
    case cgi = "CGI"
    case cyberpunk = "Cyberpunk"
    case fantasy = "Fantasy"
    case game = "Game"
    case girls = "Girls"
    case guys = "Guys"
    case landscape = "Landscape"
    case medieval = "Medieval"
    case memes = "Memes"
    case mmd = "MMD"
    case music = "Music"
    case nature = "Nature"
    case pixelArt = "Pixel art"
    case relaxing = "Relaxing"
    case retro = "Retro"
    case sciFi = "Sci-Fi"
    case sports = "Sports"
    case technology = "Technology"
    case television = "Television"
    case vehicle = "Vehicle"
    case unspecified = "Unspecified"

    var id: Self { self }
    var steamTag: String { rawValue }
    var title: String { rawValue }
    var systemImage: String { "tag" }
}

enum WorkshopFeature: String, CaseIterable, Identifiable, Sendable {
    case audioResponsive = "Audio responsive"
    case threeDimensional = "3D"
    case customizable = "Customizable"
    case puppetWarp = "Puppet Warp"
    case hdr = "HDR"
    case mediaIntegration = "Media Integration"
    case videoTexture = "Video Texture"

    var id: Self { self }
    var steamTag: String { rawValue }

    var title: String {
        switch self {
        case .audioResponsive: "Реакция на звук"
        case .threeDimensional: "3D"
        case .customizable: "Настраиваемые"
        case .puppetWarp: "Puppet Warp"
        case .hdr: "HDR"
        case .mediaIntegration: "Интеграция медиа"
        case .videoTexture: "Видеотекстура"
        }
    }

    var systemImage: String {
        switch self {
        case .audioResponsive: "waveform"
        case .threeDimensional: "cube.transparent"
        case .customizable: "slider.horizontal.3"
        case .puppetWarp: "figure.arms.open"
        case .hdr: "sun.max.trianglebadge.exclamationmark"
        case .mediaIntegration: "music.note.tv"
        case .videoTexture: "film.stack"
        }
    }
}

struct WorkshopActiveFilter: Identifiable, Equatable, Sendable {
    let steamTag: String
    let title: String
    let systemImage: String
    let isMature: Bool

    var id: String { steamTag.localizedLowercase }
}

struct WorkshopCatalogFilters: Equatable, Sendable {
    var projectType: WorkshopProjectType?
    var ageRating: WorkshopAgeRating?
    var genre: WorkshopGenre?
    var features: Set<WorkshopFeature>
    private(set) var customTags: [String]

    init(
        projectType: WorkshopProjectType? = nil,
        ageRating: WorkshopAgeRating? = nil,
        genre: WorkshopGenre? = nil,
        features: Set<WorkshopFeature> = [],
        customTags: [String] = []
    ) {
        self.projectType = projectType
        self.ageRating = ageRating
        self.genre = genre
        self.features = features
        self.customTags = []
        customTags.forEach { addCustomTag($0) }
    }

    var requiredTags: [String] {
        let typedTags = [
            projectType?.steamTag,
            ageRating?.steamTag,
            genre?.steamTag,
        ].compactMap { $0 }
            + WorkshopFeature.allCases.compactMap { feature in
                features.contains(feature) ? feature.steamTag : nil
            }

        var seen = Set<String>()
        return (typedTags + customTags).filter { tag in
            seen.insert(tag.localizedLowercase).inserted
        }
    }

    var activeCount: Int { requiredTags.count }

    var activeFilters: [WorkshopActiveFilter] {
        requiredTags.map { tag in
            if let type = WorkshopProjectType.matching(tag) {
                return .init(
                    steamTag: tag,
                    title: type.title,
                    systemImage: type.systemImage,
                    isMature: false
                )
            }
            if let rating = WorkshopAgeRating.matching(tag) {
                return .init(
                    steamTag: tag,
                    title: rating.title,
                    systemImage: rating.systemImage,
                    isMature: rating == .mature
                )
            }
            if let genre = WorkshopGenre.matching(tag) {
                return .init(
                    steamTag: tag,
                    title: genre.title,
                    systemImage: genre.systemImage,
                    isMature: false
                )
            }
            if let feature = WorkshopFeature.matching(tag) {
                return .init(
                    steamTag: tag,
                    title: feature.title,
                    systemImage: feature.systemImage,
                    isMature: false
                )
            }
            return .init(
                steamTag: tag,
                title: tag,
                systemImage: "number",
                isMature: false
            )
        }
    }

    mutating func addCustomTag(_ tag: String) {
        let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard !requiredTags.contains(where: {
            $0.caseInsensitiveCompare(trimmed) == .orderedSame
        }) else {
            return
        }
        customTags.append(trimmed)
    }

    mutating func selectItemTag(_ tag: String) {
        if let type = WorkshopProjectType.matching(tag) {
            projectType = type
        } else if let rating = WorkshopAgeRating.matching(tag) {
            ageRating = rating
        } else if let genre = WorkshopGenre.matching(tag) {
            self.genre = genre
        } else if let feature = WorkshopFeature.matching(tag) {
            features.insert(feature)
        } else {
            addCustomTag(tag)
        }
    }

    mutating func removeTag(_ tag: String) {
        if projectType?.steamTag.caseInsensitiveCompare(tag) == .orderedSame {
            projectType = nil
        } else if ageRating?.steamTag.caseInsensitiveCompare(tag) == .orderedSame {
            ageRating = nil
        } else if genre?.steamTag.caseInsensitiveCompare(tag) == .orderedSame {
            genre = nil
        } else if let feature = WorkshopFeature.matching(tag) {
            features.remove(feature)
        } else {
            customTags.removeAll {
                $0.caseInsensitiveCompare(tag) == .orderedSame
            }
        }
    }

    mutating func reset() {
        self = WorkshopCatalogFilters()
    }
}

private extension RawRepresentable where RawValue == String, Self: CaseIterable {
    static func matching(_ tag: String) -> Self? {
        allCases.first {
            $0.rawValue.caseInsensitiveCompare(tag) == .orderedSame
        }
    }
}
