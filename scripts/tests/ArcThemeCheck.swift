// Licensed under GPL-3.0. See LICENSE.
// swiftc -parse-as-library Nook/Managers/ImportManager/ArcTheme.swift scripts/tests/ArcThemeCheck.swift -o /tmp/arctheme && /tmp/arctheme

import Foundation

@main
struct ArcThemeCheck {
    static func main() throws {
        func color(_ r: Double, _ g: Double, _ b: Double) -> [String: Any] {
            ["red": r, "green": g, "blue": b, "alpha": 1, "colorSpace": "extendedSRGB"]
        }
        func sidebar(_ theme: [String: Any]) throws -> Data {
            try JSONSerialization.data(withJSONObject: ["sidebar": ["containers": [
                ["spaces": ["plain-id-string", ["id": "S", "title": "A", "customInfo": ["windowTheme": theme]]]],
            ]]])
        }
        // Single color: accent from the palette's mid tone, no second color, intensity mapped.
        let single = parseArcSpaceThemes(from: try sidebar([
            "primaryColorPalette": ["midTone": color(1, 0, 0)],
            "background": ["single": ["_0": ["style": ["color": ["_0": ["blendedSingleColor": ["_0": [
                "color": color(0.95, 0.9, 0.9), "modifiers": ["intensityFactor": 0.5],
            ]]]]]]]],
        ]))
        precondition(single["S"] == ArcSpaceTheme(accentHex: "#FF0000", secondHex: nil, intensity: 0.5))

        // Gradient: the second background color becomes the second stop.
        let gradient = parseArcSpaceThemes(from: try sidebar([
            "primaryColorPalette": ["midTone": color(0, 0, 1)],
            "background": ["gradient": ["_0": ["colors": [color(0, 0, 1), color(0, 1, 0)]]]],
        ]))
        precondition(gradient["S"]?.accentHex == "#0000FF")
        precondition(gradient["S"]?.secondHex == "#00FF00")

        // No theme, no entry.
        let none = try sidebar([:])
        precondition(parseArcSpaceThemes(from: none).isEmpty)
        print("ArcThemeCheck passed")
    }
}
