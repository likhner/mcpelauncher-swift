import Foundation

public struct GooglePlayCredential: Codable, Sendable, Equatable {
    public var email: String?
    public var masterToken: String
    public var authCookie: String
    var device: GooglePlayDeviceState
}

public struct GooglePlayVersion: Codable, Sendable, Equatable {
    public var packageName: String
    public var versionCode: Int
    public var versionName: String?
    public var abi: String
}

public struct GooglePlayAPK: Codable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable {
        case base
        case split
    }

    public var kind: Kind
    public var splitName: String?
    public var fileName: String
    public var fileURL: URL
    public var sizeBytes: Int64
}

public struct GooglePlayDownloadProgress: Sendable, Equatable {
    public var packageName: String
    public var fileName: String
    public var bytesReceived: Int64
    public var totalBytesReceived: Int64
    public var totalBytesExpected: Int64?
    public var completedFiles: Int
    public var totalFiles: Int
    public var speedBytesPerSecond: Double?
    public var etaSeconds: Double?
}
