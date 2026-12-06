import Foundation

struct GooglePlayAPIService: Sendable {
    private let transport: any GooglePlayHTTPTransport
    private let endpoints: GooglePlayEndpoints

    init(
        transport: any GooglePlayHTTPTransport,
        endpoints: GooglePlayEndpoints = .production
    ) {
        self.transport = transport
        self.endpoints = endpoints
    }

    func latest(
        packageName: String,
        abi: String,
        credential: GooglePlayCredential
    ) async throws -> GooglePlayVersion {
        let request = try GooglePlayHTTPRequest(
            method: .get,
            url: endpoints.detailsURL.googlePlayAppendingQueryItems([
                URLQueryItem(name: "doc", value: packageName)
            ]),
            headers: GooglePlayHeaders.dfeHeaders(credential: credential, preferredABI: abi)
        )

        let response = try await transport.send(request)
        try GooglePlayError.throwIfNeeded(response, packageName: packageName)

        do {
            return try GooglePlayAPIService.parseVersion(
                from: response.body,
                packageName: packageName,
                abi: abi
            )
        } catch GooglePlayError.versionCodeMissing {
            do {
                return try await bulkLatest(
                    packageName: packageName,
                    abi: abi,
                    credential: credential
                )
            } catch GooglePlayError.versionCodeMissing {
                return try await deliveryLatest(
                    packageName: packageName,
                    abi: abi,
                    credential: credential
                )
            }
        }
    }

    private func bulkLatest(
        packageName: String,
        abi: String,
        credential: GooglePlayCredential
    ) async throws -> GooglePlayVersion {
        var entry = GooglePlay_DFE_BulkDetailsRequestEntry()
        entry.docid = packageName
        entry.includeDetails = true

        var body = GooglePlay_DFE_BulkDetailsRequest()
        body.entry = [entry]

        var headers = GooglePlayHeaders.dfeHeaders(
            credential: credential,
            preferredABI: abi,
            includeDeviceConfigToken: true
        )
        headers["Content-Type"] = "application/x-protobuf"

        let request = GooglePlayHTTPRequest(
            method: .post,
            url: endpoints.bulkDetailsURL,
            headers: headers,
            body: try body.serializedData()
        )

        let response = try await transport.send(request)
        try GooglePlayError.throwIfNeeded(response, packageName: packageName)
        return try GooglePlayAPIService.parseVersion(
            from: response.body,
            packageName: packageName,
            abi: abi
        )
    }

    private func deliveryLatest(
        packageName: String,
        abi: String,
        credential: GooglePlayCredential
    ) async throws -> GooglePlayVersion {
        let request = try GooglePlayHTTPRequest(
            method: .get,
            url: endpoints.deliveryURL.googlePlayAppendingQueryItems([
                URLQueryItem(name: "doc", value: packageName),
                URLQueryItem(name: "ot", value: "1"),
                URLQueryItem(name: "fdcf", value: "1"),
                URLQueryItem(name: "fdcf", value: "2")
            ]),
            headers: GooglePlayHeaders.dfeHeaders(credential: credential, preferredABI: abi)
        )

        let response = try await transport.send(request)
        try GooglePlayError.throwIfNeeded(response, packageName: packageName)

        let wrapper = try GooglePlay_DFE_ResponseWrapper(googlePlayBody: response.body)
        guard let deliveryData = wrapper.payload?.deliveryResponse?.appDeliveryData,
              let versionCode = deliveryData.additionalFile.compactMap(\.versionCode).max() else {
            throw GooglePlayError.invalidResponse(
                "Google Play delivery response did not contain latest file versionCode. \(wrapper.googlePlayDiagnosticSummary)"
            )
        }
        return GooglePlayVersion(
            packageName: packageName,
            versionCode: Int(versionCode),
            versionName: nil,
            abi: abi
        )
    }

    static func parseVersion(
        from data: Data,
        packageName: String,
        abi: String
    ) throws -> GooglePlayVersion {
        let wrapper = try GooglePlay_DFE_ResponseWrapper(googlePlayBody: data)
        if let parsed = version(from: wrapper.payload?.detailsResponse?.docV2, fallbackPackageName: packageName, abi: abi) {
            return parsed
        }
        if let doc = wrapper.payload?.bulkDetailsResponse?.entry.compactMap(\.doc).first,
           let parsed = version(from: doc, fallbackPackageName: packageName, abi: abi) {
            return parsed
        }

        throw GooglePlayError.versionCodeMissing(
            "Google Play response did not contain appDetails.versionCode. \(wrapper.googlePlayDiagnosticSummary)"
        )
    }

    private static func version(
        from doc: GooglePlay_DFE_DocV2?,
        fallbackPackageName: String,
        abi: String
    ) -> GooglePlayVersion? {
        guard let doc,
              let appDetails = doc.details?.appDetails,
              let versionCode = appDetails.versionCode ?? appDetails.file.compactMap(\.versionCode).max() else {
            return nil
        }
        let parsedPackage = [
            appDetails.packageName,
            doc.docid,
            doc.backendDocid
        ].first { !$0.isEmpty } ?? fallbackPackageName
        return GooglePlayVersion(
            packageName: parsedPackage,
            versionCode: Int(versionCode),
            versionName: appDetails.versionString.isEmpty ? nil : appDetails.versionString,
            abi: abi
        )
    }
}
