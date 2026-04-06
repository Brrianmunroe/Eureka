//
//  EurekaComponents.swift
//  Eureka
//

import SwiftUI
import UIKit

// MARK: - SF Symbols (compact toolbar-style)

private enum EurekaToolbarButtonPressedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Set by ``EurekaPressForwardingButtonStyle`` for nested views (e.g. transcript chevron tint).
    var eurekaToolbarButtonPressed: Bool {
        get { self[EurekaToolbarButtonPressedKey.self] }
        set { self[EurekaToolbarButtonPressedKey.self] = newValue }
    }
}

/// Forwards `ButtonStyle` `isPressed` to ``EnvironmentValues/eurekaToolbarButtonPressed``.
struct EurekaPressForwardingButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.eurekaToolbarButtonPressed, configuration.isPressed)
    }
}

/// Shared size for SF toolbar glyphs (cancel, disclosure chevrons, etc.).
struct EurekaSFToolbarSymbolImage: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .font(.body.weight(.medium))
            .imageScale(.small)
    }
}

private func eurekaSFToolbarForeground(
    externalState: EurekaIconButton.State,
    fingerDown: Bool
) -> Color {
    switch externalState {
    case .disabled:
        return EurekaColor.neutral300
    case .pressed:
        return EurekaColor.neutral400
    case .default:
        return fingerDown ? EurekaColor.neutral400 : EurekaSemanticColor.textPrimary
    }
}

struct EurekaLoaderIcon: View {
    var tint: Color = EurekaColor.neutral100

    var body: some View {
        ProgressView()
            .progressViewStyle(.circular)
            .tint(tint)
            .frame(width: EurekaSize.iconMd, height: EurekaSize.iconMd)
    }
}

struct EurekaButton: View {
    enum State {
        case `default`
        case pressed
        case disabled
        case loading
    }

    enum Style {
        case primary
        case secondary
    }

    let title: String
    var style: Style = .primary
    var state: State = .default
    var action: () -> Void

    private var isInteractive: Bool {
        state != .disabled && state != .loading
    }

    private var backgroundColor: Color {
        switch (style, state) {
        case (.primary, .default), (.primary, .loading):
            return EurekaComponentColor.Button.backgroundDefault
        case (.primary, .pressed):
            return EurekaComponentColor.Button.backgroundPressed
        case (.primary, .disabled):
            return EurekaComponentColor.Button.backgroundDisabled
        case (.secondary, .default), (.secondary, .loading):
            return EurekaComponentColor.Button.secondaryBackground
        case (.secondary, .pressed):
            return EurekaComponentColor.Button.backgroundPressed
        case (.secondary, .disabled):
            return EurekaComponentColor.Button.backgroundDisabled
        }
    }

    private var textColor: Color {
        if state == .disabled {
            return EurekaComponentColor.Button.textDisabled
        }
        switch (style, state) {
        case (.secondary, .default), (.secondary, .loading):
            return EurekaComponentColor.Button.secondaryText
        case (.secondary, .pressed):
            return EurekaComponentColor.Button.textDefault
        default:
            return EurekaComponentColor.Button.textDefault
        }
    }

    private var loaderTint: Color {
        style == .primary ? EurekaColor.neutral100 : EurekaComponentColor.Button.secondaryText
    }

    /// Figma: 1pt outline on disabled (both types) and on secondary default/loading.
    private var borderWidth: CGFloat {
        switch style {
        case .primary:
            return state == .disabled ? EurekaStrokeWidth.sm : EurekaStrokeWidth.none
        case .secondary:
            switch state {
            case .pressed: return EurekaStrokeWidth.none
            case .default, .loading, .disabled: return EurekaStrokeWidth.sm
            }
        }
    }

