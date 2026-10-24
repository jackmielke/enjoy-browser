import SwiftUI

extension View {
    
    /// Sets the style of the page view within the current environment.
    public func pageViewStyle<S>(_ style: S) -> some View where S: PageViewStyle {
        self.environment(\.pageViewStyle, style)
    }
    
    /// Sets the orientation of the page view within the current environment.
    public func pageViewOrientation(_ axis: Axis) -> some View {
        self.environment(\.pageViewOrientation, axis)
    }
    
    /// Sets the spaces between pages, in points.
    ///
    /// This will only have effect on styles that support spacing, such as ``ScrollPageViewStyle``.
    public func pageViewSpacing(_ spacing: Double?) -> some View {
        self.environment(\.pageViewSpacing, spacing)
    }
    
    /// Specifies the visibility of the background of pages within this view.
    public func pageContentBackground(_ visibility: Visibility) -> some View {
        self.environment(\.contentBackground, visibility)
    }

    /// Nook: lets a swipe past the last page reveal `content` and, once released far enough,
    /// run `action`. `content` gets the reveal progress from 0 to 1 and whether a release now
    /// commits. `action` returns false when nothing was created, so the reveal springs back.
    public func pageViewTrailingReveal<V: View>(
        isEnabled: Bool = true,
        @ViewBuilder content: @escaping (_ progress: CGFloat, _ armed: Bool) -> V,
        action: @escaping () -> Bool
    ) -> some View {
        self.environment(\.pageViewTrailingReveal, isEnabled ? PageViewTrailingReveal(
            content: { AnyView(content($0, $1)) },
            action: action
        ) : nil)
    }
}

/// Nook: what a swipe past the last page shows, and what releasing it does.
public struct PageViewTrailingReveal {
    let content: (CGFloat, Bool) -> AnyView
    let action: () -> Bool
}

extension EnvironmentValues {
    
    struct StyleKey: EnvironmentKey {
        static var defaultValue: any PageViewStyle = PlainPageViewStyle()
    }
    
    var pageViewStyle: any PageViewStyle {
        get { self[StyleKey.self] }
        set { self[StyleKey.self] = newValue }
    }
    
    struct OrientationKey: EnvironmentKey {
        static var defaultValue: Axis = .horizontal
    }
    
    var pageViewOrientation: Axis {
        get { self[OrientationKey.self] }
        set { self[OrientationKey.self] = newValue }
    }
    
    struct SpacingKey: EnvironmentKey {
        static var defaultValue: Double? = nil
    }
    
    var pageViewSpacing: Double? {
        get { self[SpacingKey.self] }
        set { self[SpacingKey.self] = newValue }
    }
    
    struct ContentBackgroundVisibilityKey: EnvironmentKey {
        static var defaultValue: Visibility = .automatic
    }
    
    var contentBackground: Visibility {
        get { self[ContentBackgroundVisibilityKey.self] }
        set { self[ContentBackgroundVisibilityKey.self] = newValue }
    }
    
    struct TrailingRevealKey: EnvironmentKey {
        static var defaultValue: PageViewTrailingReveal? = nil
    }

    var pageViewTrailingReveal: PageViewTrailingReveal? {
        get { self[TrailingRevealKey.self] }
        set { self[TrailingRevealKey.self] = newValue }
    }

    struct NavigateActionKey: EnvironmentKey {
        static var defaultValue: PageViewNavigateAction = .default
    }
        
    /// Navigates the page view in the environment.
    public var navigatePageView: PageViewNavigateAction {
        get { self[NavigateActionKey.self] }
        set { self[NavigateActionKey.self] = newValue }
    }
    
    struct CanNavigateKey: EnvironmentKey {
        static var defaultValue = PageViewDirection()
    }
    
    /// A set of the currently allowed directions of travel.
    ///
    /// Check the set for a specific direction to to disable navigation UI elements.
    ///
    /// ```swift
    /// @Environment(\.canNavigatePageView) private var canNavigate
    ///
    /// var body: some View {
    ///     Button {
    ///         ...
    ///     } label: {
    ///         ...
    ///     }
    ///     .disabled(canNavigate.contains(direction) == false)
    /// }
    /// ```
    public var canNavigatePageView: PageViewDirection {
        get { self[CanNavigateKey.self] }
        set { self[CanNavigateKey.self] = newValue }
    }
}

