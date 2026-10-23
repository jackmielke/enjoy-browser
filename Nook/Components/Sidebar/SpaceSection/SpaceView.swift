// Licensed under GPL-3.0. See LICENSE.
//
//  SpaceView.swift
//  Nook
//
//  Created by Maciek Bagiński on 04/08/2025.
//
//  A space's sidebar outline: pinned section rows, the separator and new-tab button, then
//  tabs section rows. Rows come flattened from `TabsController.rows(space:)`; each section is
//  one drop zone whose rows all share `Size.row` height and `Spacing.rowGap` spacing, which the
//  drop position math in `NookDragSessionManager` relies on.
//

import SwiftUI
import NookDesign
import NookTabsCore
import NookWeb
import NookUI

struct SpaceView: View {
    let spaceID: UUID
    let isActive: Bool
    @Binding var isSidebarHovered: Bool

    @EnvironmentObject var browserManager: BrowserManager
    @Environment(BrowserWindowState.self) private var windowState
    @Environment(CommandPalette.self) private var commandPalette
    @Environment(TabOrganizerManager.self) private var tabOrganizerManager
    @Environment(\.nookSettings) private var nookSettings
    @ObservedObject private var dragSession = NookDragSessionManager.shared
    @State private var isNewTabHovering = false

    init(spaceID: UUID, isActive: Bool, isSidebarHovered: Binding<Bool>) {
        self.spaceID = spaceID
        self.isActive = isActive
        self._isSidebarHovered = isSidebarHovered
    }

    private var tabs: TabsController { browserManager.tabs }

    private var outerWidth: CGFloat {
        let visibleWidth = windowState.sidebarWidth
        if visibleWidth > 0 {
            return visibleWidth
        }
        return max(browserManager.getSavedSidebarWidth(for: windowState), 0)
    }

    private var innerWidth: CGFloat {
        max(outerWidth - NookDesign.Spacing.sidebarInset * 2, 0)
    }

