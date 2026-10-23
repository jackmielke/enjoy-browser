// Licensed under GPL-3.0. See LICENSE.
//
//  WindowView.swift
//  Nook
//
//  Created by Maciek Bagiński on 30/07/2025.
//  Updated by Aether Aurelia on 15/11/2025.
//

import AppKit
import SwiftUI
import NookDesign
import NookTabsCore
import NookWeb
import NookUI

/// Main window view that orchestrates the browser UI layout
struct WindowView: View {
    @EnvironmentObject var browserManager: BrowserManager
    @Environment(TabsController.self) private var tabs
    @Environment(BrowserWindowState.self) private var windowState
    @Environment(CommandPalette.self) private var commandPalette
    @Environment(WindowRegistry.self) private var windowRegistry
    @Environment(AIService.self) private var aiService
    @Environment(TabOrganizerManager.self) private var tabOrganizerManager
    @Environment(\.nookSettings) var nookSettings
    @Environment(\.openSettings) private var openSettings
    @StateObject private var hoverSidebarManager = HoverSidebarManager()
    /// Tabs at the top with auto-hide: whether the tab bar is slid in.
    @State private var tabBarRevealed = false
    @State private var tabBarHide: Task<Void, Never>?

    private var horizontalTabs: Bool { nookSettings.tabLayout == .topOfWindow && !windowState.isIncognito }
    private var floatingTabBar: Bool { horizontalTabs && nookSettings.autoHideTabBar }
    /// The docked sidebar is on screen: toggled on, and tabs are not at the top.
    private var sidebarShown: Bool { windowState.isSidebarVisible && !horizontalTabs }
    @Environment(\.colorScheme) var colorScheme

