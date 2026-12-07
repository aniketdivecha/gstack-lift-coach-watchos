import SwiftUI

extension Color {
    static let wcBackground = Color(red: 0, green: 0, blue: 0)
    static let wcSurface = Color(red: 0x11 / 255.0, green: 0x11 / 255.0, blue: 0x11 / 255.0)
    static let wcSurfaceRaised = Color(red: 0x1c / 255.0, green: 0x1c / 255.0, blue: 0x1c / 255.0)
    static let wcStroke = Color(red: 0x33 / 255.0, green: 0x33 / 255.0, blue: 0x33 / 255.0)
    static let wcTextPrimary = Color(red: 1, green: 1, blue: 1)
    static let wcTextSecondary = Color(red: 0xaa / 255.0, green: 0xaa / 255.0, blue: 0xaa / 255.0)
    static let wcTextTertiary = Color(red: 0x88 / 255.0, green: 0x88 / 255.0, blue: 0x88 / 255.0)
    static let wcTextMuted = Color(red: 0x66 / 255.0, green: 0x66 / 255.0, blue: 0x66 / 255.0)
    static let wcActionGreen = Color(red: 0x30 / 255.0, green: 0xd1 / 255.0, blue: 0x58 / 255.0)
    static let wcActionBlue = Color(red: 0x0a / 255.0, green: 0x84 / 255.0, blue: 0xff / 255.0)
    static let wcAlertPink = Color(red: 0xff / 255.0, green: 0x37 / 255.0, blue: 0x5f / 255.0)
    static let wcCalibrationOrange = Color(red: 0xff / 255.0, green: 0x9f / 255.0, blue: 0x0a / 255.0)
    static let wcAchievementGold = Color(red: 0xff / 255.0, green: 0xd6 / 255.0, blue: 0x0a / 255.0)
}

extension ShapeStyle where Self == Color {
    static var wcBackground: Color { .wcBackground }
    static var wcSurface: Color { .wcSurface }
    static var wcSurfaceRaised: Color { .wcSurfaceRaised }
    static var wcStroke: Color { .wcStroke }
    static var wcTextPrimary: Color { .wcTextPrimary }
    static var wcTextSecondary: Color { .wcTextSecondary }
    static var wcTextTertiary: Color { .wcTextTertiary }
    static var wcTextMuted: Color { .wcTextMuted }
    static var wcActionGreen: Color { .wcActionGreen }
    static var wcActionBlue: Color { .wcActionBlue }
    static var wcAlertPink: Color { .wcAlertPink }
    static var wcCalibrationOrange: Color { .wcCalibrationOrange }
    static var wcAchievementGold: Color { .wcAchievementGold }
}

enum WCTypography {
    static func hero(_ size: CGFloat = 64) -> Font {
        .system(size: size, weight: .bold)
    }

    static let title = Font.system(size: 22, weight: .semibold)
    static let rowLabel = Font.system(size: 17, weight: .semibold)
    static let body = Font.system(size: 15, weight: .regular)
    static let caption = Font.system(size: 12, weight: .semibold)
}

enum WCSpace {
    static let unit: CGFloat = 4
    static let screenPadding: CGFloat = 20
    static let rowGap: CGFloat = 8
    static let rowRadius: CGFloat = 14
    static let minHitTarget: CGFloat = 44
}

struct WCSectionHeader: View {
    let text: String

    var body: some View {
        Text(text)
            .font(WCTypography.caption)
            .tracking(0.08 * 12)
            .textCase(.uppercase)
            .foregroundStyle(.wcTextMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    func wcCard() -> some View {
        self
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.wcSurface, in: RoundedRectangle(cornerRadius: WCSpace.rowRadius))
            .overlay(
                RoundedRectangle(cornerRadius: WCSpace.rowRadius)
                    .strokeBorder(.wcStroke, lineWidth: 1)
            )
    }
}

struct WCPrimaryCTA: ButtonStyle {
    var tint: Color = .wcActionGreen
    var labelColor: Color = .black

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(WCTypography.rowLabel)
            .foregroundStyle(labelColor)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(tint, in: RoundedRectangle(cornerRadius: WCSpace.rowRadius))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