    private var borderColor: Color {
        switch state {
        case .disabled:
            return EurekaComponentColor.Button.borderDisabled
        default:
            return EurekaComponentColor.Button.secondaryBorder
        }
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                if state == .loading {
                    EurekaLoaderIcon(tint: loaderTint)
                } else {
                    Text(title)
                        .eurekaText(EurekaTypography.body, color: textColor)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: EurekaSpacing.xxl)
            .padding(.horizontal, EurekaSpacing.lg)
            .background(backgroundColor)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(borderColor, lineWidth: borderWidth)
            )
            .contentShape(Capsule())
        }
        .disabled(!isInteractive)
        .buttonStyle(.plain)
    }
}

struct EurekaIconButton: View {
    enum State {
        case `default`
        case pressed
        case disabled
    }

    let icon: EurekaMdToolbarIconKind
    let accessibilityLabel: String
    var state: State = .default
    /// Align the 24×24 glyph inside the 44×44 touch target (e.g. `.leading` for 16pt screen padding).
    var iconFrameAlignment: Alignment = .center
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Color.clear
                .frame(width: EurekaSize.touchTarget, height: EurekaSize.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(
            EurekaMdAssetIconButtonStyle(
                icon: icon,
                externalState: state,
                iconFrameAlignment: iconFrameAlignment
            )
        )
        .disabled(state == .disabled)
        .accessibilityLabel(accessibilityLabel)
    }
}

private struct EurekaMdAssetIconButtonStyle: ButtonStyle {
    var icon: EurekaMdToolbarIconKind
    var externalState: EurekaIconButton.State
    var iconFrameAlignment: Alignment

    func makeBody(configuration: Configuration) -> some View {
        ZStack {
            configuration.label
            EurekaCatalogIconImage(
                assetName: icon.assetName(
                    state: EurekaIconAssetState.resolve(
                        external: externalState,
                        fingerDown: configuration.isPressed
                    )
                ),
                length: EurekaSize.iconLg
            )
            .frame(width: EurekaSize.iconLg, height: EurekaSize.iconLg)
            .frame(
                width: EurekaSize.touchTarget,
                height: EurekaSize.touchTarget,
                alignment: iconFrameAlignment
            )
        }
    }
}

struct EurekaCancelIconButton: View {
    let accessibilityLabel: String
    var state: EurekaIconButton.State = .default
    var iconFrameAlignment: Alignment = .center
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Color.clear
                .frame(width: EurekaSize.touchTarget, height: EurekaSize.touchTarget)
        }
        .buttonStyle(
            EurekaCancelIconButtonStyle(externalState: state, iconFrameAlignment: iconFrameAlignment)
        )
        .disabled(state == .disabled)
        .accessibilityLabel(accessibilityLabel)
    }
}

private struct EurekaCancelIconButtonStyle: ButtonStyle {
    var externalState: EurekaIconButton.State
    var iconFrameAlignment: Alignment

    func makeBody(configuration: Configuration) -> some View {
        let fg = eurekaSFToolbarForeground(
            externalState: externalState,
            fingerDown: configuration.isPressed
        )
        return ZStack {
            configuration.label
            EurekaSFToolbarSymbolImage(systemName: "xmark")
                .foregroundStyle(fg)
                .frame(width: EurekaSize.iconLg, height: EurekaSize.iconLg)
                .frame(
                    width: EurekaSize.touchTarget,
                    height: EurekaSize.touchTarget,
                    alignment: iconFrameAlignment
                )
        }
    }
}

struct EurekaSearchField: View {
    enum State {
        case `default`
        case focused
        case filled
        case error
        case disabled
    }

    @Binding var text: String
    var placeholder: String = "Search"
    var stateOverride: State?
    var isEnabled: Bool = true
    var onSubmit: (() -> Void)?

    @FocusState private var isFocused: Bool

    private var state: State {
        if !isEnabled { return .disabled }
        if let stateOverride { return stateOverride }
        if isFocused { return .focused }
        return text.isEmpty ? .default : .filled
    }

    private var backgroundColor: Color {
        switch state {
        case .default: return EurekaComponentColor.SearchField.backgroundDefault
        case .focused: return EurekaComponentColor.SearchField.backgroundFocused
        case .filled: return EurekaComponentColor.SearchField.backgroundFilled
        case .error: return EurekaComponentColor.SearchField.backgroundError
        case .disabled: return EurekaComponentColor.SearchField.backgroundDisabled
        }
    }

