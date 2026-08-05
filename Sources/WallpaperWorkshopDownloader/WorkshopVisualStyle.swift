import SwiftUI

enum WorkshopVisualStyle {
    static let canvas = Color(red: 0.035, green: 0.045, blue: 0.065)
    static let secondaryText = Color.white.opacity(0.62)
    static let tertiaryText = Color.white.opacity(0.38)
    static let hairline = Color.white.opacity(0.1)
    static let accent = Color(red: 0.42, green: 0.76, blue: 1)
    static let mature = Color(red: 1, green: 0.55, blue: 0.28)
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
