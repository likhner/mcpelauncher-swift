import SwiftUI

enum SettingsTab: String {
    case general
    case versions
    case mods
    case worlds

    var title: String {
        switch self {
        case .general:
            return "General"
        case .versions:
            return "Versions"
        case .mods:
            return "Mods"
        case .worlds:
            return "Worlds"
        }
    }
}

struct SettingsRootView: View {
    @ObservedObject var model: LauncherViewModel

    @AppStorage(LauncherPreferences.selectedSettingsTabKey)
    private var selectedTab = SettingsTab.general

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(SettingsTab.general.title, systemImage: "gearshape", value: SettingsTab.general) {
                SettingsView(model: model)
            }
            Tab(SettingsTab.versions.title, systemImage: "shippingbox", value: SettingsTab.versions) {
                VersionsSettingsView(model: model)
            }
            Tab(SettingsTab.mods.title, systemImage: "puzzlepiece.extension", value: SettingsTab.mods) {
                ModsSettingsView(model: model)
            }
            Tab(SettingsTab.worlds.title, systemImage: "globe", value: SettingsTab.worlds) {
                WorldsSettingsView(model: model)
            }
        }
    }
}
