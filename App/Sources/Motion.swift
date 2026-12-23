import SwiftUI

/// Every animation the app authors, named once so the same interaction moves the same way everywhere.
///
/// Everything here is tap-, click- or hover-driven, so nothing overshoots: critically damped `.smooth` springs
/// (bounce is for motion the user threw, and nothing in this app is thrown). Glass controls keep the system's own
/// press response (`.interactive()`); these values never fake it.
///
/// Reduce Motion: the system tones down only its own motion, so every movement here has a replacement. Colour
/// and fill changes (hover, press) stay; scaling and sliding become a short crossfade or a jump.
enum Motion {
    /// Hover fills, borders and lifts fading in and out.
    static let hover = Animation.smooth(duration: 0.18)
    /// A pressed control returning to rest. Pressing down is instant (see `pressAnimation`).
    static let release = Animation.smooth(duration: 0.22)
    /// A popup opening over the window.
    static let present = Animation.smooth(duration: 0.32)
    /// A popup closing: quicker than it opened, so the window is usable again at once.
    static let dismiss = Animation.smooth(duration: 0.2)
    /// One piece of content replacing another in place: a story, a button's state.
    static let swap = Animation.smooth(duration: 0.3)
    /// Something moving to a new position: a strip scrolling to the next screenshot, page dots.
    static let move = Animation.smooth(duration: 0.4)
    /// Download progress: linear and about as long as the gap between updates, so the ring never stalls or jumps.
    static let progress = Animation.linear(duration: 0.15)
    /// The Reduce Motion replacement for anything that moves: a short crossfade, no travel.
    static let reduced = Animation.easeInOut(duration: 0.15)

    /// `animation`, or its Reduce Motion replacement. Pass `nil` as `reduced` to jump instead.
    static func motion(_ animation: Animation, reduceMotion: Bool, reduced: Animation? = Motion.reduced) -> Animation? {
        reduceMotion ? reduced : animation
    }

    /// Press feedback: instant on mouse down (feedback must arrive while the button is held), eased on release.
    static func pressAnimation(isPressed: Bool) -> Animation? {
        isPressed ? nil : release
    }

    /// `body` with `animation` run inside it, or without animation under Reduce Motion.
    static func withMotion<Result>(_ animation: Animation, reduceMotion: Bool, _ body: () throws -> Result) rethrows -> Result {
        try withAnimation(reduceMotion ? nil : animation, body)
    }
}

extension AnyTransition {
    /// A popup arriving from just above its resting place and settling, or a plain fade under Reduce Motion.
    /// It leaves with a fade only, so closing never draws the eye.
    static func popup(reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .scale(scale: 0.97, anchor: .top).combined(with: .offset(y: -6)).combined(with: .opacity),
            removal: .opacity
        )
    }

    /// One state of a control giving way to the next in the same spot (Get, progress, Open).
    static func stateSwap(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.9).combined(with: .opacity)
    }
}

extension View {
    /// Hover feedback with the app's hover timing. Applies only when `value` changes.
    func hoverAnimation<V: Equatable>(_ value: V) -> some View {
        animation(Motion.hover, value: value)
    }

    /// Press feedback: instant down, eased release.
    func pressAnimation(_ isPressed: Bool) -> some View {
        animation(Motion.pressAnimation(isPressed: isPressed), value: isPressed)
    }
}
