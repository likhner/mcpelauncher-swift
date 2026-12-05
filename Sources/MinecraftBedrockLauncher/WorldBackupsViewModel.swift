import Foundation
import MinecraftBedrockLauncherCore

struct WorldBackupGroup: Identifiable, Equatable {
    var id: String
    var name: String
    var world: MinecraftWorld?
    var backups: [WorldBackup]
}

@MainActor
final class WorldBackupsViewModel: ObservableObject {
    @Published var groups: [WorldBackupGroup] = []
    @Published var busyWorldIDs: Set<String> = []
    @Published var errorMessage: String?

    let backupsFolderURL: URL
    private let manager: WorldBackupManager

    init(paths: AppPaths, processRunner: ProcessRunning) {
        backupsFolderURL = paths.worldBackupsURL
        manager = WorldBackupManager(paths: paths, processRunner: processRunner)
        groups = Self.groups(worlds: manager.worlds(), backups: manager.backups())
    }

    var isBusy: Bool {
        !busyWorldIDs.isEmpty
    }

    func reload() async {
        let manager = manager
        groups = await Task.detached(priority: .userInitiated) {
            Self.groups(worlds: manager.worlds(), backups: manager.backups())
        }.value
    }

    func backUp(_ world: MinecraftWorld) async {
        await perform(on: [world.id]) { manager in
            try manager.backUp(world)
        }
    }

    func backUpAll() async {
        let worlds = groups.compactMap(\.world)
        await perform(on: worlds.map(\.id)) { manager in
            for world in worlds {
                try manager.backUp(world)
            }
        }
    }

    func restore(_ backup: WorldBackup, mode: WorldRestoreMode) async {
        await perform(on: [backup.worldID]) { manager in
            try manager.restore(backup, mode: mode)
        }
    }

    func delete(_ backup: WorldBackup) async {
        await perform(on: [backup.worldID]) { manager in
            try manager.delete(backup)
        }
    }

    private func perform(
        on worldIDs: [String],
        _ operation: @escaping @Sendable (WorldBackupManager) throws -> Void
    ) async {
        guard busyWorldIDs.isDisjoint(with: worldIDs) else {
            return
        }
        busyWorldIDs.formUnion(worldIDs)
        defer { busyWorldIDs.subtract(worldIDs) }
        let manager = manager
        do {
            try await Task.detached(priority: .userInitiated) {
                try operation(manager)
            }.value
        } catch {
            errorMessage = error.localizedDescription
        }
        await reload()
    }

    nonisolated private static func groups(worlds: [MinecraftWorld], backups: [WorldBackup]) -> [WorldBackupGroup] {
        let backupsByWorld = Dictionary(grouping: backups, by: \.worldID)
        let existing = worlds.map { world in
            WorldBackupGroup(id: world.id, name: world.name, world: world, backups: backupsByWorld[world.id] ?? [])
        }
        let existingIDs = Set(worlds.map(\.id))
        let removed = backupsByWorld
            .filter { !existingIDs.contains($0.key) }
            .map { worldID, backups in
                WorldBackupGroup(id: worldID, name: backups.first?.worldName ?? worldID, world: nil, backups: backups)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return existing + removed
    }
}
