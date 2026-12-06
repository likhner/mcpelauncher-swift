import Foundation

struct GooglePlayHTTPCookie: Sendable, Equatable {
    var name: String
    var value: String

    var headerValue: String {
        "\(name)=\(value)"
    }
}

struct GooglePlayDeliveryFile: Sendable, Equatable {
    var kind: GooglePlayAPK.Kind
    var splitName: String?
    var downloadURL: URL
    var sizeBytes: Int64?
    var sha256: String?
    var downloadAuthCookie: GooglePlayHTTPCookie?

    var needsUnnamedSplitIndex: Bool {
        kind == .split && safeSplitName == nil
    }

    func outputFileName(packageName: String, versionCode: Int, unnamedSplitIndex: Int? = nil) -> String {
        let safePackage = packageName.googlePlaySafeFileComponent
        switch kind {
        case .base:
            return "\(safePackage)-\(versionCode)-base.apk"
        case .split:
            if let split = safeSplitName {
                return "\(safePackage)-\(versionCode)-split-\(split).apk"
            }
            let split = unnamedSplitIndex.map { String($0) } ?? "split"
            return "\(safePackage)-\(versionCode)-split-\(split).apk"
        }
    }

    private var safeSplitName: String? {
        guard let splitName, !splitName.isEmpty else {
            return nil
        }
        let safe = splitName.googlePlaySafeFileComponent
        return safe.isEmpty ? nil : safe
    }
}

struct GooglePlayDeliveryService: Sendable {
    private let transport: any GooglePlayHTTPTransport
    private let endpoints: GooglePlayEndpoints

    init(
        transport: any GooglePlayHTTPTransport,
        endpoints: GooglePlayEndpoints = .production
    ) {
        self.transport = transport
        self.endpoints = endpoints
    }

    func checkDownloadAccess(
        packageName: String,
        versionCode: Int,
        abi: String,
        credential: GooglePlayCredential
    ) async throws {
        _ = try await deliveryFiles(
            packageName: packageName,
            versionCode: versionCode,
            abi: abi,
            credential: credential
        )
    }

    func deliveryFiles(
        packageName: String,
        versionCode: Int,
        abi: String,
        credential: GooglePlayCredential
    ) async throws -> [GooglePlayDeliveryFile] {
        let request = try GooglePlayHTTPRequest(
            method: .get,
            url: endpoints.deliveryURL.googlePlayAppendingQueryItems([
                URLQueryItem(name: "doc", value: packageName),
                URLQueryItem(name: "vc", value: String(versionCode)),
                URLQueryItem(name: "ot", value: "1"),
                URLQueryItem(name: "fdcf", value: "1"),
                URLQueryItem(name: "fdcf", value: "2")
            ]),
            headers: GooglePlayHeaders.dfeHeaders(credential: credential, preferredABI: abi)
        )

        let response = try await transport.send(request)
        try GooglePlayError.throwIfNeeded(response, packageName: packageName)

        return try GooglePlayDeliveryService.parseDelivery(
            from: response.body,
            packageName: packageName
        )
    }

    static func parseDelivery(
        from data: Data,
        packageName: String
    ) throws -> [GooglePlayDeliveryFile] {
        if let text = String(data: data, encoding: .utf8),
           let entitlementError = GooglePlayError.entitlementError(in: text, packageName: packageName) {
            throw entitlementError
        }

        let wrapper = try GooglePlay_DFE_ResponseWrapper(googlePlayBody: data)
        guard let response = wrapper.payload?.deliveryResponse else {
            throw GooglePlayError.invalidResponse(
                "Google Play response did not contain deliveryResponse. \(wrapper.googlePlayDiagnosticSummary)"
            )
        }
        if let status = response.status, status != 1 {
            if status == 2, response.appDeliveryData == nil {
                throw GooglePlayError.noEntitlement(packageName: packageName)
            }
            throw GooglePlayError.unavailable(
                packageName: packageName,
                message: "\(wrapper.googlePlayDiagnosticSummary)"
            )
        }
        guard let deliveryData = response.appDeliveryData else {
            throw GooglePlayError.unavailable(
                packageName: packageName,
                message: "\(wrapper.googlePlayDiagnosticSummary)"
            )
        }

        let files = parseDeliveryData(deliveryData)

        let ordered = files.sorted { lhs, rhs in
            if lhs.kind != rhs.kind {
                return lhs.kind == .base
            }
            return (lhs.splitName ?? "") < (rhs.splitName ?? "")
        }

        guard !ordered.isEmpty else {
            throw GooglePlayError.invalidResponse("Delivery response did not contain base or split APK URLs.")
        }
        guard ordered.contains(where: { $0.kind == .base }) else {
            throw GooglePlayError.invalidResponse("Delivery response did not contain base APK URL.")
        }

        return ordered
    }

    private static func parseDeliveryData(_ deliveryData: GooglePlay_DFE_AndroidAppDeliveryData) -> [GooglePlayDeliveryFile] {
        let cookie = deliveryData.downloadAuthCookie.first.flatMap(GooglePlayHTTPCookie.init)
        var files: [GooglePlayDeliveryFile] = []
        if !deliveryData.downloadURL.isEmpty, let url = URL(string: deliveryData.downloadURL) {
            files.append(GooglePlayDeliveryFile(
                kind: .base,
                splitName: nil,
                downloadURL: url,
                sizeBytes: deliveryData.downloadSize,
                sha256: deliveryData.sha256.isEmpty ? nil : deliveryData.sha256,
                downloadAuthCookie: cookie
            ))
        }
        for split in deliveryData.splitDeliveryData {
            guard !split.downloadURL.isEmpty, let url = URL(string: split.downloadURL) else {
                continue
            }
            files.append(GooglePlayDeliveryFile(
                kind: .split,
                splitName: split.id.isEmpty ? nil : split.id,
                downloadURL: url,
                sizeBytes: split.downloadSize,
                sha256: split.sha256.isEmpty ? nil : split.sha256,
                downloadAuthCookie: cookie
            ))
        }
        return files
    }
}

private extension GooglePlayHTTPCookie {
    init?(_ cookie: GooglePlay_DFE_HTTPCookie) {
        guard !cookie.name.isEmpty else {
            return nil
        }
        self.init(name: cookie.name, value: cookie.value)
    }
}
