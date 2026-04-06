//
//  EurekaIconCatalog.swift
//  Eureka
//
//  Asset names mirror imagesets under Assets.xcassets (exported from Eureka/Icons).

import SwiftUI

/// Visual state for catalog SVGs that ship Default / Pressed / Disabled variants.
enum EurekaIconAssetState: Equatable {
    case `default`
    case pressed
    case disabled

    static func resolve(
        external: EurekaIconButton.State,
        fingerDown: Bool
    ) -> EurekaIconAssetState {
        switch external {
        case .disabled: return .disabled
        case .pressed: return .pressed
        case .default: return fingerDown ? .pressed : .default
        }
    }

    var catalogSuffix: String {
        switch self {
        case .default: return "Default"
        case .pressed: return "Pressed"
        case .disabled: return "Disabled"
        }
    }
}

/// 24×24-style toolbar icons (md).
///
/// **Arrows** = navigation (move between surfaces / pages). **Chevrons** = disclosure / dropdown only
/// (expand–collapse), not for horizontal navigation between screens.
enum EurekaMdToolbarIconKind: Hashable {
    case menu
    /// Dismiss trailing overlay or move forward (e.g. close ideas drawer).
    case arrowRight
    case arrowLeft
    /// Disclosure / dropdown affordance only.
    case chevronDown
    case cancel

    func assetName(state: EurekaIconAssetState) -> String {
        let base: String
        switch self {
        case .menu: base = "EurekaIconMenu"
        case .arrowRight: base = "EurekaIconArrowRight"
        case .arrowLeft: base = "EurekaIconArrowLeft"
        case .chevronDown: base = "EurekaIconChevronDown"
        case .cancel: base = "EurekaIconCancel"
        }
        return "\(base)\(state.catalogSuffix)"
    }
}

/// 14×14-style row / field icons (sm).
enum EurekaSmDecorativeIconKind: Hashable {
    case search
    case calendar

    func assetName(state: EurekaIconAssetState) -> String {
        let base: String
        switch self {
        case .search: base = "EurekaIconSearch"
        case .calendar: base = "EurekaIconCalendar"
        }
        return "\(base)\(state.catalogSuffix)Sm"
    }
}

/// Vector image from the asset catalog.
/// - `templateTint: nil` — `original` rendering (designer colors from SVG).
/// - `templateTint` set — template mode so the icon matches semantic `Color` (e.g. label text).
struct EurekaCatalogIconImage: View {
    let assetName: String
    var length: CGFloat = EurekaSize.iconLg
    var templateTint: Color? = nil

    var body: some View {
        Group {
            if let templateTint {
                Image(assetName)
                    .resizable()
                    .renderingMode(.template)
                    .foregroundStyle(templateTint)
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(assetName)
                    .resizable()
                    .renderingMode(.original)
                    .aspectRatio(contentMode: .fit)
            }
        }
        .frame(width: length, height: length)
    }
}
