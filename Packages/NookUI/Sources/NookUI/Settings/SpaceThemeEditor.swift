// Licensed under GPL-3.0. See LICENSE.
//
//  SpaceThemeEditor.swift
//  NookUI
//
//  A space's sidebar gradient: a live preview, gradient presets, the main color, an optional
//  second color, intensity and direction. Every change writes through to the space.
//

import SwiftUI
import NookDesign
import NookTabsCore
import NookWeb

public struct SpaceThemeEditor: View {
    @Environment(TabsController.self) private var tabs
    @Environment(\.self) private var environment
    let spaceID: UUID

    private let previewHeight: CGFloat = 88
    private let previewRowWidth: CGFloat = 90
    private let previewSelectedWidth: CGFloat = 120
    private let intensityRange: ClosedRange<Double> = 0.15...0.9
    private let angleStep: Double = 15

    /// Two-color presets: (name, main, second).
    static let presets: [(name: String, main: String, second: String)] = [
        ("Sunset", "#E8613C", "#B5479E"),
        ("Ocean", "#2F6FDB", "#1FB5A8"),
        ("Forest", "#2F9E6A", "#A3B83A"),
        ("Dusk", "#6B5BD6", "#D64F8E"),
        ("Peach", "#F08A5D", "#F2C14E"),
        ("Glacier", "#5AA9E6", "#B8C6DB"),
        ("Ember", "#D64545", "#F29E4C"),
        ("Slate", "#4A5568", "#8E9AAF"),
    ]

    public init(spaceID: UUID) { self.spaceID = spaceID }

    public var body: some View {
        if let space = tabs.space(spaceID) {
            let theme = space.theme ?? SpaceTheme()
            VStack(alignment: .leading, spacing: NookDesign.Spacing.lg) {
                preview(space, theme: theme)

                HStack(spacing: NookDesign.Spacing.sm) {
                    ForEach(Self.presets, id: \.name) { preset in
                        Button {
                            withAnimation(NookDesign.Motion.standard) {
                                tabs.updateSpace(spaceID, name: nil, icon: nil, accentHex: preset.main)
                                var next = theme
                                next.secondHex = preset.second
                                tabs.setSpaceTheme(spaceID, theme: next)
                            }
                        } label: {
                            Circle()
                                .fill(LinearGradient(colors: [Color(hex: preset.main), Color(hex: preset.second)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: NookDesign.Size.iconButton, height: NookDesign.Size.iconButton)
                        }
                        .buttonStyle(NookRowButtonStyle())
                        .help(preset.name)
                    }
                }

                labeled("Color") {
                    SpaceAccentPicker(selectedHex: Binding(
                        get: { space.accentHex },
                        set: { tabs.updateSpace(spaceID, name: nil, icon: nil, accentHex: $0) }
                    ))
                }

                labeled("Second Color") {
                    HStack(spacing: NookDesign.Spacing.md) {
                        Toggle("", isOn: Binding(
                            get: { theme.secondHex != nil },
                            set: { on in
                                var next = theme
                                next.secondHex = on ? (theme.secondHex ?? Self.suggestedSecond(for: space.accentHex)) : nil
                                tabs.setSpaceTheme(spaceID, theme: next)
                            }
                        ))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        if let second = theme.secondHex {
                            ColorPicker("", selection: Binding(
                                get: { Color(hex: second) },
                                set: { color in
                                    var next = theme
                                    next.secondHex = color.hexString(in: environment)
                                    tabs.setSpaceTheme(spaceID, theme: next)
                                }
                            ), supportsOpacity: false)
                            .labelsHidden()
                        }
                    }
                }

                labeled("Intensity") {
                    Slider(value: Binding(
                        get: { theme.intensity },
                        set: { value in
                            var next = theme
                            next.intensity = value
                            tabs.setSpaceTheme(spaceID, theme: next)
                        }
                    ), in: intensityRange)
                }

                labeled("Direction") {
                    HStack(spacing: NookDesign.Spacing.sm) {
                        Image(systemName: "arrow.up")
                            .rotationEffect(.degrees(theme.angle))
                            .foregroundStyle(.secondary)
                            .frame(width: NookDesign.Size.rowButton)
                        Slider(value: Binding(
                            get: { theme.angle },
                            set: { value in
                                var next = theme
                                next.angle = value
                                tabs.setSpaceTheme(spaceID, theme: next)
                            }
                        ), in: 0...360, step: angleStep)
                    }
                }

                if space.theme != nil {
                    Button("Reset Theme") {
                        withAnimation(NookDesign.Motion.standard) { tabs.setSpaceTheme(spaceID, theme: nil) }
                    }
                    .buttonStyle(RectNavButtonStyle())
                    .controlSize(.small)
                }
            }
        }
    }

    private func preview(_ space: SpaceRecord, theme: SpaceTheme) -> some View {
        let shape = NookDesign.Radius.shape(NookDesign.Radius.lg)
        return NookDesign.Surface.containerGradient(
            accent: space.accentColor, isActive: true, second: space.secondColor,
            intensity: theme.intensity, angle: theme.angle
        )
        .frame(height: previewHeight)
        .overlay(alignment: .topLeading) {
            // Three stand-in rows, the middle one selected, so the tint reads in context.
            VStack(alignment: .leading, spacing: NookDesign.Spacing.xs) {
                ForEach(0..<3, id: \.self) { index in
                    Capsule()
                        .fill(index == 1 ? AnyShapeStyle(NookDesign.Surface.raised) : AnyShapeStyle(NookDesign.Surface.fill))
                        .frame(width: index == 1 ? previewSelectedWidth : previewRowWidth, height: NookDesign.Spacing.md)
                        .nookElevation(index == 1 ? .raised : .flat)
                }
            }
            .padding(NookDesign.Spacing.lg)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(NookDesign.Surface.hairline, lineWidth: NookDesign.Size.hairlineWidth))
        .animation(NookDesign.Motion.standard, value: theme)
    }

    private func labeled<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: NookDesign.Spacing.xs) {
            Text(title)
                .font(NookDesign.Font.captionStrong)
                .foregroundStyle(.secondary)
            content()
        }
    }

    /// The preset partner of a preset main color, else the next preset accent.
    static func suggestedSecond(for main: String) -> String {
        if let preset = presets.first(where: { $0.main.caseInsensitiveCompare(main) == .orderedSame }) {
            return preset.second
        }
        let accents = SpaceAccent.presets.map(\.hex)
        let index = accents.firstIndex { $0.caseInsensitiveCompare(main) == .orderedSame } ?? 0
        return accents[(index + 2) % accents.count]
    }
}
