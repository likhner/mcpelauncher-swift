import Foundation

extension FileManager {
    func isSymbolicLink(at url: URL) -> Bool {
        (try? attributesOfItem(atPath: url.path)[.type] as? FileAttributeType) == .typeSymbolicLink
    }

    func removeItemIfPresent(at url: URL) throws {
        if fileExists(atPath: url.path) || isSymbolicLink(at: url) {
            try removeItem(at: url)
        }
    }

    func replaceDirectory(at url: URL) throws {
        try removeItemIfPresent(at: url)
        try createDirectory(at: url, withIntermediateDirectories: true)
    }

    func copyItemReplacingExisting(from sourceURL: URL, to destinationURL: URL) throws {
        try removeItemIfPresent(at: destinationURL)
        try createDirectory(
            at: destinationURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try copyItem(at: sourceURL, to: destinationURL)
    }
}
