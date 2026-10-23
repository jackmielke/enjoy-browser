// Licensed under GPL-3.0. See LICENSE.
//
//  GradientColorManager.swift
//  Nook
//
//  Publishes the active space's accent color and its theme (second color,
//  intensity, angle), which the window chrome gradient reads.
//

import AppKit
import SwiftUI
import NookDesign
import NookTabsCore

@MainActor
final class GradientColorManager: ObservableObject {
    @Published private(set) var accentColor: Color = SpaceGradient.default.primaryColor
    @Published private(set) var accentNSColor: NSColor = NSColor(SpaceGradient.default.primaryColor)
    @Published private(set) var theme: SpaceTheme?

    var secondColor: Color? { theme?.secondHex.map { Color(hex: $0) } }

    /// Set the accent with no animation (window setup, non-active windows).
    func setImmediate(_ gradient: SpaceGradient, theme: SpaceTheme? = nil) {
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            accentColor = gradient.primaryColor
            accentNSColor = NSColor(gradient.primaryColor)
            self.theme = theme
        }
    }

    /// The window chrome gradient for this accent and theme.
    func containerGradient(accent: Color, isActive: Bool, themed: Bool = true) -> LinearGradient {
        guard themed, let theme else {
            return NookDesign.Surface.containerGradient(accent: accent, isActive: isActive)
        }
        return NookDesign.Surface.containerGradient(
            accent: accent, isActive: isActive, second: secondColor,
            intensity: theme.intensity, angle: theme.angle
        )
    }
}