    private var borderColor: Color {
        switch state {
        case .default: return EurekaComponentColor.SearchField.borderDefault
        case .focused: return EurekaComponentColor.SearchField.borderFocused
        case .filled: return EurekaComponentColor.SearchField.borderFilled
        case .error: return EurekaComponentColor.SearchField.borderError
        case .disabled: return EurekaComponentColor.SearchField.borderDisabled
        }
    }

    private var foregroundColor: Color {
        switch state {
        case .default: return EurekaComponentColor.SearchField.textDefault
        case .focused: return EurekaComponentColor.SearchField.textFilled
        case .filled: return EurekaComponentColor.SearchField.textFilled
        case .error: return EurekaComponentColor.SearchField.textError
        case .disabled: return EurekaComponentColor.SearchField.textDisabled
        }
    }

    private var searchIconAssetState: EurekaIconAssetState {
        switch state {
        case .disabled: return .disabled
        case .focused: return .pressed
        case .default, .filled, .error: return .default
        }
    }

    /// Same semantic color as the visible placeholder or typed text.
    private var searchIconTintColor: Color {
        if !isEnabled { return EurekaComponentColor.SearchField.textDisabled }
        if text.isEmpty {
            return isFocused ? foregroundColor : placeholderColor
        }
        return foregroundColor
    }

    private var placeholderColor: Color {
        switch state {
        case .default: return EurekaComponentColor.SearchField.textDefault
        case .focused: return EurekaComponentColor.SearchField.textFocused
        case .filled: return Color.clear
        case .error: return EurekaComponentColor.SearchField.textError
        case .disabled: return EurekaComponentColor.SearchField.textDisabled
        }
    }

    /// Idle, empty search: icon + label centered in the pill. Error / focused / filled: leading.
    private var showsCenteredIdleLayout: Bool {
        switch state {
        case .default: return text.isEmpty && !isFocused
        case .disabled: return text.isEmpty
        case .focused, .filled, .error: return false
        }
    }

    /// Custom placeholder only when not typing; hidden while focused and empty so the caret shows alone (tint primary).
    private var showsPlaceholderLabel: Bool {
        guard text.isEmpty else { return false }
        if state == .disabled { return true }
        return !isFocused
    }

    @ViewBuilder
    private var fieldRow: some View {
        HStack(alignment: .center, spacing: EurekaSpacing.xs) {
            EurekaCatalogIconImage(
                assetName: EurekaSmDecorativeIconKind.search.assetName(state: searchIconAssetState),
                length: EurekaSize.iconSm,
                templateTint: searchIconTintColor
            )
            .contentShape(Rectangle())
            .onTapGesture {
                guard isEnabled else { return }
                isFocused = true
            }

            ZStack(alignment: .leading) {
                if showsPlaceholderLabel {
                    Text(placeholder)
                        .font(EurekaTypography.body.font)
                        .lineSpacing(EurekaTypography.body.lineSpacing)
                        .foregroundStyle(placeholderColor)
                        .eurekaTextShadow()
                        .allowsHitTesting(false)
                }
                TextField("", text: $text, prompt: nil)
                    .focused($isFocused)
                    .submitLabel(.search)
                    .disabled(!isEnabled)
                    .font(EurekaTypography.body.font)
                    .lineSpacing(EurekaTypography.body.lineSpacing)
                    .foregroundStyle(foregroundColor)
                    .tint(EurekaColor.primary400)
                    .frame(maxWidth: .infinity, minHeight: EurekaTypography.body.lineHeight, alignment: .leading)
                    .contentShape(Rectangle())
                    .onSubmit {
                        onSubmit?()
                    }
            }
            .frame(minHeight: EurekaTypography.body.lineHeight)
            .frame(maxWidth: showsCenteredIdleLayout ? 260 : .infinity, alignment: .leading)
        }
    }

    private var showsCancelButton: Bool {
        isEnabled && (isFocused || !text.isEmpty)
    }

