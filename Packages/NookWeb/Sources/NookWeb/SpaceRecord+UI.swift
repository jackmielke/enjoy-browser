// Licensed under GPL-3.0. See LICENSE.
//
//  SpaceRecord+UI.swift
//  NookWeb
//

import NookTabsCore
import SwiftUI

extension SpaceRecord {
    /// The space's accent color, used for its icon, switcher item and folder icons.
    public var accentColor: Color { Color(platformColor: accentNSColor) }

    public var accentNSColor: PlatformColor { PlatformColor.fromHex(accentHex) ?? .defaultAccent }

    /// The theme's second gradient color, if it has one.
    public var secondColor: Color? {
        theme?.secondHex.flatMap { PlatformColor.fromHex($0) }.map { Color(platformColor: $0) }
    }
}
