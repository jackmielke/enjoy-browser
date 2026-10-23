// Licensed under GPL-3.0. See LICENSE.
import SwiftUI
import NookTabsCore
import NookWeb

/// Split view per window. Pairs live on `BrowserWindowState.splits` (item ids, saved with the
/// window); the shown pair is the one holding the selection, and the active side is whichever pane the window selects. Only the drag preview state is
/// kept here.
@MainActor
final class SplitViewManager: ObservableObject {
    enum Side { case left, right }

    /// Where a tab dropped on the page goes: a side for a side-by-side split, top or bottom for
    /// a stacked one. Top and bottom map to the first and second pane.
    enum DropEdge: CaseIterable {
        case left, right, top, bottom

        var side: Side { self == .left || self == .top ? .left : .right }
        var vertical: Bool { self == .top || self == .bottom }
    }

    /// A read-only snapshot of one window's split and preview state.
    struct WindowSplitState {
        var isSplit: Bool = false
        var leftTabId: UUID? = nil
        var rightTabId: UUID? = nil
        var dividerFraction: CGFloat = 0.5
        var isPreviewActive: Bool = false
        var previewEdge: DropEdge? = nil
        var activeSide: Side? = nil
        var dragLocation: CGPoint? = nil
    }

    private struct Preview {
        var isActive = false
        var edge: DropEdge?
        var dragLocation: CGPoint?
    }

    weak var browserManager: BrowserManager?

    @Published private var previews: [UUID: Preview] = [:]

    init(browserManager: BrowserManager? = nil) {
        self.browserManager = browserManager
    }

    private func window(_ windowId: UUID) -> BrowserWindowState? {
        browserManager?.windowRegistry?.windows[windowId]
    }

    // MARK: - State

    func getSplitState(for windowId: UUID) -> WindowSplitState {
        let preview = previews[windowId] ?? Preview()
        var state = WindowSplitState(
            isPreviewActive: preview.isActive, previewEdge: preview.edge, dragLocation: preview.dragLocation)
        guard let window = window(windowId), let split = window.split else { return state }
        state.isSplit = true
        state.leftTabId = split.leftItemID
        state.rightTabId = split.rightItemID
        state.dividerFraction = CGFloat(split.fraction)
        state.activeSide = side(for: window.selectedItemID, in: split)
        return state
    }

    func isSplit(for windowId: UUID) -> Bool { window(windowId)?.split != nil }
    func leftTabId(for windowId: UUID) -> UUID? { window(windowId)?.split?.leftItemID }
    func rightTabId(for windowId: UUID) -> UUID? { window(windowId)?.split?.rightItemID }
    func dividerFraction(for windowId: UUID) -> CGFloat { CGFloat(window(windowId)?.split?.fraction ?? 0.5) }
    func isVertical(for windowId: UUID) -> Bool { window(windowId)?.split?.vertical ?? false }
    /// Every pane of the shown group, first to last; empty outside a split.
    func paneIDs(for windowId: UUID) -> [UUID] { window(windowId)?.split?.itemIDs ?? [] }

    /// The narrowest a pane may be dragged, as a share of the split.
    static let minimumFraction = 0.2

    /// Moves the shown pair's divider. `save` writes the window record (at the end of a drag).
    func setDividerFraction(_ fraction: CGFloat, for windowId: UUID, save: Bool) {
        guard let window = window(windowId), var split = window.split else { return }
        split.fraction = Double(min(1 - Self.minimumFraction, max(Self.minimumFraction, fraction)))
        guard split != window.split else { return }
        window.split = split
        window.refreshCompositor()
        if save { browserManager?.tabs.mirror(window) }
    }

    /// Flips the shown pair between side by side and stacked.
    func toggleOrientation(in window: BrowserWindowState) {
        guard var split = window.split else { return }
        split.vertical.toggle()
        window.split = split
        browserManager?.tabs.mirror(window)
        window.refreshCompositor()
    }
    func activeSide(for windowId: UUID) -> Side? { getSplitState(for: windowId).activeSide }