    var body: some View {
        HStack(spacing: EurekaSpacing.none) {
            if showsCenteredIdleLayout {
                Spacer(minLength: 0)
            }
            fieldRow
                .fixedSize(horizontal: showsCenteredIdleLayout, vertical: false)
                .frame(maxWidth: showsCenteredIdleLayout ? nil : .infinity, alignment: .leading)
            if showsCancelButton {
                Button {
                    text = ""
                    isFocused = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: EurekaSize.iconSm, weight: .medium))
                        .foregroundStyle(EurekaColor.neutral400)
                        .frame(width: EurekaSpacing.lg, height: EurekaSpacing.xxl)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
            if showsCenteredIdleLayout {
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, EurekaSpacing.md)
        .padding(.vertical, EurekaSpacing.sm)
        .frame(height: EurekaSpacing.xxl, alignment: .center)
        .background {
            Capsule()
                .fill(backgroundColor)
        }
        .overlay {
            Capsule()
                .strokeBorder(borderColor, lineWidth: EurekaStrokeWidth.sm)
        }
        .contentShape(Capsule())
        .onTapGesture {
            guard isEnabled else { return }
            isFocused = true
        }
    }
}

/// Label stack shared by ``EurekaListRow`` and the Add-to-Ideas flight so typography matches the list.
struct EurekaListRowLabelContent: View {
    let title: String
    let dateText: String
    var summary: String = ""

    private var trimmedSummary: String {
        summary.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: EurekaSpacing.sm) {
            Text(title)
                .eurekaText(EurekaTypography.header03, color: EurekaComponentColor.ListRow.title)
                .eurekaTextShadow()
                .lineLimit(1)

            if !trimmedSummary.isEmpty {
                Text(trimmedSummary)
                    .eurekaText(EurekaTypography.label, color: EurekaComponentColor.ListRow.meta)
                    .eurekaTextShadow()
                    .lineLimit(1)
            }

            HStack(spacing: EurekaSpacing.xs) {
                EurekaCatalogIconImage(
                    assetName: EurekaSmDecorativeIconKind.calendar.assetName(state: .default),
                    length: EurekaSize.iconSm,
                    templateTint: EurekaComponentColor.ListRow.meta
                )
                Text(dateText)
                    .eurekaText(EurekaTypography.label, color: EurekaComponentColor.ListRow.meta)
                    .eurekaTextShadow()
            }
        }
    }
}

/// List row padding, background, and bottom hairline (matches ``EurekaListRow`` chrome).
struct EurekaListRowChrome: ViewModifier {
    var isPressed: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, EurekaSpacing.md)
            .padding(.vertical, EurekaSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isPressed ? EurekaComponentColor.ListRow.backgroundPressed : EurekaComponentColor.ListRow.backgroundDefault)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(EurekaComponentColor.ListRow.border)
                    .frame(height: EurekaStrokeWidth.xs)
            }
    }
}

struct EurekaListRow: View {
    let title: String
    let dateText: String
    var summary: String = ""
    var isPressed: Bool = false
    /// Opacity of title / summary / date only (chrome stays solid — e.g. library open fade).
    var labelOpacity: CGFloat = 1
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            EurekaListRowLabelContent(title: title, dateText: dateText, summary: summary)
                .opacity(labelOpacity)
                .modifier(EurekaListRowChrome(isPressed: isPressed))
        }
        .buttonStyle(.plain)
    }
}

