//
//  LaunchTitleUIKit.swift
//  Eureka
//
//  Launch title attributes for `LaunchSplashView` (`UILabel` via representable).

import SwiftUI
import UIKit

enum LaunchTitleUIKit {
    static let string = "Eureka"
    static let fontSize: CGFloat = 48
    static let boxWidth: CGFloat = 177
    static let boxHeight: CGFloat = 48
    /// Figma `letter-spacing: -0.05em` at 48pt.
    static let kern: CGFloat = -0.05 * fontSize

    static func attributedString() -> NSAttributedString {
        let font = UIFont(name: "BreeSerif-Regular", size: fontSize)
            ?? UIFont.systemFont(ofSize: fontSize, weight: .regular)
        let color = UIColor.black
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = fontSize
        paragraph.maximumLineHeight = fontSize
        paragraph.lineBreakMode = .byTruncatingTail
        return NSAttributedString(string: string, attributes: [
            .font: font,
            .foregroundColor: color,
            .kern: kern,
            .paragraphStyle: paragraph
        ])
    }
}

/// Renders the launch title with `UILabel` + shared `attributedText`.
struct LaunchTitleUILabelRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        label.numberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        label.adjustsFontSizeToFitWidth = false
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.attributedText = LaunchTitleUIKit.attributedString()
        return label
    }

    func updateUIView(_ label: UILabel, context: Context) {
        label.attributedText = LaunchTitleUIKit.attributedString()
    }
}
