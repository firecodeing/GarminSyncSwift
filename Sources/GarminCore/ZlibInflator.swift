#if canImport(Compression)
import Compression
import Foundation

public enum ZlibInflator {
    /// Upper bound on inflated output (100 MiB), matching the download size bound
    /// in FileFragment. A small compressed payload must not be able to expand past
    /// this point, or a malicious peripheral could exhaust memory with a compression
    /// bomb.
    public static let maxInflatedSize = 100 * 1024 * 1024

    public static func inflate(_ data: [UInt8], maxOutputSize: Int = maxInflatedSize) -> [UInt8]? {
        if data.isEmpty {
            return []
        }
        guard data.count > 2 else {
            return nil
        }
        // The watch compresses with a 2 KB window (pullItemResponse
        // compressionWindow=11), so the zlib header is 0x38.., not the common
        // 0x78.. (32 KB window). Accept any valid zlib header: deflate method,
        // window exponent at most 7, header checksum divisible by 31.
        let cm = data[0] & 0x0F
        let cinfo = data[0] >> 4
        let headerChecksum = (UInt16(data[0]) << 8) | UInt16(data[1])
        let hasDict = data[1] & 0x20 != 0
        let isZlibWrapped = cm == 0x08 && cinfo <= 0x07 && headerChecksum % 31 == 0
        guard !isZlibWrapped else {
            // A preset dictionary is announced by the FDICT bit and carried in
            // four bytes after the header; the watch never sends one, and a
            // stream that announces it cannot be inflated without the dictionary.
            let headerSize = hasDict ? 6 : 2
            guard !hasDict, data.count > headerSize else { return nil }
            return rawInflate(Array(data.dropFirst(2)), maxOutputSize: maxOutputSize)
        }
        return rawInflate(data, maxOutputSize: maxOutputSize)
    }

    private static func rawInflate(_ input: [UInt8], maxOutputSize: Int) -> [UInt8]? {
        let bufferSize = 65_536
        let destination = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { destination.deallocate() }

        var output: [UInt8] = []
        return input.withUnsafeBufferPointer { source -> [UInt8]? in
            guard let baseAddress = source.baseAddress else { return nil }

            var stream = compression_stream(
                dst_ptr: destination,
                dst_size: bufferSize,
                src_ptr: baseAddress,
                src_size: input.count,
                state: nil
            )
            let initStatus = compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB)
            guard initStatus == COMPRESSION_STATUS_OK else { return nil }
            defer { compression_stream_destroy(&stream) }

            // Must be set AFTER init: compression_stream_init resets these fields.
            stream.src_ptr = baseAddress
            stream.src_size = input.count
            stream.dst_ptr = destination
            stream.dst_size = bufferSize

            while true {
                let status = compression_stream_process(&stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
                switch status {
                case COMPRESSION_STATUS_OK, COMPRESSION_STATUS_END:
                    let produced = bufferSize - stream.dst_size
                    if output.count + produced > maxOutputSize { return nil }
                    output.append(contentsOf: UnsafeMutableBufferPointer(
                        start: destination,
                        count: produced
                    ))
                    if status == COMPRESSION_STATUS_END { return output }
                    stream.dst_ptr = destination
                    stream.dst_size = bufferSize
                default:
                    return nil
                }
            }
        }
    }
}
#else
public enum ZlibInflator {
    public static let maxInflatedSize = 100 * 1024 * 1024

    public static func inflate(_ data: [UInt8], maxOutputSize: Int = maxInflatedSize) -> [UInt8]? {
        print("inflate: FALLBACK BRANCH — Compression framework not imported")
        return nil
    }
}
#endif
