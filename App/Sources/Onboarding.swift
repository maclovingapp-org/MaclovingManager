import MaclovingKit
import MaclovingOnboarding
import SwiftUI

/// Macloving's first-run pages: what it does and where things are.
enum MaclovingWelcome {
    /// The app's type in the template: Instrument Serif titles, Inter for the rest.
    @MainActor static var style: OnboardingStyle {
        var style = OnboardingStyle()
        style.titleFont = .display(.largeTitle)
        style.messageFont = .app(.title3)
        style.itemTitleFont = .app(.headline)
        style.bodyFont = .app(.body)
        style.noteFont = .app(.callout)
        style.keyFont = .app(.title2, weight: .medium)
        // The app's own readable greys and its blue, in place of the template's system ones.
        style.secondaryText = Palette.secondaryText
        style.accent = Palette.welcomeIcon
        style.primaryButton = OnboardingButtonStyle { button in
            button.label
                .font(.app(.body, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(minHeight: 32)
                .background(Palette.accentFill, in: .capsule)
                .overlay { Capsule().fill(.black.opacity(button.isPressed ? 0.15 : 0)) }
                .contentShape(.capsule)
        }
        return style
    }

    @MainActor @OnboardingBuilder
    static func pages() -> [OnboardingPage] {
        OnboardingPage.welcome(
            title: "Welcome to Macloving",
            message: "Find, install and update every Macloving app from one window. They're all free, with no account.",
            items: [
                OnboardingItem(symbol: "square.and.arrow.down", title: "One-click installs",
                               detail: "Apps go into your Applications folder, ready to open."),
                OnboardingItem(symbol: "arrow.down.circle", title: "Updates in one place",
                               detail: "See what has a newer version and update it all at once."),
                OnboardingItem(symbol: "trash", title: "Clean removal",
                               detail: "Removed apps go to the Trash. Your documents stay put."),
            ]
        )
        OnboardingPage.done(
            title: "You're ready",
            items: [
                OnboardingItem(symbol: "sparkles", title: "Discover", detail: "New releases and collections of apps that go well together."),
                OnboardingItem(symbol: "macwindow", title: "My Apps", detail: "What's on this Mac, how much space it takes and when you last opened it."),
                OnboardingItem(symbol: "questionmark.circle", title: "Help menu", detail: "Open this welcome again any time."),
            ],
            finishTitle: "Start Browsing"
        )
    }
}
