import AppIntents

/// Phrases and the tile that appear in Shortcuts, Spotlight and Siri without any setup.
///
/// Must live in the app target (an `AppShortcutsProvider` in an extension isn't discovered).
/// Every phrase carries the app name, which Siri requires; the `\(.applicationName)` token also
/// resolves the app's spoken and display names.
struct NightstandShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LightTheLampIntent(),
            phrases: [
                "Light the lamp in \(.applicationName)",
                "Light the \(.applicationName) lamp",
                "Goodnight \(.applicationName)",
                "Start my night in \(.applicationName)",
            ],
            shortTitle: "Light the Lamp",
            systemImageName: "light.beacon.max.fill"
        )
    }

    /// Lamp gold: the shortcut is the light.
    static var shortcutTileColor: ShortcutTileColor { .yellow }
}
