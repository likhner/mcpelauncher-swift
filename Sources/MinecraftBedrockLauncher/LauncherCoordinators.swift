import Foundation
import MinecraftBedrockLauncherCore

struct LoginCoordinator: Sendable {
    var googlePlay: FinskyGooglePlayClient
    var credentialStore: CredentialStore

    func completeLogin(email: String, userID: String, oauthToken: String) async throws -> GoogleCredential {
        let request = GooglePlayAuthRequest(
            accountIdentifier: email,
            userID: userID,
            oauthToken: oauthToken
        )
        let credential = try await googlePlay.auth(request)
        try credentialStore.saveCredential(credential)
        return credential
    }
}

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

    func checkDownloadAccess(for version: LatestVersion, credential: GoogleCredential) async throws {
        try await googlePlay.checkDownloadAccess(
            packageName: Self.packageName,
            versionCode: version.versionCode,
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
                downloadedAPKs: downloadedAPKs,
                latestVersion: latestVersion,
                versionsDirectory: versionsDirectory,
                progress: progress
            )
        }
    }
}

struct RuntimeInstallCoordinator: Sendable {
    var manager: RuntimeManager

    func installedState(requiredVersion: String?, fallbackDetail: String) -> RuntimeState? {
        guard manager.hasInstalledRuntime(version: requiredVersion) else {
            return nil
        }
        if let metadata = manager.installedMetadata() {
            return RuntimeState(phase: .ready, version: metadata.version, detail: fallbackDetail)
        }
        return RuntimeState(phase: .ready, version: "Installed", detail: fallbackDetail)
    }

    func resolveRelease(version: String?) async throws -> RuntimeRelease {
        if let version {
            return try await manager.resolveRelease(version: version)
        }
        return try await manager.resolveLatestRelease()
    }
}
