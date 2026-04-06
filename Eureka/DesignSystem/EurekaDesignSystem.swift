//
//  EurekaDesignSystem.swift
//  Eureka
//
//  Design tokens: `02Alias.mode1` from Figma variables export (`tokens.json`) — last synced 2026-03-31.
//  Colors, spacing (through xl), radii, strokes, and core typography match that alias collection.
//

import SwiftUI
import UIKit

enum EurekaColor {
    // MARK: - Alias neutrals
    static let neutral100 = Color(hex: "#fcfcfc")
    static let neutral200 = Color(hex: "#ececec")
    static let neutral300 = Color(hex: "#d9d9d9")
    static let neutral400 = Color(hex: "#a9a9a9")
    static let neutral500 = Color(hex: "#575757")
    /// Primary brand ink (pure black).
    static let neutral600 = Color(hex: "#000000")

    // MARK: - Alias primary
    static let primary100 = Color(hex: "#d6d3f9")
    static let primary200 = Color(hex: "#ada7f3")
    static let primary300 = Color(hex: "#847bee")
    static let primary400 = Color(hex: "#5b4fe8")
    static let primary500 = Color(hex: "#443bae")
    static let primary600 = Color(hex: "#2e2874")

    // MARK: - Status colors
    static let success100 = Color(hex: "#caefe3")
    static let success200 = Color(hex: "#96dec7")
    static let success300 = Color(hex: "#62cdab")
    static let success400 = Color(hex: "#2dbd8f")
    static let success500 = Color(hex: "#228e6b")
    static let success600 = Color(hex: "#175f48")

    static let warning100 = Color(hex: "#fde9c8")
    static let warning200 = Color(hex: "#fad391")
    static let warning300 = Color(hex: "#f7bc5a")
    static let warning400 = Color(hex: "#f5a623")
    static let warning500 = Color(hex: "#b87d1a")
    static let warning600 = Color(hex: "#7b5312")

    static let error100 = Color(hex: "#f9d1ce")
    static let error200 = Color(hex: "#f3a39c")
    static let error300 = Color(hex: "#ee766b")
    static let error400 = Color(hex: "#e8483a")
    static let error500 = Color(hex: "#ae362c")
    static let error600 = Color(hex: "#74241d")

    static let info100 = Color(hex: "#d2e7f2")
    static let info200 = Color(hex: "#a4cfe5")
    static let info300 = Color(hex: "#77b6d9")
    static let info400 = Color(hex: "#4a9ecc")
    static let info500 = Color(hex: "#387799")
    static let info600 = Color(hex: "#254f66")
}

enum EurekaSemanticColor {
    // MARK: - Surfaces
    static let background = EurekaColor.neutral100
    static let surface = EurekaColor.neutral200
    static let surfaceElevated = Color.white

    // MARK: - Text
    static let textPrimary = EurekaColor.neutral600
    static let textSecondary = EurekaColor.neutral500
    static let textMuted = EurekaColor.neutral400
    static let textInverse = Color.white

    // MARK: - Borders
    static let borderSubtle = EurekaColor.neutral300
    static let borderStrong = EurekaColor.neutral400

    // MARK: - Actions
    static let actionPrimary = EurekaColor.primary400
    static let actionPrimaryPressed = EurekaColor.primary500
    static let actionPrimaryDisabled = EurekaColor.primary200

    // MARK: - Feedback
    static let success = EurekaColor.success400
    static let warning = EurekaColor.warning400
    static let error = EurekaColor.error400
    static let info = EurekaColor.info400
}

enum EurekaSpacing {
    static let none: CGFloat = 0
    /// Figma `01Brand` `scale2002`.
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 16
    static let lg: CGFloat = 32
    static let xl: CGFloat = 40
    /// Figma `02Alias` `spacingXxl` (44) — minimum touch target; see `EurekaSize.touchTarget`.
    static let xxl: CGFloat = 44
    /// Extra padding below the status bar for app chrome and full-screen overlays (in addition to `safeAreaInsets.top`). Same as `sm`.
    static let screenHeaderTopInset: CGFloat = sm
    /// Full-screen synthesis result: padding above home indicator (in addition to `safeAreaInsets.bottom`). Same value as `xl` / `01Brand` `scale120040`.
    static let synthesisResultBottom: CGFloat = 40
}

enum EurekaRadius {
    static let none: CGFloat = 0
    static let sm: CGFloat = 8
    static let md: CGFloat = 16
    static let lg: CGFloat = 32
    static let round: CGFloat = 1000
}

enum EurekaStrokeWidth {
    static let none: CGFloat = 0
    static let xs: CGFloat = 0.5
    static let sm: CGFloat = 1
    static let md: CGFloat = 2
    static let lg: CGFloat = 4
}

