import SwiftUI

/// Clean, crisp iLovePDF-inspired design tokens adapted natively for iOS & iPadOS Light/Dark modes.
enum OmniTheme {
    /// Signature iLovePDF red used for primary CTAs, brand accent, and Organize PDF icons.
    static let brandRed = Color(red: 229 / 255, green: 50 / 255, blue: 45 / 255)
    static let brandRedDark = Color(red: 201 / 255, green: 39 / 255, blue: 34 / 255)

    // Category-coded icon colors
    static let green = Color(red: 46 / 255, green: 158 / 255, blue: 71 / 255)
    static let blue = Color(red: 43 / 255, green: 125 / 255, blue: 233 / 255)
    static let orange = Color(red: 245 / 255, green: 158 / 255, blue: 11 / 255)
    static let coral = Color(red: 234 / 255, green: 88 / 255, blue: 12 / 255)
    static let teal = Color(red: 13 / 255, green: 148 / 255, blue: 136 / 255)
    static let purple = Color(red: 124 / 255, green: 58 / 255, blue: 237 / 255)
    static let indigo = Color(red: 79 / 255, green: 70 / 255, blue: 229 / 255)
    static let slate = Color(red: 51 / 255, green: 65 / 255, blue: 85 / 255)

    // Adaptive system surfaces (clean white cards on subtle grouped canvas in light mode, native dark in dark mode)
    static let canvasBackground = Color(uiColor: .systemGroupedBackground)
    static let cardSurface = Color(uiColor: .secondarySystemGroupedBackground)
    static let subtleBorder = Color(uiColor: .separator).opacity(0.45)

    static let cornerRadiusCard: CGFloat = 16
    static let cornerRadiusButton: CGFloat = 14
}

struct PrimaryRedButtonStyle: ButtonStyle {
    var isDisabled: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .default, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .padding(.horizontal, 20)
            .background(
                RoundedRectangle(cornerRadius: OmniTheme.cornerRadiusButton, style: .continuous)
                    .fill(isDisabled ? Color.gray.opacity(0.45) : (configuration.isPressed ? OmniTheme.brandRedDark : OmniTheme.brandRed))
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
