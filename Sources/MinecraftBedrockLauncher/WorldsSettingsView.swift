import AppKit
import MinecraftBedrockLauncherCore
import SwiftUI

struct WorldsSettingsView: View {
    @ObservedObject var model: LauncherViewModel
    @StateObject private var worlds: WorldBackupsViewModel
    @Environment(\.dismiss) private var dismiss

    @AppStorage(LauncherPreferences.automaticallyBackUpWorldsKey)
    private var automaticallyBackUpWorlds = false

    @State private var backupPendingRestore: WorldBackup?
    @State private var backupPendingDeletion: WorldBackup?

    init(model: LauncherViewModel) {
        self.model = model
        _worlds = StateObject(wrappedValue: WorldBackupsViewModel(paths: model.paths, processRunner: model.processRunner))
    }

    var body: some View {
        SettingsScrollPane {
            VStack(alignment: .leading, spacing: 18) {
                SettingsSection(title: "Backups") {
                    ToggleRow(
                        title: "Back Up Automatically",
                        subtitle: "Before Minecraft starts, keeping the newest \(WorldBackupManager.defaultAutomaticBackupLimit) per world",
                        systemImage: "clock.arrow.circlepath",
                        isOn: $automaticallyBackUpWorlds
                    )
                }

                let existing = worlds.groups.filter { $0.world != nil }
                SettingsSection(title: "Worlds") {
                    SettingsFolderButton(title: "Show Backups Folder", url: worlds.backupsFolderURL)

                    Button("Back Up All") {
                        runUnlessMinecraftIsOpen { await worlds.backUpAll() }
                    }
                    .controlSize(.small)
                    .disabled(existing.isEmpty || worlds.isBusy || model.isBackingUpWorlds)
                } content: {
                    if existing.isEmpty {
                        SettingsEmptyRow(text: "No worlds yet.\nWorlds you create in Minecraft appear here.")
                    }
                    ForEach(Array(existing.enumerated()), id: \.element.id) { index, group in
                        if index > 0 {
                            Divider()
                        }
                        groupRows(group)
                    }
                }

                let removed = worlds.groups.filter { $0.world == nil }
                if !removed.isEmpty {
                    SettingsSection(title: "Backups of Deleted Worlds") {
                        ForEach(Array(removed.enumerated()), id: \.element.id) { index, group in
                            if index > 0 {
                                Divider()
                            }
                            groupRows(group)
                        }
                    }
                }
            }
        }
        .dismissesSettingsOnEscape(dismiss)
        .task {
            await worlds.reload()
        }
        .onChange(of: model.isBackingUpWorlds) { _, isBackingUp in
            if !isBackingUp {
                Task { await worlds.reload() }
            }
        }
        .confirmationDialog(
            "Restore \(backupPendingRestore?.worldName ?? "world")?",
            isPresented: isPresenting($backupPendingRestore),
            presenting: backupPendingRestore
        ) { backup in
            Button("Replace Current World", role: .destructive) {
                runUnlessMinecraftIsOpen { await worlds.restore(backup, mode: .replaceExisting) }
            }
            Button("Restore as Copy") {
                runUnlessMinecraftIsOpen { await worlds.restore(backup, mode: .asCopy) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { backup in
            Text("Replacing puts the world back to \(SettingsFormat.date(backup.createdAt)). Its current state is backed up first.")
        }
        .confirmationDialog(
            "Delete this backup?",
            isPresented: isPresenting($backupPendingDeletion),
            presenting: backupPendingDeletion
        ) { backup in
            Button("Delete Backup", role: .destructive) {
                Task { await worlds.delete(backup) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { backup in
            Text("The backup of \(backup.worldName) from \(SettingsFormat.date(backup.createdAt)) will be removed. The world itself is not affected.")
        }
        .alert("World backup failed", isPresented: isPresenting($worlds.errorMessage)) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(worlds.errorMessage ?? "")
        }
    }

    @ViewBuilder
    private func groupRows(_ group: WorldBackupGroup) -> some View {
        SettingsRow(
            title: group.name,
            subtitle: groupSubtitle(group),
            icon: { WorldIcon(url: group.world?.iconURL) },
            trailing: {
                if worlds.busyWorldIDs.contains(group.id) {
                    ProgressView()
                        .controlSize(.small)
                } else if let world = group.world {
                    Button("Back Up") {
                        runUnlessMinecraftIsOpen { await worlds.backUp(world) }
                    }
                    .controlSize(.small)
                    .disabled(model.isBackingUpWorlds)
                    .accessibilityLabel("Back Up \(world.name)")
                }
            }
        )
        ForEach(group.backups) { backup in
            backupRow(backup, worldExists: group.world != nil)
        }
    }

    private func backupRow(_ backup: WorldBackup, worldExists: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: backup.isAutomatic ? "clock.arrow.circlepath" : "archivebox")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .frame(width: 14)
                .accessibilityHidden(true)
            Text(backupTitle(backup))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 8)
            Menu {
                Button(worldExists ? "Restore…" : "Restore") {
                    if worldExists {
                        backupPendingRestore = backup
                    } else {
                        runUnlessMinecraftIsOpen { await worlds.restore(backup, mode: .replaceExisting) }
                    }
                }
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([backup.fileURL])
                }
                Divider()
                Button("Delete Backup…", role: .destructive) {
                    backupPendingDeletion = backup
                }
            } label: {
                Label("Actions for backup from \(SettingsFormat.date(backup.createdAt))", systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .disabled(worlds.busyWorldIDs.contains(backup.worldID))
            .help("Backup Actions")
        }
        .padding(.leading, 42)
        .padding(.trailing, 10)
        .padding(.bottom, 7)
    }

    private func groupSubtitle(_ group: WorldBackupGroup) -> String {
        var parts: [String] = []
        if let world = group.world {
            parts.append(SettingsFormat.bytes(world.sizeBytes))
            if let modifiedAt = world.modifiedAt {
                parts.append("Saved \(modifiedAt.formatted(.relative(presentation: .named)))")
            }
        } else {
            parts.append(group.backups.count == 1 ? "1 backup" : "\(group.backups.count) backups")
        }
        return parts.joined(separator: " · ")
    }

    private func backupTitle(_ backup: WorldBackup) -> String {
        var parts = [SettingsFormat.date(backup.createdAt), SettingsFormat.bytes(backup.sizeBytes)]
        if backup.isAutomatic {
            parts.append("Automatic")
        }
        return parts.joined(separator: " · ")
    }

    private func runUnlessMinecraftIsOpen(_ operation: @escaping @MainActor () async -> Void) {
        guard !model.isMinecraftRunning else {
            worlds.errorMessage = "Quit Minecraft before backing up or restoring worlds."
            return
        }
        Task { await operation() }
    }
}

private struct WorldIcon: View {
    var url: URL?

    var body: some View {
        if let url, let image = NSImage(contentsOf: url) {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 22, height: 22)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .accessibilityHidden(true)
        } else {
            SettingsRowSymbol(systemImage: "globe")
        }
    }
}
