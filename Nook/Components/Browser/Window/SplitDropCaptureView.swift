// Licensed under GPL-3.0. See LICENSE.
import AppKit
import WebKit

final class SplitDropCaptureView: NSView {
    weak var browserManager: BrowserManager?
    weak var splitManager: SplitViewManager?
    var windowId: UUID?
    private var isDragActive: Bool = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        // Accept plain text drags (UUID string for a Tab)
        registerForDraggedTypes([.nookTabItem, .string])
        // Transparent to normal mouse events; only DnD uses these callbacks
        isHidden = false
    }

    // Only intercept events during an active drag; otherwise pass through
    override func hitTest(_ point: NSPoint) -> NSView? { 
        // Return nil to pass through all mouse events when not dragging
        // This allows right-clicks to reach the webview below for context menus
        return isDragActive ? self : nil 
    }
    
    // Override acceptsFirstResponder to prevent this view from intercepting events
    override var acceptsFirstResponder: Bool { false }

    // MARK: - Dragging
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        isDragActive = true
        updatePreview(sender)
        updateDragLocation(sender)
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        isDragActive = true
        updateDragLocation(sender)
        updatePreview(sender)
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        isDragActive = false
        if let windowId {
            splitManager?.updateDragLocation(nil, for: windowId)
            splitManager?.endPreview(cancel: true, for: windowId)
        }
        // Signal UI to clear any drag-hiding state even on invalid drops
        NotificationCenter.default.post(name: .tabDragDidEnd, object: nil)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let bm = browserManager, let sm = splitManager, let windowId else { return false }
        let pb = sender.draggingPasteboard
        // Try to read NookDragItem first, fall back to plain string UUID
        let tabId: UUID? = {
            if let item = NookDragItem.fromPasteboard(pb) { return item.tabId }
            if let idString = pb.string(forType: .string) { return UUID(uuidString: idString) }
            return nil
        }()
        guard let id = tabId else {
            // Invalid payload; clear any lingering drag UI state
            sm.updateDragLocation(nil, for: windowId)
            sm.endPreview(cancel: false, for: windowId)
            NotificationCenter.default.post(name: .tabDragDidEnd, object: nil)
            return false
        }
        guard bm.tabs.item(id) != nil else {
            sm.updateDragLocation(nil, for: windowId)
            sm.endPreview(cancel: false, for: windowId)
            NotificationCenter.default.post(name: .tabDragDidEnd, object: nil)
            return false
        }
        
        guard let edge = edgeForDrag(sender) else {
            sm.updateDragLocation(nil, for: windowId)
            sm.endPreview(cancel: false, for: windowId)
            return false
        }
        let dropSide = edge.side

        sm.updateDragLocation(nil, for: windowId)
        sm.endPreview(cancel: false, for: windowId)

        // Dropping a pane's own tab back on its place changes only the orientation.
        if let windowState = bm.windowRegistry?.windows[windowId] {
            let current = dropSide == .left ? sm.leftTabId(for: windowId) : sm.rightTabId(for: windowId)
            if sm.isSplit(for: windowId), current == id {
                if sm.isVertical(for: windowId) != edge.vertical { sm.toggleOrientation(in: windowState) }
            } else {
                sm.enterSplit(with: id, placeOn: dropSide, vertical: edge.vertical, in: windowState)
            }
        }
        // Cancel any in-progress sidebar/tab drag to prevent unintended reorder/removal
        DispatchQueue.main.async {
            NookDragSessionManager.shared.cancelDrag()
        }
        isDragActive = false
        return true
    }

    // MARK: - Helpers
    private func updatePreview(_ sender: NSDraggingInfo) {
        let edge = edgeForDrag(sender)
        guard let windowId, let sm = splitManager else { return }
        if sm.getSplitState(for: windowId).isPreviewActive {
            sm.updatePreviewEdge(edge, for: windowId)
        } else {
            sm.beginPreview(edge: edge, for: windowId)
        }
    }

    private func updateDragLocation(_ sender: NSDraggingInfo) {
        let loc = convert(sender.draggingLocation, from: nil)
        if let windowId {
            splitManager?.updateDragLocation(loc, for: windowId)
        }
    }

    /// The drop card under the pointer, from the same layout the overlay draws.
    private func edgeForDrag(_ sender: NSDraggingInfo) -> SplitViewManager.DropEdge? {
        let loc = convert(sender.draggingLocation, from: nil)
        // This view is not flipped; the layout's origin is top-left.
        let point = CGPoint(x: loc.x, y: isFlipped ? loc.y : bounds.height - loc.y)
        return SplitDropLayout.edge(at: point, in: bounds.size)
    }
}