    var body: some View {
        ZStack {
            WindowBackground()
                .contextMenu {
                    Button("Space Settings...") {
                        SettingsNavigation.shared.currentSettingsTab = .spaces
                        openSettings()
                    }
                    .disabled(windowState.spaceID.flatMap { tabs.space($0) } == nil)
                }

            VStack(spacing: 0) {
                if horizontalTabs && !floatingTabBar {
                    TopTabStrip()
                        .environment(commandPalette)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                SidebarWebViewStack()
            }
            .animation(NookDesign.Motion.standard, value: horizontalTabs && !floatingTabBar)

            if floatingTabBar {
                FloatingTabBar()
            }

            // Hover-reveal Sidebar overlay (slides in over web content)
            SidebarHoverOverlayView()
                .environmentObject(hoverSidebarManager)
                .environment(windowState)

            CommandPaletteView()
            DialogView()

            // Peek overlay for external link previews
            PeekOverlayView()

            // Find bar - always rendered (24/7), visibility controlled via opacity
            FindBarView(findManager: browserManager.findManager)
                .zIndex(10000)

        }
        // The window buttons sit in the sidebar's header, so they come and go with it.
        .background(TrafficLights(visible: horizontalTabs
            ? (!floatingTabBar || tabBarRevealed)
            : (windowState.isSidebarVisible || hoverSidebarManager.isOverlayVisible)))
        .overlayPreferenceValue(DownloadsButtonAnchorKey.self) { anchor in
            DownloadFlightOverlay(target: anchor)
                .zIndex(8000)
        }
        // In-window, not a panel; see ExtensionLibraryOverlay.
        .overlayPreferenceValue(ExtensionLibraryAnchorKey.self) { anchor in
            ExtensionLibraryOverlay(anchor: anchor)
                .zIndex(9000)
        }
        .overlayPreferenceValue(FavoritePreviewAnchorKey.self) { anchor in
            FavoritePreviewOverlay(anchor: anchor)
                .zIndex(7000)
        }
        // System notification toasts - top trailing corner
        .overlay(alignment: .topTrailing) {
            VStack(spacing: 8) {
                // Tab closure toast
                if browserManager.showTabClosureToast && browserManager.tabClosureToastCount > 0 {
                    TabClosureToast()
                }

                // Copy URL toast
                if windowState.isShowingCopyURLToast {
                    CopyURLToast(title: windowState.copyToastText)
                        .environment(windowState)
                }
                
                // Shortcut conflict toast
                if windowState.isShowingShortcutConflictToast,
                   let conflictInfo = windowState.shortcutConflictInfo
                {
                    ShortcutConflictToast(
                        shortcut: conflictInfo.keyCombination.displayString,
                        websiteName: conflictInfo.websiteName,
                        nookActionName: conflictInfo.nookActionName
                    )
                        .environment(windowState)
                }
            }
            .padding(10)
            // Animate toast insertions/removals
            .animation(.smooth(duration: 0.25), value: browserManager.showTabClosureToast)
            .animation(.smooth(duration: 0.25), value: windowState.isShowingCopyURLToast)
            .animation(.smooth(duration: 0.25), value: windowState.isShowingShortcutConflictToast)
        }
        // Zoom control popup - separate from system toasts
        .overlay(alignment: .topTrailing) {
            if browserManager.shouldShowZoomPopup {
                ZoomPopupView(
                    zoomManager: browserManager.zoomManager,
                    onZoomIn: { browserManager.zoomInCurrentTab() },
                    onZoomOut: { browserManager.zoomOutCurrentTab() },
                    onZoomReset: { browserManager.resetZoomCurrentTab() },
                    onDismiss: { browserManager.shouldShowZoomPopup = false }
                )
                .transition(.scale(scale: 0.0, anchor: .top))
                .animation(.spring(response: 0.5, dampingFraction: 0.8), value: browserManager.shouldShowZoomPopup)
                .onTapGesture {
                    browserManager.shouldShowZoomPopup = false
                }
                .padding(10)
            }
        }
        // Lifecycle management
        .onAppear {
            browserManager.openSettingsAction = openSettings
            hoverSidebarManager.attach(browserManager: browserManager)
            hoverSidebarManager.windowRegistry = windowRegistry
            hoverSidebarManager.nookSettings = nookSettings
            hoverSidebarManager.start()
            applyAccent(spaceLook)
        }
        .onDisappear {
            hoverSidebarManager.stop()
        }
        // Handle shortcut conflict notifications
        .onReceive(NotificationCenter.default.publisher(for: .shortcutConflictDetected)) { notification in
            if let conflictInfo = notification.userInfo?["conflictInfo"] as? ShortcutConflictInfo,
               conflictInfo.windowId == windowState.id {
                windowState.shortcutConflictInfo = conflictInfo
                windowState.isShowingShortcutConflictToast = true
                
                // Auto-dismiss after 1.5 seconds (slightly longer than the 1s timeout)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    if windowState.shortcutConflictInfo?.timestamp == conflictInfo.timestamp {
                        windowState.isShowingShortcutConflictToast = false
                    }
                }
            }
        }
        // Handle shortcut conflict dismissal
        .onReceive(NotificationCenter.default.publisher(for: .shortcutConflictDismissed)) { notification in
            if let windowId = notification.userInfo?["windowId"] as? UUID,
               windowId == windowState.id {
                windowState.isShowingShortcutConflictToast = false
            }
        }
        // The app-wide accent follows the active window's space.
        // Immediate, so the colour changes in the same frame as the page and URL.
        .onChange(of: spaceLook) { _, look in applyAccent(look) }
        .onChange(of: windowRegistry.activeWindowId) { _, _ in applyAccent(spaceLook) }
        // Handle organize tabs notification from keyboard shortcut manager
        .onReceive(NotificationCenter.default.publisher(for: .organizeTabsRequested)) { _ in
            guard windowRegistry.activeWindow?.id == windowState.id,
                  let spaceID = windowState.spaceID else { return }
            Task {
                await tabOrganizerManager.organizeTabs(in: spaceID, using: tabs)
            }
        }
        .environmentObject(browserManager)
        .environmentObject(browserManager.gradientColorManager)
        .environmentObject(browserManager.splitManager)
        .environmentObject(hoverSidebarManager)
        .preferredColorScheme(resolvedColorScheme)
    }

    /// Accent of the space this window shows; nil for private windows, which keep their own look.
    private struct SpaceLook: Equatable {
        let accentHex: String
        let theme: SpaceTheme?
    }

    private var spaceLook: SpaceLook? {
        guard !windowState.isIncognito, let spaceID = windowState.spaceID,
              let space = tabs.space(spaceID) else { return nil }
        return SpaceLook(accentHex: space.accentHex, theme: space.theme)
    }

    private func applyAccent(_ look: SpaceLook?) {
        guard let look, windowRegistry.activeWindowId == windowState.id else { return }
        browserManager.gradientColorManager.setImmediate(SpaceGradient.accent(hex: look.accentHex), theme: look.theme)
    }

    private var resolvedColorScheme: ColorScheme? {
        switch nookSettings.appearanceMode {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil  // Follow system appearance
        }
    }

    // MARK: - Layout Components

    @ViewBuilder
    private func WindowBackground() -> some View {
        // Private windows keep the neutral incognito accent, never the space's color.
        let accent = windowState.isIncognito ? SpaceGradient.incognito.primaryColor : browserManager.gradientColorManager.accentColor
        let isActive = windowRegistry.activeWindowId == windowState.id

        browserManager.gradientColorManager.containerGradient(accent: accent, isActive: isActive, themed: !windowState.isIncognito)
            // Private windows tint all chrome so they are never mistaken for a regular window.
            .overlay(windowState.isIncognito ? NookDesign.Surface.privateTint : Color.clear)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .backgroundDraggable()
            .environment(windowState)
            .animation(NookDesign.Motion.standard, value: isActive)
    }

    /// The auto-hiding tab bar: a thin hot zone along the top edge slides it in over the page,
    /// and it slides out a moment after the pointer leaves. Offset and opacity only, never a
    /// layout change, so the page underneath never jumps.
    @ViewBuilder
    private func FloatingTabBar() -> some View {
        let accent = browserManager.gradientColorManager.accentColor
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                Color.clear
                    .frame(height: NookDesign.Spacing.xs)
                    .contentShape(Rectangle())
                    .onHoverTracking { if $0 { revealTabBar() } }
                TopTabStrip()
                    .environment(commandPalette)
                    .background(browserManager.gradientColorManager.containerGradient(accent: accent, isActive: true))
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(NookDesign.Surface.hairline).frame(height: NookDesign.Size.hairlineWidth)
                    }
                    .nookElevation(tabBarRevealed ? .floating : .flat)
                    .offset(y: tabBarRevealed ? 0 : -NookDesign.Spacing.sidebarTop - NookDesign.Spacing.lg)
                    .opacity(tabBarRevealed ? 1 : 0)
                    .allowsHitTesting(tabBarRevealed)
                    .onHoverTracking { hovering in
                        if hovering { revealTabBar() } else { scheduleTabBarHide() }
                    }
            }
            Spacer(minLength: 0)
        }
        .animation(NookDesign.Motion.standard, value: tabBarRevealed)
        .zIndex(5000)
    }

    private func revealTabBar() {
        tabBarHide?.cancel()
        tabBarRevealed = true
    }

    private func scheduleTabBarHide() {
        tabBarHide?.cancel()
        tabBarHide = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            tabBarRevealed = false
        }
    }

    @ViewBuilder
    private func SidebarWebViewStack() -> some View {
        let aiVisible = windowState.isSidebarAIChatVisible
        let aiAppearsOnTrailingEdge = nookSettings.sidebarPosition == .left
        let sidebarVisible = sidebarShown
        let sidebarOnRight = nookSettings.sidebarPosition == .right
        let sidebarOnLeft = nookSettings.sidebarPosition == .left
        let bordered = !nookSettings.hideWebContentBorder

        HStack(spacing: 0) {
            if aiAppearsOnTrailingEdge {
                SpacesSidebar()
                WebContent()
                if aiVisible {
                    AISidebar()
                }
            } else {
                if aiVisible {
                    AISidebar()
                }
                WebContent()
                SpacesSidebar()
            }
        }
        // Apply padding similar to regular sidebar: remove padding when sidebar/AI is visible on that side
        // When sidebar is on left, AI appears on right (trailing); when sidebar is on right, AI appears on left (leading)
        .padding(.trailing, !bordered || (sidebarVisible && sidebarOnRight) || (aiVisible && sidebarOnLeft) ? 0 : 8)
        .padding(.leading, !bordered || (sidebarVisible && sidebarOnLeft) || (aiVisible && sidebarOnRight) ? 0 : 8)
    }

    @ViewBuilder
    private func SpacesSidebar() -> some View {
        if sidebarShown {
            SpacesSideBarView()
                .frame(width: windowState.sidebarWidth)
                .overlay(alignment: nookSettings.sidebarPosition == .left ? .trailing : .leading) {
                    SidebarResizeView()
                        .frame(maxHeight: .infinity)
                        .environmentObject(browserManager)
                        .environment(windowState)
                        .zIndex(2000)
                        .environment(windowState)
                }
                .environmentObject(browserManager)
                .environment(windowState)
                .environment(commandPalette)
                .environmentObject(browserManager.gradientColorManager)
        }
    }

    @ViewBuilder
    private func WebContent() -> some View {
        let cornerRadius: CGFloat = {
            return 8
        }()
        
        let hasTopBar = nookSettings.topBarAddressView
        let bordered = !nookSettings.hideWebContentBorder

        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                if bordered {
                    WebsiteLoadingIndicator()
                        .zIndex(3000)
                }

                if hasTopBar {
                    TopBarView()
                        .environmentObject(browserManager)
                        .environment(windowState)
                        .zIndex(2500)
                }

                WebsiteView()
                    .zIndex(2000)
            }

            // Shadow shape positioned behind both top bar and webview
            // The webview will block the bottom shadow, leaving only top/left/right shadows visible
            if hasTopBar && bordered {
                UnevenRoundedRectangle(
                    topLeadingRadius: cornerRadius + 1,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: cornerRadius + 1,
                    style: .continuous
                )
                .frame(height: TopBarMetrics.height)
                .frame(maxWidth: .infinity)
                .offset(y: 8)
                .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 0)
                .allowsHitTesting(false)
                .zIndex(-1)
            }

            // No inset to sit in, so it floats over the page's top edge.
            if !bordered {
                WebsiteLoadingIndicator()
                    .allowsHitTesting(false)
            }
        }
        .overlay {
            if aiService.isExecutingTools {
                ToolExecutionGlowView()
                    .transition(.opacity.animation(.easeInOut(duration: 0.3)))
                    .allowsHitTesting(false)
            }
        }
        .padding(.bottom, bordered ? 8 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func AISidebar() -> some View {
        let handleAlignment: Alignment = nookSettings.sidebarPosition == .left ? .leading : .trailing
        
        DevPanelColumn()
            .frame(width: windowState.aiSidebarWidth)
            .overlay(alignment: handleAlignment) {
                AISidebarResizeView()
                    .frame(maxHeight: .infinity)
                    .environmentObject(browserManager)
                    .environment(windowState)
            }
            .transition(
                .move(edge: nookSettings.sidebarPosition == .left ? .trailing : .leading)
                .combined(with: .opacity)
            )
            .environmentObject(browserManager)
            .environment(windowState)
            .environment(nookSettings)
    }

    private func websiteColumnClipShape(cornerRadius: CGFloat, hasTopBar: Bool) -> AnyShape {
        if hasTopBar {
            return AnyShape(UnevenRoundedRectangle(
                topLeadingRadius: 0,
                bottomLeadingRadius: cornerRadius,
                bottomTrailingRadius: cornerRadius,
                topTrailingRadius: 0,
                style: .continuous
            ))
        } else {
            return AnyShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }
}

private struct TrafficLights: NSViewRepresentable {
    let visible: Bool

    func makeNSView(context: Context) -> TrafficLightsView { TrafficLightsView() }
    func updateNSView(_ view: TrafficLightsView, context: Context) { view.visible = visible }
}

/// The only code that shows or hides the window buttons. Leaving full screen paints a frame with
/// them at the bare inset before the toolbar is back, so they stay hidden until the exit ends.
private final class TrafficLightsView: NSView {
    var visible = true {
        didSet { if visible != oldValue { apply() } }
    }
    private var exitingFullScreen = false
    private var observers: [any NSObjectProtocol] = []

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        guard let window else { return }
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSWindow.willExitFullScreenNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.setExiting(true) }
            },
            center.addObserver(forName: NSWindow.didExitFullScreenNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.setExiting(false) }
            },
        ]
        apply()
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    private func setExiting(_ exiting: Bool) {
        exitingFullScreen = exiting
        apply()
    }

    /// Fades the buttons with the chrome they sit in (the sidebar, or the auto-hiding tab bar
    /// sliding in) instead of popping. Full-screen exit still hides them at once.
    private func apply() {
        let shown = visible && !exitingFullScreen
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton]
            .compactMap { window?.standardWindowButton($0) }
        guard window?.isVisible == true, !exitingFullScreen else {
            buttons.forEach { $0.alphaValue = 1; $0.isHidden = !shown }
            return
        }
        if shown {
            buttons.forEach { if $0.isHidden { $0.alphaValue = 0; $0.isHidden = false } }
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NookDesign.Motion.standardDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            buttons.forEach { $0.animator().alphaValue = shown ? 1 : 0 }
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                // A show that arrived during the fade wins.
                guard let self, !(self.visible && !self.exitingFullScreen) else { return }
                buttons.forEach { $0.isHidden = true; $0.alphaValue = 1 }
            }
        }
    }
}