    func side(for itemID: UUID, in windowId: UUID) -> Side? {
        window(windowId)?.split.flatMap { side(for: itemID, in: $0) }
    }

    private func side(for itemID: UUID?, in split: SplitRecord) -> Side? {
        switch itemID {
        case split.leftItemID: return .left
        case split.rightItemID: return .right
        default: return nil
        }
    }

    // MARK: - Entering and Leaving

    /// Starts a new pair of `itemID` and `targetID`, leaving the window's other pairs alone.
    /// Either tab leaves the pair it was in. The target becomes the selection.
    func addPair(_ itemID: UUID, with targetID: UUID, placeOn side: Side, in window: BrowserWindowState) {
        guard let tabs = browserManager?.tabs, itemID != targetID,
              tabs.item(itemID) != nil, tabs.item(targetID) != nil else { return }
        window.splits.removeAll { $0.contains(itemID) || $0.contains(targetID) }
        let (left, right) = side == .left ? (itemID, targetID) : (targetID, itemID)
        window.splits.append(SplitRecord(leftItemID: left, rightItemID: right, fraction: 0.5))
        loadPanes(of: window, pair: window.splits.last)
        if window.selectedItemID == targetID {
            tabs.mirror(window)
            window.refreshCompositor()
        } else {
            tabs.select(targetID, in: window)
        }
    }

    /// Adds `itemID` to the group holding `targetID`, at the start (`.left`) or the end, taking
    /// it out of any other group. A full group, or a target in none, starts a pair instead.
    func addToGroup(_ itemID: UUID, joining targetID: UUID, placeOn side: Side, in window: BrowserWindowState) {
        guard let tabs = browserManager?.tabs, itemID != targetID, tabs.item(itemID) != nil,
              let group = window.splitPair(containing: targetID) else {
            return addPair(itemID, with: targetID, placeOn: side, in: window)
        }
        var ids = group.itemIDs.filter { $0 != itemID }
        guard ids.count < SplitRecord.maxPanes else {
            return addPair(itemID, with: targetID, placeOn: side, in: window)
        }
        if side == .left { ids.insert(itemID, at: 0) } else { ids.append(itemID) }
        guard let joined = group.with(itemIDs: ids) else { return }
        window.splits.removeAll { $0 == group }
        // A group the item left keeps its other panes.
        window.splits = window.splits.compactMap { $0.contains(itemID) ? $0.removing(itemID) : $0 }
        window.splits.append(joined)
        loadPanes(of: window, pair: joined)
        if window.selectedItemID == itemID {
            tabs.mirror(window)
            window.refreshCompositor()
        } else {
            tabs.select(itemID, in: window)
        }
    }

    /// Moves a pane along its group; a pair swaps sides. The panes keep their pages.
    func movePane(_ itemID: UUID, by offset: Int, in window: BrowserWindowState) {
        guard let group = window.splitPair(containing: itemID),
              let index = group.itemIDs.firstIndex(of: itemID) else { return }
        let target = min(max(index + offset, 0), group.itemIDs.count - 1)
        guard target != index else { return }
        var ids = group.itemIDs
        ids.swapAt(index, target)
        guard var moved = group.with(itemIDs: ids),
              let i = window.splits.firstIndex(of: group) else { return }
        // A pair's divider follows the pane it framed.
        if ids.count == 2 { moved.fraction = 1 - group.fraction }
        window.splits[i] = moved
        browserManager?.tabs.mirror(window)
        window.refreshCompositor()
    }

    /// Takes one pane out of the shown group; a pair separates as a whole.
    func removeFromGroup(_ itemID: UUID, in window: BrowserWindowState) {
        guard let group = window.splitPair(containing: itemID) else { return }
        guard group.itemIDs.count > 2, let rest = group.removing(itemID) else {
            return separate(pairContaining: itemID, in: window)
        }
        let selected = window.selectedItemID
        window.splits.removeAll { $0 == group }
        window.splits.append(rest)
        if selected == itemID, let tabs = browserManager?.tabs {
            tabs.select(rest.leftItemID, in: window)
        } else {
            browserManager?.tabs.mirror(window)
            window.refreshCompositor()
        }
    }