/// Figma node 128:16515 arrow (viewBox 0 0 16 12); fill matches `thumbIcon` at render time.
/// Keep this vector in code — do not swap for an image-asset arrow (e.g. icon set “Arrow-Right”).
private struct SlideActionArrowShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 16
        let sy = rect.height / 12
        func T(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        var p = Path()
        p.move(to: T(9.32684, 7.9769))
        p.addLine(to: T(1.94309, 7.9769))
        p.addCurve(to: T(0, 6.00003), control1: T(0.869952, 7.9769), control2: T(0, 7.09183))
        p.addCurve(to: T(1.94309, 4.02316), control1: T(0, 4.90825), control2: T(0.869952, 4.02316))
        p.addLine(to: T(9.32684, 4.02316))
        p.addLine(to: T(9.32684, 0.792341))
        p.addCurve(to: T(10.6537, 0.233188), control1: T(9.32684, 0.0878487), control2: T(10.164, -0.264951))
        p.addLine(to: T(15.7723, 5.44089))
        p.addCurve(to: T(15.7723, 6.55917), control1: T(16.0759, 5.7497), control2: T(16.0759, 6.25037))
        p.addLine(to: T(10.6537, 11.7668))
        p.addCurve(to: T(9.32684, 11.2077), control1: T(10.164, 12.265), control2: T(9.32684, 11.9121))
        p.addLine(to: T(9.32684, 7.9769))
        p.closeSubpath()
        return p
    }
}

private struct SlideActionArrowGlyph: View {
    var body: some View {
        SlideActionArrowShape()
            .fill(EurekaComponentColor.SlideAction.thumbIcon)
            .frame(width: 16, height: 12)
    }
}

// MARK: - Error State

/// Red error banner (Figma error surface + border).
struct EurekaErrorBanner: View {
    let message: String

    var body: some View {
        Text(message)
            .eurekaText(EurekaTypography.labelSemibold, color: EurekaColor.error600)
            .multilineTextAlignment(.center)
            .padding(EurekaSpacing.md)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: EurekaRadius.md)
                    .fill(EurekaColor.error100)
                    .overlay(
                        RoundedRectangle(cornerRadius: EurekaRadius.md)
                            .strokeBorder(EurekaColor.error400, lineWidth: EurekaStrokeWidth.sm)
                    )
            )
    }
}

/// Primary + optional secondary actions for error flows.
struct EurekaErrorActionStack: View {
    let primaryTitle: String
    let primaryAction: () -> Void
    var secondaryTitle: String? = nil
    var secondaryAction: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: EurekaSpacing.sm) {
            EurekaButton(title: primaryTitle, style: .primary, action: primaryAction)
            if let title = secondaryTitle, let action = secondaryAction {
                EurekaButton(title: title, style: .secondary, action: action)
            }
        }
    }
}

/// Full-screen error template used across the app for speech, synthesis, save, and delete failures.
/// Layout: error banner (top) → idle orb + transcript card placeholder (center) → two action buttons (bottom).
struct EurekaOrbErrorView: View {
    let message: String
    let primaryTitle: String
    let primaryAction: () -> Void
    var secondaryTitle: String? = nil
    var secondaryAction: (() -> Void)? = nil

    var body: some View {
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            VStack(spacing: 0) {
                EurekaErrorBanner(message: message)
                    .padding(.top, insets.top + EurekaSpacing.screenHeaderTopInset)

                Spacer(minLength: 0)

                VStack(spacing: EurekaSpacing.lg) {
                    OrbView(state: .idle, voiceLevel: 0)
                        .frame(width: 180, height: 180)
                    RoundedRectangle(cornerRadius: EurekaRadius.md)
                        .fill(EurekaSemanticColor.background)
                        .overlay(
                            RoundedRectangle(cornerRadius: EurekaRadius.md)
                                .strokeBorder(EurekaColor.neutral300, lineWidth: EurekaStrokeWidth.sm)
                        )
                        .frame(height: 100)
                }

                Spacer(minLength: 0)

                EurekaErrorActionStack(
                    primaryTitle: primaryTitle,
                    primaryAction: primaryAction,
                    secondaryTitle: secondaryTitle,
                    secondaryAction: secondaryAction
                )
                .padding(.bottom, insets.bottom + EurekaSpacing.synthesisResultBottom)
            }
            .padding(.horizontal, EurekaSpacing.md)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(EurekaSemanticColor.background)
        .navigationBarBackButtonHidden()
    }
}

// MARK: - Slide Action

struct EurekaSlideAction: View {
    let title: String
    var isEnabled: Bool = true
    /// Global frame of the white thumb at commit time (for hero expansion).
    var onComplete: (CGRect) -> Void

