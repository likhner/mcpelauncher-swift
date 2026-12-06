import Foundation

struct GooglePlayEndpoints: Sendable, Equatable {
    var authURL: URL
    var checkinURL: URL
    var userSettingsURL: URL
    var tocURL: URL
    var uploadDeviceConfigURL: URL
    var acceptTosURL: URL
    var detailsURL: URL
    var bulkDetailsURL: URL
    var deliveryURL: URL

    static let production = GooglePlayEndpoints(
        authURL: URL(string: "https://android.clients.google.com/auth")!,
        checkinURL: URL(string: "https://android.clients.google.com/checkin")!,
        userSettingsURL: URL(string: "https://android.clients.google.com/fdfe/userSettings")!,
        tocURL: URL(string: "https://android.clients.google.com/fdfe/toc")!,
        uploadDeviceConfigURL: URL(string: "https://android.clients.google.com/fdfe/uploadDeviceConfig")!,
        acceptTosURL: URL(string: "https://android.clients.google.com/fdfe/acceptTos")!,
        detailsURL: URL(string: "https://android.clients.google.com/fdfe/details")!,
        bulkDetailsURL: URL(string: "https://android.clients.google.com/fdfe/bulkDetails")!,
        deliveryURL: URL(string: "https://android.clients.google.com/fdfe/delivery")!
    )
}
