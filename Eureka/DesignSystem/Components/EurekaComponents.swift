//
//  EurekaComponents.swift
//  Eureka
//

import SwiftUI
import UIKit

struct EurekaLoaderIcon: View {
    var tint: Color = EurekaColor.neutral100

    var body: some View {
        ProgressView()
            .progressViewStyle(.circular)
            .tint(tint)
            .scaleEffect(0.85)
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

    let title: String
    var state: State = .default
    var action: () -> Void

    private var isInteractive: Bool {
        state != .disabled && state != .loading
    }

    private var backgroundColor: Color {
        switch state {
        case .default, .loading: return EurekaComponentColor.Button.backgroundDefault
        case .pressed, .disabled: return EurekaComponentColor.Button.backgroundPressed
        }
    }

    private var textColor: Color {
        state == .disabled ? EurekaComponentColor.Button.textDisabled : EurekaComponentColor.Button.textDefault
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                if state == .loading {
                    EurekaLoaderIcon()
                } else {
                    Text(title)
                        .eurekaText(EurekaTypography.body, color: textColor)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: EurekaSize.controlHeight)
            .padding(.horizontal, EurekaSpacing.lg)
            .background(backgroundColor)
            .clipShape(Capsule())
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

    let systemImage: String
    let accessibilityLabel: String
    var state: State = .default
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: EurekaSize.iconLg, weight: .regular))
                .frame(width: EurekaSize.touchTarget, height: EurekaSize.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(EurekaIconButtonInteractiveStyle(externalState: state))
        .disabled(state == .disabled)
        .accessibilityLabel(accessibilityLabel)
    }
}

private struct EurekaIconButtonInteractiveStyle: ButtonStyle {
    var externalState: EurekaIconButton.State

    private func resolvedColor(isPressed: Bool) -> Color {
        switch externalState {
        case .disabled:
            return EurekaComponentColor.IconButton.iconDisabled
        case .pressed:
            return EurekaComponentColor.IconButton.iconPressed
        case .default:
            return isPressed
                ? EurekaComponentColor.IconButton.iconInteractivePressed
                : EurekaComponentColor.IconButton.iconDefault
        }
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(resolvedColor(isPressed: configuration.isPressed))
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

    private var borderColor: Color {
        switch state {
        case .default: return EurekaComponentColor.SearchField.borderDefault
        case .focused: return EurekaComponentColor.SearchField.borderFocused
        case .filled: return EurekaComponentColor.SearchField.borderFilled
        case .error: return EurekaComponentColor.SearchField.borderError
        case .disabled: return EurekaComponentColor.SearchField.borderDisabled
        }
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

    private var foregroundColor: Color {
        switch state {
        case .default: return EurekaComponentColor.SearchField.textDefault
        case .focused: return EurekaComponentColor.SearchField.textFilled
        case .filled: return EurekaComponentColor.SearchField.textFilled
        case .error: return EurekaComponentColor.SearchField.textError
        case .disabled: return EurekaComponentColor.SearchField.textDisabled
        }
    }

    private var iconColor: Color {
        switch state {
        case .default: return EurekaComponentColor.SearchField.textDefault
        case .focused, .filled: return EurekaColor.neutral600
        case .error: return EurekaComponentColor.SearchField.textError
        case .disabled: return EurekaComponentColor.SearchField.textDisabled
        }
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

    private var centersPlaceholderGroup: Bool {
        state == .default && text.isEmpty
    }

    @ViewBuilder
    private var fieldContent: some View {
        HStack(spacing: EurekaSpacing.xs) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: EurekaSize.iconSm, weight: .semibold))
                .foregroundStyle(iconColor)
                .frame(width: EurekaSize.iconSm, height: EurekaSize.iconSm)

            ZStack(alignment: .leading) {
                if text.isEmpty {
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
                    .onSubmit {
                        onSubmit?()
                    }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    var body: some View {
        Group {
            if centersPlaceholderGroup {
                HStack(spacing: EurekaSpacing.none) {
                    Spacer(minLength: 0)
                    fieldContent
                        .frame(maxWidth: 260)
                    Spacer(minLength: 0)
                }
            } else {
                fieldContent
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, EurekaSpacing.md)
        .frame(height: EurekaSize.controlHeight)
        .background(backgroundColor)
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(borderColor, lineWidth: EurekaStrokeWidth.xs)
        )
    }
}

struct EurekaListRow: View {
    let title: String
    let summary: String
    let dateText: String
    var isPressed: Bool = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: EurekaSpacing.sm) {
                Text(title)
                    .eurekaText(EurekaTypography.bodySemibold, color: EurekaComponentColor.ListRow.title)
                    .eurekaTextShadow()
                    .lineLimit(1)

                Text(summary)
                    .eurekaText(EurekaTypography.body, color: EurekaComponentColor.ListRow.body)
                    .eurekaTextShadow()
                    .lineLimit(2)

                HStack(spacing: EurekaSpacing.xs) {
                    Image(systemName: "calendar")
                        .font(.system(size: EurekaSize.iconSm))
                        .foregroundStyle(EurekaComponentColor.ListRow.meta)
                    Text(dateText)
                        .eurekaText(EurekaTypography.label, color: EurekaComponentColor.ListRow.meta)
                        .eurekaTextShadow()
                }
            }
            .padding(.horizontal, EurekaSpacing.md)
            .padding(.vertical, EurekaSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isPressed ? EurekaComponentColor.ListRow.backgroundPressed : EurekaComponentColor.ListRow.backgroundDefault)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(EurekaComponentColor.ListRow.border)
                    .frame(height: EurekaStrokeWidth.xs)
            }
        }
        .buttonStyle(.plain)
    }
}

/// Figma node 128:16515 arrow (viewBox 0 0 16 12); fill matches `thumbIcon` at render time.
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
            Capsule()
                .fill(EurekaComponentColor.SlideAction.thumbBackground)
            SlideActionArrowGlyph()
                .padding(.trailing, 37)
        }
        .frame(width: displayedFillWidth, height: thumbHeight)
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

