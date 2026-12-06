import Foundation
import zlib

enum GooglePlayGzip {
    private static let chunkSize = 64 * 1024

    static func compress(_ data: Data) throws -> Data {
        var stream = z_stream()
        let status = deflateInit2_(
            &stream,
            Z_DEFAULT_COMPRESSION,
            Z_DEFLATED,
            31,
            8,
            Z_DEFAULT_STRATEGY,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard status == Z_OK else {
            throw GooglePlayError.invalidResponse("gzip failed with zlib status \(status).")
        }
        defer { deflateEnd(&stream) }

        var output = Data()
        try data.withUnsafeBytes { input in
            stream.next_in = UnsafeMutablePointer<Bytef>(
                mutating: input.bindMemory(to: Bytef.self).baseAddress
            )
            stream.avail_in = uInt(data.count)

            var result = Z_OK
            repeat {
                var buffer = [UInt8](repeating: 0, count: chunkSize)
                var produced = 0
                buffer.withUnsafeMutableBytes { rawBuffer in
                    stream.next_out = rawBuffer.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(chunkSize)
                    result = deflate(&stream, Z_FINISH)
                    produced = chunkSize - Int(stream.avail_out)
                }
                if produced > 0 {
                    output.append(contentsOf: buffer.prefix(produced))
                }
            } while result == Z_OK

            guard result == Z_STREAM_END else {
                throw GooglePlayError.invalidResponse("gzip failed with zlib status \(result).")
            }
        }

        return output
    }

    static func decompress(_ data: Data) throws -> Data {
        var stream = z_stream()
        let status = inflateInit2_(
            &stream,
            31,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard status == Z_OK else {
            throw GooglePlayError.invalidResponse("gzip failed with zlib status \(status).")
        }
        defer { inflateEnd(&stream) }

        var output = Data()
        try data.withUnsafeBytes { input in
            stream.next_in = UnsafeMutablePointer<Bytef>(
                mutating: input.bindMemory(to: Bytef.self).baseAddress
            )
            stream.avail_in = uInt(data.count)

            var result = Z_OK
            repeat {
                var buffer = [UInt8](repeating: 0, count: chunkSize)
                var produced = 0
                buffer.withUnsafeMutableBytes { rawBuffer in
                    stream.next_out = rawBuffer.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(chunkSize)
                    result = inflate(&stream, Z_NO_FLUSH)
                    produced = chunkSize - Int(stream.avail_out)
                }
                if produced > 0 {
                    output.append(contentsOf: buffer.prefix(produced))
                }

                guard result == Z_OK || result == Z_STREAM_END else {
                    throw GooglePlayError.invalidResponse("gzip failed with zlib status \(result).")
                }
            } while result != Z_STREAM_END
        }

        return output
    }

}

extension Data {
    var googlePlayIsGzipped: Bool {
        count >= 2 && self[startIndex] == 0x1f && self[index(after: startIndex)] == 0x8b
    }

    func googlePlayDecompressedIfGzipped() throws -> Data {
        googlePlayIsGzipped ? try GooglePlayGzip.decompress(self) : self
    }
}
