// Licensed under GPL-3.0. See LICENSE.
//
//  View+Surface.swift
//  Nook
//
//  The surface recipes every layer goes through. Nook draws no Liquid Glass: floating layers
//  are solid cards, sidebar chrome and rows are Surface fills.
//

import SwiftUI

public extension View {
    /// A layer that floats over content: solid raised card, hairline edge, floating shadow.
    func nookFloatingSurface<S: InsettableShape>(in shape: S) -> some View {
        self.clipShape(shape)
            .background(shape.fill(NookDesign.Surface.raised))
            .overlay(shape.strokeBorder(NookDesign.Surface.hairline, lineWidth: NookDesign.Size.hairlineWidth))
            .nookElevation(.floating)
    }

    /// Controls over video: a dark scrim, whatever the page or appearance.
    func nookMediaControl<S: Shape>(in shape: S) -> some View {
        background(shape.fill(NookDesign.Surface.mediaScrim))
    }

    /// The selected sidebar row or pinned tile. Branch-free so view identity is stable and the
    /// change animates; the row applies its own `.raised` elevation.
    func nookRowSelection(_ isSelected: Bool, radius: CGFloat = NookDesign.Radius.md) -> some View {
        let shape = NookDesign.Radius.shape(radius)
        return background(shape.fill(isSelected ? NookDesign.Surface.raised : .clear))
            // Half-strength hairline: the soft `.raised` shadow carries the edge, so a full
            // hairline on top read as a cut-out.
            .overlay(shape.strokeBorder(NookDesign.Surface.hairline.opacity(isSelected ? 0.5 : 0), lineWidth: NookDesign.Size.hairlineWidth))
    }

    /// A sidebar chrome control or group: history, sidebar and AI toggles, bottom bar buttons,
    /// search fields, filter chips. `tint` marks the chosen one of a set.
    func nookControlSurface<S: InsettableShape>(_ isOn: Bool = true, tint: Color? = nil, in shape: S) -> some View {
        background(shape.fill(isOn ? (tint?.opacity(NookDesign.Surface.tintOpacity) ?? NookDesign.Surface.fill) : .clear))
    }

    /// Pops a row or tile once when `selected` turns true, so a click visibly lands.
    func nookSelectPop(_ selected: Bool) -> some View {
        modifier(NookSelectPop(selected: selected))
    }
}

private struct NookSelectPop: ViewModifier {
    let selected: Bool
    @State private var pops = 0

    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: CGFloat(1), trigger: pops) { view, scale in
                view.scaleEffect(scale)
            } keyframes: { _ in
                SpringKeyframe(NookDesign.Motion.selectPop, duration: 0.12, spring: .snappy)
                SpringKeyframe(1, duration: 0.3, spring: .bouncy)
            }
            .onChange(of: selected) { _, isSelected in
                if isSelected { pops += 1 }
            }
    }
}

/// Plain button whose label sinks while pressed and springs back; rows and tiles use it in
/// place of `.plain`.
public struct NookRowButtonStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? NookDesign.Motion.pressScale : 1)
            .animation(NookDesign.Motion.bounce, value: configuration.isPressed)
    }
}
