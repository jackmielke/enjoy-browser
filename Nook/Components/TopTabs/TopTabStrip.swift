// Licensed under GPL-3.0. See LICENSE.
//
//  TopTabStrip.swift
//  Nook
//
//  Tabs at the top of the window (Settings > Appearance > Tabs: Top of Window): the space's
//  favorites, pinned tabs and tabs in one horizontal row, in the traffic-light band. With
//  auto-hide on, `WindowView` floats it over the page and slides it in from the top edge.
//

import SwiftUI
import NookDesign
import NookTabsCore
import NookUI
import NookWeb

struct TopTabStrip: View {
    @EnvironmentObject private var browserManager: BrowserManager
    @Environment(TabsController.self) private var tabs
    @Environment(BrowserWindowState.self) private var windowState
    @Environment(CommandPalette.self) private var commandPalette

    /// Favorites, then the pinned and tabs sections' tabs in sidebar order, folders left out.
    private var items: [Item] {
        guard let spaceID = windowState.spaceID else { return [] }
        let favorites = tabs.favorites(of: spaceID)
        let rows = tabs.rows(space: spaceID).map(\.item).filter { !$0.isFolder }
        var seen = Set<UUID>()
        return (favorites + rows).filter { seen.insert($0.id).inserted }
    }

    var body: some View {
        HStack(spacing: NookDesign.Spacing.xs) {
            Color.clear.frame(width: NookDesign.Spacing.trafficLights)

            SpaceSwitcherTitle(onNewSpace: { tabs.createQuickSpace(in: windowState) })
                .environment(windowState)
                .fixedSize()

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: NookDesign.Spacing.xs) {
                        ForEach(items) { item in
                            TopTab(item: item)
                                .id(item.id)
                                .transition(.scale(scale: 0.8).combined(with: .opacity))
                        }
                    }
                    .padding(.vertical, NookDesign.Spacing.sm)
                    .animation(NookDesign.Motion.spring, value: items.map(\.id))
                }
                .onChange(of: windowState.selectedItemID) { _, id in
                    guard let id else { return }
                    withAnimation(NookDesign.Motion.standard) { proxy.scrollTo(id) }
                }
            }

            Button("New Tab", systemImage: "plus") { commandPalette.open() }
                .nookIconButtons()
        }
        .padding(.horizontal, NookDesign.Spacing.sidebarInset)
        .frame(height: NookDesign.Spacing.sidebarTop)
        .frame(maxWidth: .infinity)
        .backgroundDraggable()
    }
}

/// One tab in the strip: favicon and title, a close button on hover.
private struct TopTab: View {
    let item: Item

    @Environment(TabsController.self) private var tabs
    @Environment(BrowserWindowState.self) private var windowState
    @Environment(\.tabActions) private var actions
    @State private var isHovering = false

    private let width: CGFloat = 180
    private let favoriteWidth: CGFloat = 44

    private var isSelected: Bool { windowState.selectedItemID == item.id }
    private var isFavorite: Bool { tabs.section(of: item.id).map { if case .favorites = $0 { true } else { false } } ?? false }

    var body: some View {
        let session = tabs.session(for: item.id)
        Button {
            tabs.select(item.id, in: windowState)
        } label: {
            HStack(spacing: NookDesign.Spacing.sm) {
                ItemFavicon(item: item, session: session)
                    .frame(width: NookDesign.Size.favicon, height: NookDesign.Size.favicon)
                    .clipShape(NookDesign.Radius.shape(NookDesign.Radius.xs))
                if !isFavorite {
                    Text(tabs.title(for: item))
                        .font(NookDesign.Font.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .nookTrailingFade(reserving: isHovering ? NookDesign.Size.rowButton : 0)
                }
            }
            .padding(.horizontal, NookDesign.Spacing.rowPadding)
            .frame(width: isFavorite ? favoriteWidth : width, height: NookDesign.Size.row)
            .overlay(alignment: .trailing) {
                if isHovering, !isFavorite {
                    Button { tabs.close(item.id) } label: {
                        Image(systemName: "xmark").font(NookDesign.Font.secondary)
                    }
                    .buttonStyle(NookIconButtonStyle(size: NookDesign.Size.rowButton, radius: NookDesign.Radius.sm))
                    .padding(.trailing, NookDesign.Spacing.xs)
                    .help("Close")
                }
            }
            .background(NookDesign.Radius.shape(NookDesign.Radius.md).fill(isHovering && !isSelected ? NookDesign.Surface.fill : .clear))
            .contentShape(NookDesign.Radius.shape(NookDesign.Radius.md))
            .nookRowSelection(isSelected)
            .opacity(session?.isUnloaded ?? true ? NookDesign.Surface.unloadedOpacity : 1)
        }
        .buttonStyle(NookRowButtonStyle())
        .nookElevation(isSelected ? .raised : .flat)
        .nookSelectPop(isSelected)
        .onHoverTracking { hovering in
            withAnimation(NookDesign.Motion.quick) { isHovering = hovering }
        }
        .contextMenu {
            TabContextMenu(itemID: item.id, context: isFavorite ? .favorite : .sidebar)
                .environment(windowState)
                .environment(tabs)
                .environment(\.tabActions, actions)
        }
    }
}
