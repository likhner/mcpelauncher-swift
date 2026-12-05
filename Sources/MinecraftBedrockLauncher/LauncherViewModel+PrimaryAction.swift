import Foundation

extension LauncherViewModel {
    var isPurchaseRequired: Bool {
        guard credential != nil,
              downloadState.phase == .failed else {
            return false
        }
        return activeIssue == .minecraftNotOwned
    }

    var needsCredentialRefresh: Bool {
        guard credential != nil,
              downloadState.phase == .failed else {
            return false
        }
        return activeIssue == .googlePlayCredentialRequiresSignIn
    }

    var shouldFocusRuntime: Bool {
        !isRuntimeReady
            && !isRuntimeBusy
            && runtimeState.phase != .checking
            && canDownloadRuntime
    }

    var isMinecraftUpdateAvailable: Bool {
        guard credential != nil,
              let latest = latestVersion,
              let installed = selectedVersion else {
            return false
        }
        return installed.versionCode != latest.versionCode
    }

    var shouldShowPlaySideButton: Bool {
        canUseSelectedVersion
            && isRuntimeReady
            && primaryButtonTitle != "Play"
            && (isMinecraftUpdateAvailable || downloadState.phase == .failed)
    }

    var primaryButtonTitle: String {
        if needsCredentialRefresh {
            return "Sign In"
        }
        if isPurchaseRequired {
            return "Switch Account"
        }
        if shouldFocusRuntime {
            return "Download"
        }
        if isMinecraftUpdateAvailable {
            if let installed = selectedVersion,
               let latest = latestVersion,
               latest.versionCode < installed.versionCode {
                return "Downgrade"
            }
            return "Update"
        }
        if canUseSelectedVersion {
            if isRuntimeReady {
                return "Play"
            }
            return "Download"
        }
        if credential == nil {
            return "Sign In"
        }
        if downloadState.phase == .failed {
            return "Retry"
        }
        if latestVersion == nil {
            return "Check"
        }
        return "Download"
    }

    var primaryButtonIcon: String {
        if needsCredentialRefresh {
            return "person.crop.circle.badge.plus"
        }
        if isPurchaseRequired {
            return "person.crop.circle.badge.plus"
        }
        if shouldFocusRuntime {
            return "arrow.down.circle"
        }
        if isMinecraftUpdateAvailable {
            return "arrow.down.circle"
        }
        if canUseSelectedVersion {
            return isRuntimeReady ? "play.fill" : "arrow.down.circle"
        }
        if credential == nil {
            return "person.crop.circle.badge.plus"
        }
        if downloadState.phase == .failed {
            return "arrow.clockwise"
        }
        if latestVersion == nil {
            return "arrow.clockwise"
        }
        return "arrow.down.circle"
    }

    func runPrimaryAction() async {
        if needsCredentialRefresh || isPurchaseRequired {
            signOut()
            showingLogin = true
            return
        }
        if shouldFocusRuntime {
            startRuntimeInstall()
            return
        }
        if isMinecraftUpdateAvailable {
            startDownloadAndInstallLatest()
            return
        }
        if canUseSelectedVersion {
            if isRuntimeReady {
                await playSelected(captureLog: false)
            } else {
                startRuntimeInstall()
            }
            return
        }
        if credential == nil {
            showingLogin = true
            return
        }
        if !canDownloadRuntime {
            await fetchLatest()
            return
        }
        startDownloadAndInstallLatest()
    }
}
