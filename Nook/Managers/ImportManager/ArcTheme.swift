// Licensed under GPL-3.0. See LICENSE.
//
//  ArcTheme.swift
//  Nook
//
//  Arc space colors for import. Check: swiftc -parse-as-library
//  Nook/Managers/ImportManager/ArcTheme.swift scripts/tests/ArcThemeCheck.swift -o /tmp/arctheme && /tmp/arctheme
//

import Foundation

/// What Nook keeps of an Arc window theme: the main color, a second gradient color, and how
/// strongly Arc tinted the window.
struct ArcSpaceTheme: Equatable {
    let accentHex: String
    let secondHex: String?
    let intensity: Double?
}

/// Arc's `customInfo.windowTheme` per space id. Read loosely with JSONSerialization: the theme
/// is a deep enum encoding (`background.single._0.style.color._0.blendedSingleColor._0.color`,
/// with gradient variants holding several colors) that changed between Arc versions.
func parseArcSpaceThemes(from data: Data) -> [String: ArcSpaceTheme] {
    guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let sidebar = root["sidebar"] as? [String: Any],
          let containers = sidebar["containers"] as? [[String: Any]] else { return [:] }
    var themes: [String: ArcSpaceTheme] = [:]
    for container in containers {
        for case let space as [String: Any] in container["spaces"] as? [Any] ?? [] {
            guard let id = space["id"] as? String,
                  let info = space["customInfo"] as? [String: Any],
                  let theme = info["windowTheme"] as? [String: Any] else { continue }
            let palette = (theme["primaryColorPalette"] as? [String: Any])?["midTone"] as? [String: Any]
            let background = arcColors(in: theme["background"] as Any)
            guard let accent = palette.flatMap(arcHex) ?? background.first else { continue }
            // A gradient lists several colors; a single color's background is only its blend.
            let second = background.dropFirst().first { $0 != accent }
            let factor = arcNumber(named: "intensityFactor", in: theme["background"] as Any)
            themes[id] = ArcSpaceTheme(
                accentHex: accent,
                secondHex: second,
                intensity: factor.map { 0.2 + 0.6 * min(1, max(0, $0)) }
            )
        }
    }
    return themes
}

/// Every `{red, green, blue}` dict under `value`, as `#RRGGBB`, in document order.
private func arcColors(in value: Any) -> [String] {
    if let dict = value as? [String: Any] {
        if let hex = arcHex(dict) { return [hex] }
        return dict.keys.sorted().flatMap { arcColors(in: dict[$0] as Any) }
    }
    if let list = value as? [Any] { return list.flatMap(arcColors) }
    return []
}

private func arcHex(_ dict: [String: Any]) -> String? {
    guard let r = dict["red"] as? Double, let g = dict["green"] as? Double, let b = dict["blue"] as? Double else { return nil }
    let byte = { (v: Double) in Int((min(1, max(0, v)) * 255).rounded()) }
    return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
}

private func arcNumber(named key: String, in value: Any) -> Double? {
    if let dict = value as? [String: Any] {
        if let number = dict[key] as? Double { return number }
        for nested in dict.values { if let found = arcNumber(named: key, in: nested) { return found } }
    }
    if let list = value as? [Any] { for nested in list { if let found = arcNumber(named: key, in: nested) { return found } } }
    return nil
}
