// Licensed under GPL-3.0. See LICENSE.
//
//  SpaceIcon.swift
//  NookUI
//
//  A space's icon: an SF Symbol name or an emoji (Arc import writes emoji). A space with no
//  chosen icon draws as a dot. Also the quick create flow behind the bottom bar's + button.
//

import SwiftUI
import NookDesign
import NookTabsCore
import NookWeb

public enum SpaceIcons {
    /// The picker's symbols; new spaces take the next one in turn.
    public static let symbols = [
        "star.fill", "heart.fill", "bolt.fill", "leaf.fill", "flame.fill", "moon.fill",
        "sun.max.fill", "cloud.fill", "book.fill", "briefcase.fill", "cart.fill", "gamecontroller.fill",
        "music.note", "paintbrush.fill", "hammer.fill", "airplane", "house.fill", "graduationcap.fill",
        "camera.fill", "film.fill", "cup.and.saucer.fill", "globe.americas.fill", "sparkles", "terminal.fill",
    ]

    /// Symbol names are ASCII; anything else is drawn as text (emoji).
    static func isSymbol(_ icon: String) -> Bool { icon.allSatisfy(\.isASCII) }
}

/// The glyph for a space: its symbol or emoji, or a dot when it has none.
struct SpaceIconGlyph: View {
    let space: SpaceRecord
    let isActive: Bool

    var body: some View {
        if let icon = space.chosenIcon {
            Group {
                if SpaceIcons.isSymbol(icon) {
                    Image(systemName: icon)
                        .font(.system(size: NookDesign.Size.spaceIcon, weight: .semibold))
                        .foregroundStyle(isActive ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                } else {
                    Text(icon)
                        .font(.system(size: NookDesign.Size.spaceIcon))
                        .opacity(isActive ? 1 : 0.55)
                }
            }
            .scaleEffect(isActive ? 1 : 0.86)
            .animation(NookDesign.Motion.bounce, value: isActive)
        } else {
            Circle()
                .fill(isActive ? AnyShapeStyle(space.accentColor) : AnyShapeStyle(.tertiary))
                .frame(width: isActive ? NookDesign.Spacing.md : NookDesign.Spacing.sm,
                       height: isActive ? NookDesign.Spacing.md : NookDesign.Spacing.sm)
                .animation(NookDesign.Motion.standard, value: isActive)
        }
    }
}

/// Which space's quick editor is open, if any. One at a time across the app.
@MainActor @Observable
public final class SpaceQuickEdit {
    public static let shared = SpaceQuickEdit()
    public var spaceID: UUID?
    /// The window whose switcher shows the popover; nil means whichever shows the space first.
    public var windowID: UUID?

    public func open(_ spaceID: UUID, in windowID: UUID?) {
        self.windowID = windowID
        self.spaceID = spaceID
    }

    func isOpen(_ spaceID: UUID, in windowID: UUID) -> Bool {
        self.spaceID == spaceID && (self.windowID == nil || self.windowID == windowID)
    }
}

public extension TabsController {
    /// Makes a space in one step, with the next preset color and icon, switches the window to
    /// it and opens its quick editor so it can be named. Nil in a private window.
    @discardableResult
    func createQuickSpace(in window: BrowserWindowState) -> UUID? {
        guard window.privateTree == nil else { return nil }
        let count = orderedSpaces.count
        let accent = SpaceAccent.presets[count % SpaceAccent.presets.count].hex
        let icon = SpaceIcons.symbols[count % SpaceIcons.symbols.count]
        guard let id = createSpace(name: "Space \(count + 1)", icon: icon, accentHex: accent, after: orderedSpaces.last?.id) else {
            return nil
        }
        withAnimation(NookDesign.Motion.standard) { setSpace(id, in: window) }
        SpaceQuickEdit.shared.open(id, in: window.id)
        return id
    }
}

/// Name, icon and theme for one space in a popover, writing through on every change.
public struct SpaceQuickEditor: View {
    @Environment(TabsController.self) private var tabs
    let spaceID: UUID
    @FocusState private var nameFocused: Bool

    private let width: CGFloat = 380

    public init(spaceID: UUID) { self.spaceID = spaceID }

    public var body: some View {
        if let space = tabs.space(spaceID) {
            VStack(alignment: .leading, spacing: NookDesign.Spacing.lg) {
                TextField("Space name", text: Binding(
                    get: { space.name },
                    set: { tabs.updateSpace(spaceID, name: $0, icon: nil, accentHex: nil) }
                ))
                .textFieldStyle(.plain)
                .font(NookDesign.Font.title)
                .focused($nameFocused)
                .onSubmit { SpaceQuickEdit.shared.spaceID = nil }

                SpaceIconPicker(spaceID: spaceID)

                Divider()

                SpaceThemeEditor(spaceID: spaceID)
            }
            .padding(NookDesign.Spacing.lg)
            .frame(width: width)
            .onAppear { nameFocused = true }
        }
    }
}

/// A grid of symbols, an emoji field and "none" (a dot).
public struct SpaceIconPicker: View {
    @Environment(TabsController.self) private var tabs
    let spaceID: UUID
    @State private var emoji = ""

    private let columns = Array(repeating: GridItem(.fixed(NookDesign.Size.iconButton), spacing: NookDesign.Spacing.xs), count: 8)

    public init(spaceID: UUID) { self.spaceID = spaceID }

    public var body: some View {
        let current = tabs.space(spaceID)?.chosenIcon
        VStack(alignment: .leading, spacing: NookDesign.Spacing.sm) {
            LazyVGrid(columns: columns, alignment: .leading, spacing: NookDesign.Spacing.xs) {
                ForEach(SpaceIcons.symbols, id: \.self) { symbol in
                    Button { set(symbol) } label: {
                        Image(systemName: symbol)
                            .font(.system(size: NookDesign.Size.spaceIcon, weight: .semibold))
                    }
                    .buttonStyle(NookIconButtonStyle())
                    .background(NookDesign.Radius.shape(NookDesign.Radius.md)
                        .fill(current == symbol ? NookDesign.Surface.fillPressed : .clear))
                    .help(symbol)
                }
            }
            HStack(spacing: NookDesign.Spacing.sm) {
                TextField("Emoji", text: $emoji)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: NookDesign.Size.fieldNarrow)
                    .onChange(of: emoji) { _, value in
                        // Keep only the last character typed or picked, so the field holds one glyph.
                        guard let last = value.last, !String(last).allSatisfy(\.isASCII) else { return }
                        if value.count > 1 { emoji = String(last) }
                        set(String(last))
                    }
                Button("No Icon") { set(SpaceRecord.genericIcon) }
                    .buttonStyle(RectNavButtonStyle())
                    .controlSize(.small)
            }
        }
        .onAppear {
            if let current, !SpaceIcons.isSymbol(current) { emoji = current }
        }
    }

    private func set(_ icon: String) {
        tabs.updateSpace(spaceID, name: nil, icon: icon, accentHex: nil)
    }
}