    @State private var fillWidth: CGFloat = EurekaSize.slideActionMinFillWidth
    @State private var containerWidth: CGFloat = EurekaSize.slideActionDesignOuterWidth
    @State private var triggered = false
    @State private var thumbGlobalFrame: CGRect = .zero

    private var trackInset: CGFloat { EurekaSpacing.xxs }

    private var thumbHeight: CGFloat {
        EurekaSize.sliderHeight - trackInset * 2
    }

    private var innerTrackWidth: CGFloat {
        max(0, containerWidth - trackInset * 2)
    }

    private var maxFill: CGFloat {
        max(0, innerTrackWidth)
    }

    private var minFill: CGFloat {
        min(EurekaSize.slideActionMinFillWidth, maxFill)
    }

    private var displayedFillWidth: CGFloat {
        min(max(fillWidth, minFill), maxFill)
    }

    private let completionSlack: CGFloat = 1.5

    var body: some View {
        ZStack(alignment: .leading) {
            // Full-bleed track fill so the 2pt bands above/below the inner well are neutral 600
            // (not parent background), matching Figma: white pill sits inside a 60pt-high frame.
            Capsule()
                .fill(EurekaComponentColor.SlideAction.trackBackground)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Capsule()
                .stroke(EurekaComponentColor.SlideAction.trackBorder, lineWidth: EurekaStrokeWidth.xs)
                .padding(trackInset)

            Text(title)
                .eurekaText(EurekaTypography.bodyMedium, color: EurekaComponentColor.SlideAction.label)
                .lineLimit(1)
                .padding(.leading, trackInset + minFill + EurekaSpacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .allowsHitTesting(false)

            growingFill
                .padding(.leading, trackInset)
                .zIndex(1)
        }
        .frame(height: EurekaSize.sliderHeight)
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear {
                        let w = geo.size.width
                        containerWidth = w
                        let inner = max(0, w - trackInset * 2)
                        let maxF = inner
                        let minF = min(EurekaSize.slideActionMinFillWidth, maxF)
                        fillWidth = min(max(fillWidth, minF), maxF)
                    }
                    .onChange(of: geo.size.width) { _, w in
                        containerWidth = w
                        let inner = max(0, w - trackInset * 2)
                        let maxF = inner
                        let minF = min(EurekaSize.slideActionMinFillWidth, maxF)
                        fillWidth = min(max(fillWidth, minF), maxF)
                    }
            }
        )
        .contentShape(Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard isEnabled, !triggered else { return }
                    let proposed = minFill + value.translation.width
                    fillWidth = min(max(proposed, minFill), maxFill)
                }
                .onEnded { _ in
                    guard isEnabled else { return }
                    let completed = displayedFillWidth >= maxFill - completionSlack && maxFill > 0
                    if completed {
                        triggered = true
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onComplete(thumbGlobalFrame)
                    }
                    withAnimation(.easeOut(duration: 0.2)) {
                        fillWidth = minFill
                        triggered = false
                    }
                }
        )
        .opacity(isEnabled ? 1 : 0.6)
    }

    private var growingFill: some View {
        ZStack(alignment: .trailing) {
            // Outline on the white thumb so the moving edge reads clearly (trackBorder on fill is ~invisible at 0.5pt).
            Capsule()
                .fill(EurekaComponentColor.SlideAction.thumbBackground)
                .overlay(
                    Capsule()
                        .stroke(EurekaColor.neutral600, lineWidth: EurekaStrokeWidth.md)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            SlideActionArrowGlyph()
                .padding(.trailing, 37)
        }
        .frame(width: displayedFillWidth, height: thumbHeight)
        .compositingGroup()
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear {
                        thumbGlobalFrame = geo.frame(in: .global)
                    }
                    .onChange(of: displayedFillWidth) { _, _ in
                        thumbGlobalFrame = geo.frame(in: .global)
                    }
            }
        )
        .shadow(
            color: EurekaShadow.sliderThumb.color,
            radius: EurekaShadow.sliderThumb.radius,
            x: EurekaShadow.sliderThumb.x,
            y: EurekaShadow.sliderThumb.y
        )
    }
}

