import Foundation
import GooglePlayAPI

public struct MinecraftGooglePlayClient: Sendable {
    public static let minecraftPackageName = "com.mojang.minecraftpe"

    private let client = GooglePlayClient()

    public init() {}

    public func auth(_ request: GooglePlayAuthRequest) async throws -> GoogleCredential {
        do {
            let credential = try await client.auth(
                accessToken: request.oauthToken,
                fallbackEmail: request.accountIdentifier.isEmpty ? nil : request.accountIdentifier
            )
            guard let email = credential.email, !email.isEmpty else {
                throw LauncherError.googlePlayCredentialRequiresSignIn
            }
            return GoogleCredential(
                email: email,
                masterToken: credential.masterToken,
                googlePlayCredential: credential
            )
        } catch let error as LauncherError {
            throw error
        } catch let error as GooglePlayError {
            throw Self.mapGooglePlayError(error, account: request.accountIdentifier)
        }
    }

    public func latest(
        packageName: String = minecraftPackageName,
        abi: String = "arm64-v8a",
        credential: GoogleCredential
    ) async throws -> LatestVersion {
        do {
            let googlePlayCredential = try makeGooglePlayCredential(from: credential)
            let version = try await client.latest(
                packageName: packageName,
                abi: abi,
                credential: googlePlayCredential
            )
            return LatestVersion(
                packageName: version.packageName,
                versionName: version.versionName ?? String(version.versionCode),
                versionCode: version.versionCode
            )
        } catch let error as LauncherError {
            throw error
        } catch let error as GooglePlayError {
            throw Self.mapGooglePlayError(error, account: credential.email)
        }
    }

    public func download(
        packageName: String = minecraftPackageName,
        versionCode: Int,
        outputDirectory: URL,
        abi: String = "arm64-v8a",
        credential: GoogleCredential,
        progress: @escaping @Sendable (DownloadProgress) -> Void = { _ in }
    ) async throws -> [URL] {
        do {
            let googlePlayCredential = try makeGooglePlayCredential(from: credential)
            return try await client.download(
                packageName: packageName,
                versionCode: versionCode,
                abi: abi,
                credential: googlePlayCredential,
                outputDirectory: outputDirectory
            ) { event in
                progress(downloadProgress(from: event))
            }.map(\.fileURL)
        } catch let error as LauncherError {
            throw error
        } catch let error as GooglePlayError {
            throw Self.mapGooglePlayError(error, account: credential.email)
        }
    }

    public func checkDownloadAccess(
        packageName: String = minecraftPackageName,
        versionCode: Int,
        abi: String = "arm64-v8a",
        credential: GoogleCredential
    ) async throws {
        do {
            let googlePlayCredential = try makeGooglePlayCredential(from: credential)
            try await client.checkDownloadAccess(
                packageName: packageName,
                versionCode: versionCode,
                abi: abi,
                credential: googlePlayCredential
            )
        } catch let error as LauncherError {
            throw error
        } catch let error as GooglePlayError {
            throw Self.mapGooglePlayError(error, account: credential.email)
        }
    }

    private func makeGooglePlayCredential(from credential: GoogleCredential) throws -> GooglePlayCredential {
        guard let googlePlayCredential = credential.googlePlayCredential else {
            throw LauncherError.googlePlayCredentialRequiresSignIn
        }
        return googlePlayCredential
    }

    static func mapGooglePlayError(_ error: GooglePlayError, account: String?) -> LauncherError {
        switch error {
        case .notOwned, .notPurchased, .noEntitlement:
            return .minecraftNotOwned(account: account)
        case .httpStatus(let code, _) where code == 401:
            return .googlePlayCredentialRequiresSignIn
        case .invalidAuthResponse:
            return .googlePlayCredentialRequiresSignIn
        case _ where error.isServerRetrievalFailure:
            return .googlePlayRetrievalFailed(error.localizedDescription)
        default:
            return .googlePlayFailed(error.localizedDescription)
        }
    }

    private func downloadProgress(from event: GooglePlayDownloadProgress) -> DownloadProgress {
        DownloadProgress(
            bytesReceived: event.totalBytesReceived,
            totalBytes: event.totalBytesExpected,
            speedBytesPerSecond: event.speedBytesPerSecond,
            etaSeconds: event.etaSeconds,
            component: event.fileName,
            componentIndex: currentComponentIndex(for: event),
            componentCount: event.totalFiles
        )
    }

    private func currentComponentIndex(for event: GooglePlayDownloadProgress) -> Int? {
        guard event.totalFiles > 0 else {
            return nil
        }
        return min(event.completedFiles + 1, event.totalFiles)
    }
}