    /// Puts `itemID` on `side`. Outside a split it pairs with the window's selection, which stays
    /// selected; inside a split it replaces that pane and becomes the selection.
    /// `vertical` (a drop on the page's top or bottom) also sets the split's orientation.
    func enterSplit(with itemID: UUID, placeOn side: Side = .right, vertical: Bool? = nil, in window: BrowserWindowState) {
        guard let tabs = browserManager?.tabs, tabs.item(itemID) != nil else { return }
        if var split = window.split {
            switch side {
            case .left: split.leftItemID = itemID
            case .right: split.rightItemID = itemID
            }
            if let vertical { split.vertical = vertical }
            guard Set(split.itemIDs).count == split.itemIDs.count else { return }
            window.split = split
            loadPanes(of: window)
            tabs.select(itemID, in: window)
            return
        }
        guard let current = window.selectedItemID, current != itemID else { return }
        let (left, right) = side == .left ? (itemID, current) : (current, itemID)
        window.split = SplitRecord(leftItemID: left, rightItemID: right, fraction: 0.5, vertical: vertical ?? false)
        loadPanes(of: window)
        // Selecting again saves the window record with its new split.
        tabs.select(current, in: window)
    }

    /// A pane shows its page, so the sidebar gives it back first.
    private func loadPanes(of window: BrowserWindowState, pair: SplitRecord? = nil) {
        guard let bm = browserManager, let split = pair ?? window.split else { return }
        for id in split.itemIDs {
            bm.exitSidebarPiP(showing: id)
            if let session = bm.tabs.ensureSession(for: id) {
                PiPManager.shared.leaveAutomatic(session)
                bm.compositorManager.load(session)
            }
        }
    }

    /// Leaves the split. When the window selects a pane, the kept side becomes the selection.
    func exitSplit(keep side: Side, for windowId: UUID) {
        guard let window = window(windowId), let split = window.split else { return }
        let showsPane = self.side(for: window.selectedItemID, in: split) != nil
        window.split = nil
        let kept = side == .left ? split.leftItemID : split.rightItemID
        if showsPane, let tabs = browserManager?.tabs, tabs.item(kept) != nil {
            tabs.select(kept, in: window)
        } else {
            // No selection change to save the record, so save it here.
            browserManager?.tabs.mirror(window)
            window.refreshCompositor()
        }
    }

    /// Ends the split and keeps both tabs open. The active pane stays selected.
    func separate(in window: BrowserWindowState) {
        exitSplit(keep: activeSide(for: window.id) ?? .left, for: window.id)
    }

    /// Ends the pair holding `itemID`. A pair not on screen just goes; the shown one separates
    /// as above.
    func separate(pairContaining itemID: UUID, in window: BrowserWindowState) {
        guard let pair = window.splitPair(containing: itemID) else { return }
        if pair == window.split { return separate(in: window) }
        window.splits.removeAll { $0 == pair }
        browserManager?.tabs.mirror(window)
        window.refreshCompositor()
    }

    func cleanupWindow(_ windowId: UUID) {
        previews.removeValue(forKey: windowId)
    }

    // MARK: - Preview During Drag-Over

    func beginPreview(edge: DropEdge?, for windowId: UUID) {
        previews[windowId, default: Preview()].isActive = true
        previews[windowId]?.edge = edge
        window(windowId)?.refreshCompositor()
    }

    func updatePreviewEdge(_ edge: DropEdge?, for windowId: UUID) {
        guard previews[windowId]?.isActive == true, previews[windowId]?.edge != edge else { return }
        previews[windowId]?.edge = edge
    }

    func updateDragLocation(_ location: CGPoint?, for windowId: UUID) {
        previews[windowId, default: Preview()].dragLocation = location
    }

    func dragLocation(for windowId: UUID) -> CGPoint? {
        previews[windowId]?.dragLocation
    }

    func endPreview(cancel: Bool, for windowId: UUID) {
        previews[windowId] = Preview()
        window(windowId)?.refreshCompositor()
    }
}
