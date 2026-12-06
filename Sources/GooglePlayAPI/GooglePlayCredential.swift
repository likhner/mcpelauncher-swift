import Foundation

public struct GooglePlayCredential: Codable, Sendable, Equatable {
    public var email: String?
    public var masterToken: String
    public var authCookie: String
    var device: GooglePlayDeviceState
}

public struct GooglePlayVersion: Sendable, Equatable {
    public var packageName: String
    public var versionCode: Int
    public var versionName: String?
}

public struct GooglePlayAPK: Sendable, Equatable {
    public enum Kind: String, Sendable {
        case base
        case split
    }

    public var kind: Kind
    public var fileName: String
    public var fileURL: URL
    public var sizeBytes: Int64
}

public struct GooglePlayDownloadProgress: Sendable, Equatable {
    public var fileName: String
    public var totalBytesReceived: Int64
    public var totalBytesExpected: Int64?
    public var completedFiles: Int
    public var totalFiles: Int
    public var speedBytesPerSecond: Double?
    public var etaSeconds: Double?
}
