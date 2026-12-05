import SwiftUI

extension ContentView {
    @ViewBuilder
    var actionSlot: some View {
        ZStack {
            if isContentDropTargeted {
                EmptyView()
                    .transition(.opacity)
            } else if isShowingProgress {
                progress
                    .padding(.horizontal, 40)
                    .transition(.opacity)
            } else {
                actions
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 50)
        .animation(contentDropStateAnimation, value: isContentDropTargeted)
    }

    private var actions: some View {
        HStack(spacing: 6) {
            Button {
                Task { await model.runPrimaryAction() }
            } label: {
                primaryButtonLabel
                    .font(.body.weight(.semibold))
                    .frame(width: primaryButtonWidth)
            }
            .launcherProminentButtonStyle()
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(model.isGameLaunchBlocked)

            if shouldShowPlaySideButton {
                playSideButton
            }
        }
    }

    @ViewBuilder
    private var primaryButtonLabel: some View {
        if isPrimaryPlayButton {
            HStack(spacing: 6) {
                Image(systemName: "play.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 16, height: 18)
                Text("Play")
            }
            .frame(maxWidth: .infinity)
        } else {
            Label(model.primaryButtonTitle, systemImage: model.primaryButtonIcon)
                .contentTransition(.opacity)
        }
    }

    private var playSideButton: some View {
        let isDisabled = model.isGameLaunchBlocked

        return Button {
            Task { await model.playSelected(captureLog: false) }
        } label: {
            Image(systemName: "play.fill")
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 16, height: 18)
        }
        .launcherButtonStyle()
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .fixedSize()
        .labeledHelp("Play Installed Version")
        .disabled(isDisabled)
    }

    private var isPrimaryPlayButton: Bool {
        model.primaryButtonTitle == "Play"
    }

    private var primaryButtonWidth: CGFloat {
        switch model.primaryButtonTitle {
        case "Switch Account":
            return 172
        default:
            return 96
        }
    }

    private var shouldShowPlaySideButton: Bool {
        model.canUseSelectedVersion
            && model.isRuntimeReady
            && !isPrimaryPlayAction
            && (model.isMinecraftUpdateAvailable || model.downloadState.phase == .failed)
    }

    private var isPrimaryPlayAction: Bool {
        !model.isPurchaseRequired
            && !model.shouldFocusRuntime
            && !model.isMinecraftUpdateAvailable
            && model.canUseSelectedVersion
            && model.isRuntimeReady
    }
}

extension View {
    @ViewBuilder
    func launcherProminentButtonStyle() -> some View {
        if #available(macOS 26.0, *) {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    func launcherButtonStyle() -> some View {
        if #available(macOS 26.0, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(.bordered)
        }
    }
}
