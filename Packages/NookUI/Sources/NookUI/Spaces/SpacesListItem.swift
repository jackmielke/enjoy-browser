// Licensed under GPL-3.0. See LICENSE.
//
//  SpacesListItem.swift
//  Nook
//
//  Created by Maciek Bagiński on 04/08/2025.
//  Refactored by Aether on 15/11/2025.
//

import SwiftUI
import NookDesign
import NookTabsCore
import NookWeb

struct SpacesListItem: View {
    @Environment(TabsController.self) private var tabs
    @Environment(BrowserWindowState.self) private var windowState

    let space: SpaceRecord
    let isActive: Bool
    let isFaded: Bool
    let onHoverChange: ((Bool) -> Void)?

    @State private var isHovering: Bool = false
    @Environment(\.tabActions) private var actions

    @State private var quickEdit = SpaceQuickEdit.shared

    // A tight hit target so the 28pt default icon-button padding doesn't push the dots apart;
    // an icon needs a little more room than a dot.
    private var buttonSize: CGFloat { space.chosenIcon == nil ? NookDesign.Spacing.xl : NookDesign.Size.rowButton + NookDesign.Spacing.xxs }

    init(
        space: SpaceRecord,
        isActive: Bool,
        isFaded: Bool,
        onHoverChange: ((Bool) -> Void)? = nil
    ) {
        self.space = space
        self.isActive = isActive
        self.isFaded = isFaded
        self.onHoverChange = onHoverChange
    }

    var body: some View {
        Button {
            Haptics.alignment()
            withAnimation(NookDesign.Motion.standard) {
                tabs.setSpace(space.id, in: windowState)
            }
        } label: {
            SpaceIconGlyph(space: space, isActive: isActive)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(NookIconButtonStyle(size: buttonSize))
        .layoutPriority(isActive ? 1 : 0)
        .opacity(isFaded ? 0.3 : 1.0)
        .onHoverTracking { hovering in
            isHovering = hovering
            onHoverChange?(hovering)
        }
        .popover(isPresented: Binding(
            get: { quickEdit.isOpen(space.id, in: windowState.id) },
            set: { if !$0, quickEdit.spaceID == space.id { quickEdit.spaceID = nil } }
        ), arrowEdge: .top) {
            SpaceQuickEditor(spaceID: space.id)
                .environment(tabs)
        }
        .contextMenu {
            SpaceContextMenu(
                space: space,
                canDelete: tabs.switchableSpaces(for: windowState).count > 1,
                onOpenSettings: { actions?.openSpaceSettings() },
                onDeleteSpace: { tabs.deleteSpace(space.id) }
            )
            .environment(tabs)
            .environment(\.tabActions, actions)
        }
    }
}