    var body: some View {
        let rows = tabs.rows(space: spaceID)
        let pinned = rows.filter { $0.section == .pinned }
        let regular = rows.filter { $0.section == .tabs }
        let split = splitPairs(in: rows)

        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: NookDesign.Spacing.sectionGap) {
                // An empty pinned section shows a drop slot only while a drag is on.
                if !pinned.isEmpty || dragSession.isDragging {
                    sectionList(.pinned(spaceID: spaceID), rows: pinned, split: split, showsTail: false)
                        .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .top)))
                }

                VStack(spacing: NookDesign.Spacing.sectionGap) {
                    separatorAndNewTab(regular: regular)
                    sectionList(.tabs(spaceID: spaceID), rows: regular, split: split, showsTail: true)
                }
            }
            .animation(NookDesign.Motion.standard, value: pinned.isEmpty && !dragSession.isDragging)
            .frame(minWidth: 0, maxWidth: innerWidth, alignment: .leading)
        }
        .contentShape(Rectangle())
        .padding(.horizontal, NookDesign.Spacing.sidebarInset)
        .frame(minWidth: 0, maxWidth: outerWidth, alignment: .leading)
    }

    // MARK: - Sections

    private func sectionList(_ section: Parent, rows allRows: [Row], split: [SplitPair], showsTail: Bool) -> some View {
        // Each pair is one row at its anchor; the other half's own row is hidden.
        let shownRows = allRows.filter { row in split.allSatisfy { !$0.contains(row.id) || $0.anchorID == row.id } }
        // The dragged tab's row collapses, so drop positions count only the rows left.
        let draggedID = dragSession.draggedItem?.tabId
        let rows = shownRows.filter { $0.id != draggedID }
        let zone = DropZoneID.section(section)
        let position = dragSession.dropPosition?.zone == zone ? dragSession.dropPosition : nil
        return NookDropZoneHostView(
            zoneID: zone,
            layout: .rows(rows),
            manager: dragSession,
            onDrop: { itemID, position in
                if position.placement == .splitLeft || position.placement == .splitRight {
                    splitDrop(itemID, onto: rows[position.index].item.id, left: position.placement == .splitLeft)
                } else {
                    tabs.drop(itemID, at: position, section: section, rows: rows)
                }
            }
        ) {
            VStack(spacing: NookDesign.Spacing.rowGap) {
                LazyVStack(spacing: NookDesign.Spacing.rowGap) {
                    ForEach(shownRows, id: \.id) { row in
                        let index = rows.firstIndex(where: { $0.id == row.id }) ?? -1
                        rowView(row, zone: zone, split: split, isDropTarget: position == DropPosition(zone: zone, index: index, placement: .into))
                            .padding(.leading, CGFloat(row.depth) * NookDesign.Spacing.folderIndent)
                            // The line is indented to the level the drop lands at (dropDepth), so a
                            // line that puts the item inside a folder is always drawn inside it.
                            .overlay {
                                if let position, position.index == index,
                                   position.placement == .splitLeft || position.placement == .splitRight {
                                    splitHint(left: position.placement == .splitLeft)
                                }
                            }
                            .overlay(alignment: .top) {
                                if position == DropPosition(zone: zone, index: index, placement: .before) {
                                    dropLine.offset(y: -NookDesign.Spacing.rowGap)
                                        .padding(.leading, dropLineIndent)
                                }
                            }
                            .overlay(alignment: .bottom) {
                                if position == DropPosition(zone: zone, index: index, placement: .after)
                                    || (index == rows.count - 1 && position == DropPosition(zone: zone, index: rows.count, placement: .before)) {
                                    dropLine.offset(y: NookDesign.Spacing.rowGap)
                                        .padding(.leading, dropLineIndent)
                                }
                            }
                            // Kept in the view tree (it hosts the drag source) but takes no space.
                            .frame(height: index < 0 ? 0 : nil)
                            .opacity(index < 0 ? 0 : 1)
                            .padding(.top, index < 0 ? -NookDesign.Spacing.rowGap : 0)
                            .clipped()
                    }
                }
                .animation(NookDesign.Motion.quick, value: draggedID)
                // Spring-loaded folders: holding a drag over a closed folder opens it.
                .task(id: springLoadTarget(position, rows: rows)) {
                    guard let folderID = springLoadTarget(position, rows: rows) else { return }
                    try? await Task.sleep(for: Self.springLoadDelay)
                    guard !Task.isCancelled, !tabs.isOpen(folder: folderID) else { return }
                    withAnimation(NookDesign.Motion.spring) { tabs.toggleFolder(folderID) }
                    Haptics.alignment()
                }

                if allRows.isEmpty, !showsTail {
                    emptySectionSlot(isActive: dragSession.activeZone == zone)
                }

                if showsTail {
                    Color.clear
                        .contentShape(Rectangle())
                        .conditionalWindowDrag()
                        .frame(minHeight: NookDesign.Size.dropTail, maxHeight: .infinity)
                }
            }
            .frame(minWidth: 0, maxWidth: innerWidth, alignment: .leading)
            .contentShape(Rectangle())
            // Rows have their own menus; this one covers the gaps and the tail of the section.
            .contextMenu {
                Button {
                    tabs.createFolderForRename(in: section, after: tabs.children(of: section).last?.id)
                } label: {
                    Label("New Folder", systemImage: "folder.badge.plus")
                }
            }
        }
    }

    private static let springLoadDelay = Duration.milliseconds(650)

    /// The closed folder (or trail parent) a drag is hovering into, if any.
    private func springLoadTarget(_ position: DropPosition?, rows: [Row]) -> UUID? {
        guard let position, position.placement == .into, rows.indices.contains(position.index) else { return nil }
        let row = rows[position.index]
        guard row.item.isFolder || row.hasChildren, !tabs.isOpen(folder: row.item.id) else { return nil }
        return row.item.id
    }

    private func emptySectionSlot(isActive: Bool) -> some View {
        NookDesign.Radius.shape(NookDesign.Radius.md)
            .strokeBorder(style: StrokeStyle(lineWidth: NookDesign.Size.hairlineWidth, dash: [NookDesign.Spacing.sm, NookDesign.Spacing.xs]))
            .foregroundStyle(isActive ? NookDesign.Surface.dropBorderActive : NookDesign.Surface.dropBorderIdle)
            .background(NookDesign.Radius.shape(NookDesign.Radius.md).fill(isActive ? NookDesign.Surface.fillPressed : Color.clear))
            .frame(height: NookDesign.Size.row)
            .animation(NookDesign.Motion.quick, value: isActive)
    }

    /// Leading inset of a drop line. The overlay spans the row including its depth padding.
    private var dropLineIndent: CGFloat {
        CGFloat(dragSession.dropDepth) * NookDesign.Spacing.folderIndent
    }

    /// Highlights the half of the row the dragged tab will take in the split.
    private func splitHint(left: Bool) -> some View {
        GeometryReader { geo in
            NookDesign.Radius.shape(NookDesign.Radius.md)
                .fill(NookDesign.Surface.dropBorderActive.opacity(0.35))
                .overlay(NookDesign.Radius.shape(NookDesign.Radius.md).strokeBorder(NookDesign.Surface.dropBorderActive, lineWidth: 1.5))
                .frame(width: geo.size.width / 2)
                .frame(maxWidth: .infinity, alignment: left ? .leading : .trailing)
        }
        // Dia's cue that the two tabs merge: a split badge at the row's trailing edge.
        .overlay(alignment: .trailing) {
            Image(systemName: left ? "rectangle.lefthalf.inset.filled" : "rectangle.righthalf.inset.filled")
                .font(NookDesign.Font.secondary)
                .foregroundStyle(.primary)
                .frame(width: NookDesign.Size.rowButton, height: NookDesign.Size.rowButton)
                .nookFloatingSurface(in: NookDesign.Radius.shape(NookDesign.Radius.sm))
                .padding(.trailing, NookDesign.Spacing.xs)
                .transition(.scale.combined(with: .opacity))
                .contentTransition(.symbolEffect(.replace))
        }
        .allowsHitTesting(false)
        .animation(NookDesign.Motion.quick, value: left)
    }

    /// Splits the dragged tab with the tab it was dropped on, on the chosen side. Dropped on a
    /// split row, it joins that group at the chosen end.
    private func splitDrop(_ itemID: UUID, onto targetID: UUID, left: Bool) {
        guard itemID != targetID else { return }
        let side: SplitViewManager.Side = left ? .left : .right
        if windowState.splitPair(containing: targetID) != nil {
            browserManager.splitManager.addToGroup(itemID, joining: targetID, placeOn: side, in: windowState)
        } else {
            browserManager.splitManager.addPair(itemID, with: targetID, placeOn: side, in: windowState)
        }
    }

    private var dropLine: some View {
        Rectangle()
            .fill(NookDesign.Surface.dropBorderActive)
            .frame(height: NookDesign.Spacing.rowGap)
            .clipShape(Capsule())
    }

    @ViewBuilder
    private func rowView(_ row: Row, zone: DropZoneID, split: [SplitPair], isDropTarget: Bool) -> some View {
        if let split = split.first(where: { $0.anchorID == row.id }) {
            SplitTabRow(items: split.items, zoneID: zone)
        } else {
            let session = tabs.session(for: row.item.id)
            NookDragSourceView(
                item: NookDragItem(tabId: row.item.id, title: tabs.title(for: row.item), urlString: tabs.currentURL(for: row.item)?.absoluteString ?? ""),
                icon: row.item.isFolder ? Image(systemName: "folder.fill") : session?.favicon,
                zoneID: zone,
                manager: dragSession
            ) {
                if row.item.isFolder {
                    TabFolderView(item: row.item, spaceID: spaceID, isDropTarget: isDropTarget)
                } else {
                    SpaceTab(item: row.item, hasChildren: row.hasChildren)
                }
            }
            .id(row.item.id)
        }
    }

    // MARK: - Split

    private struct SplitPair {
        /// Every pane's item, first to last; two for a pair, up to four for a group.
        let items: [Item]
        /// The row the group is drawn at.
        let anchorID: UUID

        func contains(_ id: UUID) -> Bool { items.contains { $0.id == id } }
    }

    /// The window's split groups, each anchored at the first pane's row, or the next pane's when
    /// that one has no visible row (a favorite, or inside a closed folder).
    private func splitPairs(in rows: [Row]) -> [SplitPair] {
        windowState.splits.compactMap { split in
            let items = split.itemIDs.compactMap { tabs.item($0) }
            guard items.count == split.itemIDs.count,
                  let anchor = items.map(\.id).first(where: { id in rows.contains { $0.id == id } })
            else { return nil }
            return SplitPair(items: items, anchorID: anchor)
        }
    }

    // MARK: - Separator and New Tab

    private func separatorAndNewTab(regular: [Row]) -> some View {
        let looseTabs = regular.filter { $0.depth == 0 && !$0.item.isFolder }.map(\.item.id)
        return VStack(spacing: NookDesign.Spacing.xs) {
            SpaceSeparator(
                isHovering: $isSidebarHovered,
                // Clear empties the section: a tab goes with its whole trail.
                onClear: { looseTabs.forEach(tabs.remove) },
                onOrganize: nookSettings.tabOrganizerEnabled && tabOrganizerManager.isAvailable ? {
                    Task {
                        await tabOrganizerManager.organizeTabs(in: spaceID, using: tabs)
                    }
                } : nil,
                isOrganizing: tabOrganizerManager.isOrganizing,
                tabCount: looseTabs.count
            )
            .padding(.horizontal, NookDesign.Spacing.md)

            newTabButton
        }
    }

    private var newTabButton: some View {
        Button {
            commandPalette.open()
        } label: {
            HStack(spacing: NookDesign.Spacing.md) {
                Image(systemName: "plus")
                    .font(.system(size: NookDesign.Size.favicon, weight: .medium))
                Text("New Tab")
                    .font(NookDesign.Font.body)
                Spacer(minLength: 0)
                if isNewTabHovering {
                    Text("⌘T")
                        .font(NookDesign.Font.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            .foregroundStyle(isNewTabHovering ? .secondary : .tertiary)
            .padding(.horizontal, NookDesign.Spacing.rowPadding)
            .frame(height: NookDesign.Size.row)
            .frame(maxWidth: .infinity)
            .background(isNewTabHovering ? NookDesign.Surface.fill : Color.clear)
            .clipShape(NookDesign.Radius.shape(NookDesign.Radius.md))
            .contentShape(NookDesign.Radius.shape(NookDesign.Radius.md))
        }
        .buttonStyle(.plain)
        .onHoverTracking { hovering in
            withAnimation(NookDesign.Motion.quick) { isNewTabHovering = hovering }
        }
    }
}
