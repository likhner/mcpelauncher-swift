import Foundation
import MinecraftBedrockLauncherCore

struct MinecraftDownloadCoordinator: Sendable {
    static let packageName = "com.mojang.minecraftpe"
    static let abi = "arm64-v8a"

    var googlePlay: FinskyGooglePlayClient
    var processRunner: ProcessRunning

    func latestVersion(credential: GoogleCredential) async throws -> LatestVersion {
        try await googlePlay.latest(
            packageName: Self.packageName,
            abi: Self.abi,
            credential: credential
        )
    }

    func checkDownloadAccess(
        for version: LatestVersion,
        credential: GoogleCredential,
        outputDirectory: URL
    ) async throws {
        defer {
            try? FileManager.default.removeItem(at: outputDirectory)
        }
        try await googlePlay.checkDownloadAccess(
            packageName: Self.packageName,
            versionCode: version.versionCode,
            outputDirectory: outputDirectory,
            abi: Self.abi,
            credential: credential
        )
    }

    func download(
        _ version: LatestVersion,
        credential: GoogleCredential,
        outputDirectory: URL,
        progress: @escaping @Sendable (DownloadProgress) -> Void
    ) async throws -> GooglePlayDownloadResponse {
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        return try await googlePlay.download(
            packageName: Self.packageName,
            versionCode: version.versionCode,
            outputDirectory: outputDirectory,
            abi: Self.abi,
            credential: credential,
            progress: progress
        )
    }

    func install(
        downloadedAPKs: [DownloadedAPK],
        latestVersion: LatestVersion,
        versionsDirectory: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> InstalledVersion {
        let installer = GameInstaller(processRunner: processRunner)
        return try await runOffMain {
            try installer.install(
                apkFiles: downloadedAPKs.map(\.path),
                latestVersion: latestVersion,
                versionsDirectory: versionsDirectory,
                progress: progress
            )
        }
    }
}
