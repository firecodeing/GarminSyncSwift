/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios (GNU Affero General Public
 License version 3). */
#if canImport(Compression)
import Compression
#endif
import Foundation
import Testing
@testable import GarminCore

@Suite("Zlib inflator")
struct ZlibInflatorTests {
    #if canImport(Compression)
    @Test
    func inflatesZlibWrappedData() throws {
        let original = (0..<4096).map { UInt8(truncatingIfNeeded: $0 * 13) }
        guard let compressed = Self.zlibCompressed(original) else {
            Issue.record("failed to build zlib fixture")
            return
        }
        #expect(ZlibInflator.inflate(compressed) == original)
    }

    @Test
    func rejectsInflationBeyondMaxOutputSize() throws {
        // Highly redundant payload: a few KB of compressed data expanding to
        // far more than the cap, as a compression bomb would.
        let bomb = [UInt8](repeating: 0, count: 1024 * 1024)
        guard let compressed = Self.zlibCompressed(bomb) else {
            Issue.record("failed to build zlib fixture")
            return
        }
        #expect(compressed.count < bomb.count / 10)
        #expect(ZlibInflator.inflate(compressed, maxOutputSize: 64 * 1024) == nil)
    }

    @Test
    func acceptsInflationAtMaxOutputSize() throws {
        let original = [UInt8](repeating: 0xAB, count: 64 * 1024)
        guard let compressed = Self.zlibCompressed(original) else {
            Issue.record("failed to build zlib fixture")
            return
        }
        #expect(ZlibInflator.inflate(compressed, maxOutputSize: 64 * 1024) == original)
    }

    private static func zlibCompressed(_ data: [UInt8]) -> [UInt8]? {
        let destinationSize = data.count + 1_024
        var destination = [UInt8](repeating: 0, count: destinationSize)
        let encodedSize = data.withUnsafeBufferPointer { source in
            destination.withUnsafeMutableBufferPointer { destinationBuffer in
                guard let sourceBase = source.baseAddress, let destinationBase = destinationBuffer.baseAddress else {
                    return 0
                }
                return compression_encode_buffer(
                    destinationBase,
                    destinationSize,
                    sourceBase,
                    data.count,
                    nil,
                    COMPRESSION_ZLIB
                )
            }
        }
        guard encodedSize > 0 else { return nil }
        return [0x78, 0x9C] + destination[0..<encodedSize]
    }
    #endif
}
