import SwiftUI

extension View {
    /// Liquid Glass where macOS has it, a blurred material elsewhere.
    @ViewBuilder func floatingGlass(cornerRadius: Double) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(0.1)))
                .shadow(color: .black.opacity(0.2), radius: 10, y: 3)
        }
    }
}
