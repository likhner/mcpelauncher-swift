import AppKit
import MinecraftBedrockLauncherCore
import SwiftUI
import UniformTypeIdentifiers

struct WorldsSettingsView: View {
    @ObservedObject var model: LauncherViewModel
    @StateObject private var worlds: WorldBackupsViewModel
    @Environment(\.dismiss) private var dismiss

    @AppStorage(LauncherPreferences.automaticallyBackUpWorldsKey)
    private var automaticallyBackUpWorlds = false

    @State private var backupPendingRestore: WorldBackup?
    @State private var backupPendingDeletion: WorldBackup?
    @State private var worldPendingDeletion: MinecraftWorld?
    @State private var groupPendingBackupsDeletion: WorldBackupGroup?
    @State private var isShowingImporter = false

    private static let worldContentTypes = [UTType(filenameExtension: "mcworld")].compactMap { $0 }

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

                    Button("Import…") {
                        isShowingImporter = true
                    }
                    .controlSize(.small)
                    .disabled(model.isImportingContent)

                    Button("Back Up All") {
                        runUnlessMinecraftIsOpen { await worlds.backUpAll() }
                    }
                    .controlSize(.small)
                    .disabled(existing.isEmpty || worlds.isBusy || model.isBackingUpWorlds)
                } content: {
                    if existing.isEmpty {
                        SettingsEmptyRow(text: "No worlds yet\nWorlds you create in Minecraft or import appear here")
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
        .dismissesOnEscape(dismiss)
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
            Text("The backup of \(backup.worldName) from \(SettingsFormat.date(backup.createdAt)) will be moved to the Trash.")
        }
        .confirmationDialog(
            "Delete \(worldPendingDeletion?.name ?? "world")?",
            isPresented: isPresenting($worldPendingDeletion),
            presenting: worldPendingDeletion
        ) { world in
            Button("Move to Trash", role: .destructive) {
                runUnlessMinecraftIsOpen { await worlds.delete(world) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { world in
            let hasBackups = worlds.groups.contains { $0.id == world.id && !$0.backups.isEmpty }
            Text(hasBackups
                ? "The world and its backups will be moved to the Trash."
                : "The world will be moved to the Trash.")
        }
        .confirmationDialog(
            "Delete all backups of \(groupPendingBackupsDeletion?.name ?? "world")?",
            isPresented: isPresenting($groupPendingBackupsDeletion),
            presenting: groupPendingBackupsDeletion
        ) { group in
            Button("Delete All Backups", role: .destructive) {
                Task { await worlds.deleteBackups(of: group) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The backups will be moved to the Trash.")
        }
        .fileImporter(
            isPresented: $isShowingImporter,
            allowedContentTypes: Self.worldContentTypes,
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                Task {
                    if let result = await model.importContentFiles(urls), !result.isCleanSuccess {
                        worlds.alert = result
                    }
                    await worlds.reload()
                }
            case .failure(let error):
                worlds.alert = ContentImportAlertResult(
                    title: "Could Not Open World Files",
                    message: error.localizedDescription
                )
            }
        }
        .alert(worlds.alert?.title ?? "", isPresented: isPresenting($worlds.alert)) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(worlds.alert?.message ?? "")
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

                    SettingsActionsMenu(title: "Actions for \(world.name)", help: "World Actions") {
                        Button("Export…") {
                            export(world)
                        }
                        Button("Show in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([world.directoryURL])
                        }
                        Divider()
                        if !group.backups.isEmpty {
                            Button("Delete All Backups…", role: .destructive) {
                                groupPendingBackupsDeletion = group
                            }
                        }
                        Button("Delete World…", role: .destructive) {
                            worldPendingDeletion = world
                        }
                    }
                } else {
                    BorderlessButton("Delete All Backups of \(group.name)", systemImage: "trash") {
                        groupPendingBackupsDeletion = group
                    }
                    .foregroundStyle(.secondary)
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
            SettingsActionsMenu(title: "Actions for backup from \(SettingsFormat.date(backup.createdAt))", help: "Backup Actions") {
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
            }
            .disabled(worlds.busyWorldIDs.contains(backup.worldID))
        }
        .padding(.leading, 42)
        .padding(.trailing, 10)
        .padding(.bottom, 7)
    }

    private func export(_ world: MinecraftWorld) {
        runUnlessMinecraftIsOpen {
            let panel = NSSavePanel()
            panel.allowedContentTypes = Self.worldContentTypes
            panel.nameFieldStringValue = world.name.replacingOccurrences(of: "/", with: "-") + ".mcworld"
            guard panel.runModal() == .OK, let url = panel.url else {
                return
            }
            await worlds.export(world, to: url)
        }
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
            worlds.alert = ContentImportAlertResult(
                title: "Minecraft is running.",
                message: "Quit Minecraft before changing its worlds."
            )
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