enum EurekaSize {
    static let iconSm: CGFloat = 14
    /// Figma `01Brand` `scale60016`.
    static let iconMd: CGFloat = 16
    /// Figma `01Brand` `scale80024`.
    static let iconLg: CGFloat = 24
    /// Figma `02Alias` `spacingXxl` via `EurekaSpacing.xxl`.
    static let touchTarget: CGFloat = EurekaSpacing.xxl
    static let controlHeight: CGFloat = 40
    /// Figma `01Brand` `scale170060`.
    static let sliderHeight: CGFloat = 60
    /// Figma slide control: minimum white fill width (386 outer, 2pt inset → 382 inner track).
    static let slideActionMinFillWidth: CGFloat = 91
    /// Design reference outer width (actual control uses parent layout width).
    static let slideActionDesignOuterWidth: CGFloat = 386
}

enum EurekaShadow {
    static let sliderThumb = ShadowSpec(color: .black.opacity(0.25), radius: 4, x: 0, y: 4)
}

struct ShadowSpec {
    let color: Color
    let radius: CGFloat
    let x: CGFloat
    let y: CGFloat
}

private enum EurekaFontFamily {
    static let breeSerif = "Bree Serif"
    static let raleway = "Raleway"
}

enum EurekaTypography {
    static let title = TypographyStyle(family: EurekaFontFamily.breeSerif, size: 48, weight: .regular, lineHeight: 48)
    static let header01 = TypographyStyle(family: EurekaFontFamily.breeSerif, size: 32, weight: .regular, lineHeight: 40)
    static let header02 = TypographyStyle(family: EurekaFontFamily.breeSerif, size: 20, weight: .regular, lineHeight: 28)
    static let body = TypographyStyle(family: EurekaFontFamily.raleway, size: 16, weight: .regular, lineHeight: 24)
    /// Figma Text - Header 03 (`font/font-style/header-three`) — Bree Serif at body scale (same size, weight, and line height as `body`).
    static let header03 = TypographyStyle(family: EurekaFontFamily.breeSerif, size: 16, weight: .regular, lineHeight: 24)
    /// App extension (Raleway Medium) — alias lists Body Regular / Semibold only.
    static let bodyMedium = TypographyStyle(family: EurekaFontFamily.raleway, size: 16, weight: .medium, lineHeight: 24)
    static let bodySemibold = TypographyStyle(family: EurekaFontFamily.raleway, size: 16, weight: .semibold, lineHeight: 24)
    /// App extension — not in Figma `02Alias` text styles.
    static let bodyLead = TypographyStyle(family: EurekaFontFamily.raleway, size: 20, weight: .semibold, lineHeight: 28)
    static let label = TypographyStyle(family: EurekaFontFamily.raleway, size: 12, weight: .regular, lineHeight: 16)
    static let labelSemibold = TypographyStyle(family: EurekaFontFamily.raleway, size: 12, weight: .semibold, lineHeight: 16)
}

enum EurekaComponentColor {
    enum Button {
        static let backgroundDefault = EurekaColor.neutral600
        static let backgroundPressed = EurekaColor.neutral400
        /// Figma Button disabled fill (`neutral400`).
        static let backgroundDisabled = EurekaColor.neutral400
        static let textDefault = EurekaColor.neutral100
        /// Figma disabled label (`neutral500`).
        static let textDisabled = EurekaColor.neutral500
        /// Figma disabled outline (`neutral500`, 1pt).
        static let borderDisabled = EurekaColor.neutral500
        /// Secondary / outlined default (Figma `Type=Secondary`).
        static let secondaryBackground = EurekaColor.neutral100
        static let secondaryBorder = EurekaColor.neutral600
        static let secondaryText = EurekaColor.neutral600
    }

    enum IconButton {
        /// Default icon (Figma: medium gray stroke).
        static let iconDefault = EurekaColor.neutral600
        /// Explicit “pressed” variant / finger-down (Figma: near-black icon).
        static let iconPressed = Color.black
        /// Interactive highlight while the user is pressing (same as Figma pressed frame).
        static let iconInteractivePressed = Color.black
        static let iconDisabled = EurekaColor.neutral300
    }

    enum SearchField {
        static let backgroundDefault = EurekaColor.neutral100
        static let backgroundFocused = EurekaColor.neutral100
        static let backgroundFilled = EurekaColor.neutral100
        static let backgroundError = EurekaColor.error100
        static let backgroundDisabled = EurekaColor.neutral400

        static let borderDefault = EurekaColor.neutral600
        static let borderFocused = EurekaColor.neutral600
        static let borderFilled = EurekaColor.neutral600
        static let borderError = EurekaColor.error600
        static let borderDisabled = EurekaColor.neutral500

        static let textDefault = EurekaColor.neutral500
        static let textFocused = EurekaColor.primary400
        static let textFilled = EurekaColor.neutral600
        static let textError = EurekaColor.error400
        static let textDisabled = EurekaColor.neutral500
    }

    enum ListRow {
        static let backgroundDefault = EurekaColor.neutral100
        static let backgroundPressed = EurekaColor.neutral200
        static let border = EurekaColor.neutral300
        static let title = EurekaColor.neutral600
        static let meta = EurekaColor.neutral500
    }

