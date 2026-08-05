import SwiftUI

enum WorkshopVisualStyle {
    static let canvas = Color(red: 0.067, green: 0.075, blue: 0.094)
    static let raised = Color(red: 0.102, green: 0.114, blue: 0.141)
    static let ink = Color(red: 0.949, green: 0.953, blue: 0.961)
    static let secondaryText = Color(red: 0.651, green: 0.663, blue: 0.69)
    static let tertiaryText = Color(red: 0.451, green: 0.467, blue: 0.502)
    static let inkQuiet = tertiaryText
    static let hairline = Color.white.opacity(0.09)
    static let accent = Color(red: 0.722, green: 0.647, blue: 0.851)
    static let success = Color(red: 0.529, green: 0.788, blue: 0.647)
    static let mature = Color(red: 0.91, green: 0.604, blue: 0.408)
}

private struct WorkshopGlassSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat
    let material: Material
    let emphasized: Bool

    func body(content: Content) -> some View {
        content
            .background(material)
            .background(
                Color.white.opacity(emphasized ? 0.055 : 0.025)
            )
            .clipShape(
                RoundedRectangle(
                    cornerRadius: cornerRadius,
                    style: .continuous
                )
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: cornerRadius,
                    style: .continuous
                )
                .stroke(
                    Color.white.opacity(emphasized ? 0.16 : 0.09),
                    lineWidth: 0.75
                )
            }
    }
}

extension View {
    func workshopGlass(
        cornerRadius: CGFloat = 16,
        material: Material = .ultraThinMaterial,
        emphasized: Bool = false
    ) -> some View {
        modifier(
            WorkshopGlassSurfaceModifier(
                cornerRadius: cornerRadius,
                material: material,
                emphasized: emphasized
            )
        )
    }
}
