import Foundation

public struct GooglePlayAuthRequest: Codable, Equatable, Sendable {
    public var accountIdentifier: String
    public var oauthToken: String

    public init(accountIdentifier: String, oauthToken: String) {
        self.accountIdentifier = accountIdentifier
        self.oauthToken = oauthToken
    }
}

public struct GooglePlayCredentialInput: Codable, Equatable, Sendable {
    public var email: String
    public var masterToken: String

    public init(email: String, masterToken: String) {
        self.email = email
        self.masterToken = masterToken
    }
}