    enum SlideAction {
        static let trackBackground = EurekaColor.neutral600
        static let trackBorder = EurekaColor.neutral300
        static let label = EurekaColor.neutral100
        static let thumbBackground = EurekaColor.neutral100
        static let thumbIcon = EurekaColor.neutral600
    }
}

struct TypographyStyle {
    let family: String
    let size: CGFloat
    let weight: Font.Weight
    let lineHeight: CGFloat

    /// OpenType `wght` axis (used for variable Raleway).
    private static let weightAxisTag = 2_003_265_652

    var font: Font {
        if family == EurekaFontFamily.breeSerif {
            if let ui = Self.firstUIFont(inFamilyNamed: EurekaFontFamily.breeSerif, size: size)
                ?? UIFont(name: "BreeSerif-Regular", size: size) {
                return Font(ui)
            }
        } else if family == EurekaFontFamily.raleway {
            let wght = Self.openTypeWeight(from: weight)
            let variation: [Int: CGFloat] = [Self.weightAxisTag: wght]
            let attrs: [UIFontDescriptor.AttributeName: Any] = [
                .family: EurekaFontFamily.raleway,
                UIFontDescriptor.AttributeName(rawValue: "NSCTFontVariationAttribute"): variation
            ]
            let desc = UIFontDescriptor(fontAttributes: attrs)
            return Font(UIFont(descriptor: desc, size: size))
        }
        return .system(size: size, weight: weight)
    }

    /// Picks the first concrete face registered for a family (handles different PostScript names from font vendors).
    private static func firstUIFont(inFamilyNamed family: String, size: CGFloat) -> UIFont? {
        UIFont.fontNames(forFamilyName: family)
            .sorted()
            .compactMap { UIFont(name: $0, size: size) }
            .first
    }

    var lineSpacing: CGFloat {
        max(0, lineHeight - size)
    }

    private static func openTypeWeight(from w: Font.Weight) -> CGFloat {
        switch w {
        case .ultraLight: return 100
        case .thin: return 200
        case .light: return 300
        case .regular: return 400
        case .medium: return 500
        case .semibold: return 600
        case .bold: return 700
        case .heavy: return 800
        case .black: return 900
        default: return 400
        }
    }
}

extension EurekaTypography {
    /// Registers Bree Serif for standard and large navigation titles (call once at launch).
    /// Uses opaque **neutral100** for bar and status-edge fill so it matches app surfaces; scrims and interactive tints still layer on top in SwiftUI.
    static func configureNavigationBarAppearance() {
        let breeInline = UIFont(name: "BreeSerif-Regular", size: 17) ?? .systemFont(ofSize: 17, weight: .semibold)
        let breeLarge = UIFont(name: "BreeSerif-Regular", size: 32) ?? .systemFont(ofSize: 32, weight: .bold)
        let surface = UIColor(EurekaSemanticColor.background)

        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = surface
        appearance.shadowColor = nil
        appearance.shadowImage = UIImage()
        appearance.titleTextAttributes = [.font: breeInline]
        appearance.largeTitleTextAttributes = [.font: breeLarge]

        let nav = UINavigationBar.appearance()
        nav.standardAppearance = appearance
        nav.scrollEdgeAppearance = appearance
        nav.compactAppearance = appearance
        nav.compactScrollEdgeAppearance = appearance

        let toolbarAppearance = UIToolbarAppearance()
        toolbarAppearance.configureWithOpaqueBackground()
        toolbarAppearance.backgroundColor = surface
        let toolbar = UIToolbar.appearance()
        toolbar.standardAppearance = toolbarAppearance
        toolbar.scrollEdgeAppearance = toolbarAppearance
    }
}

private struct EurekaTextModifier: ViewModifier {
    let style: TypographyStyle
    let color: Color

    func body(content: Content) -> some View {
        content
            .font(style.font)
            .lineSpacing(style.lineSpacing)
            .foregroundStyle(color)
    }
}

extension View {
    func eurekaText(_ style: TypographyStyle, color: Color = EurekaSemanticColor.textPrimary) -> some View {
        modifier(EurekaTextModifier(style: style, color: color))
    }

    /// Subtle lift for placeholder / list copy (Figma ~0.25pt vertical text shadow).
    func eurekaTextShadow() -> some View {
        shadow(color: Color.black.opacity(0.08), radius: 0, x: 0, y: 0.5)
    }
}

extension Color {
    init(hex: String) {
        let sanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        let scanner = Scanner(string: sanitized)
        var rgbValue: UInt64 = 0
        scanner.scanHexInt64(&rgbValue)

        let red = Double((rgbValue >> 16) & 0xFF) / 255.0
        let green = Double((rgbValue >> 8) & 0xFF) / 255.0
        let blue = Double(rgbValue & 0xFF) / 255.0

        self.init(red: red, green: green, blue: blue)
    }
}

