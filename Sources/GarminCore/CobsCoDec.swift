/*  Copyright (C) 2023-2024 Petr Kadlec, José Rebelo, Thomas Kuehne
 Swift port for garmin_sync_ios.

 This file is part of Gadgetbridge, ported under the terms of the
 GNU Affero General Public License as published by the Free Software
 Foundation, either version 3 of the License, or (at your option) any
 later version.

 This program is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU Affero General Public License for more details.

 You should have received a copy of the GNU Affero General Public License
 along with this program.  If not, see <https://www.gnu.org/licenses/>. */

/// COBS codec variant used by Garmin GFDI over BLE.
///
/// Frames are delimited by a leading and a trailing `0x00` byte; the leading
/// byte is not part of standard COBS implementations. Encoded frame bodies
/// never contain `0x00`, so the first `0x00` after a frame start is its
/// terminator; decoding uses that property to emit frames as soon as they are
/// complete, to keep frames coalesced in a single BLE notification, and to
/// resynchronize after lost or garbled data.
public final class CobsCoDec {
    /// Maximum accumulated bytes before the decoder state is discarded.
    private let maxBufferSize: Int

    private var buffer: [UInt8] = []
    private var decodedMessages: [[UInt8]] = []

    public init(bufferSize: Int = 4096) {
        maxBufferSize = bufferSize
    }

    /// Accumulates received bytes and decodes any complete frames.
    ///
    /// A malformed or truncated frame (e.g. a lost BLE notification) never
    /// leaves the decoder in a broken state: on any error the accumulated
    /// bytes are discarded and decoding resumes with the next complete frame.
    public func receivedBytes(_ bytes: [UInt8]) {
        buffer.append(contentsOf: bytes)
        if buffer.count > maxBufferSize {
            reset()
            return
        }
        decode()
    }

    /// Returns and removes the next decoded message, if any.
    public func retrieveMessage() -> [UInt8]? {
        guard !decodedMessages.isEmpty else { return nil }
        return decodedMessages.removeFirst()
    }

    private func decode() {
        while true {
            guard buffer.count >= 4 else { return }
            if buffer.first != 0x00 {
                resynchronize()
                guard buffer.count >= 4 else { return }
            }

            var decoded: [UInt8] = []
            var index = 1
            var emitted = false
            var truncated = false

            while index < buffer.count {
                let code = buffer[index]
                index += 1
                if code == 0x00 {
                    decodedMessages.append(decoded)
                    buffer.removeFirst(index)
                    emitted = true
                    break
                }

                let payloadSize = Int(code) - 1
                guard index + payloadSize <= buffer.count else {
                    truncated = true
                    break
                }
                decoded.append(contentsOf: buffer[index..<index + payloadSize])
                index += payloadSize
                if code != 0xFF && index < buffer.count && buffer[index] != 0x00 {
                    decoded.append(0x00)
                }
            }

            if emitted { continue }

            if truncated && buffer.last == 0x00 {
                reset()
            }
            return
        }
    }

    /// Drops bytes up to and including the first `0x00`, which can only be
    /// the terminator of a frame whose start was lost.
    private func resynchronize() {
        guard let terminator = buffer.firstIndex(of: 0x00) else {
            buffer.removeAll(keepingCapacity: true)
            return
        }
        buffer.removeFirst(terminator + 1)
    }

    private func reset() {
        decodedMessages.removeAll(keepingCapacity: true)
        buffer.removeAll(keepingCapacity: true)
    }

    /// Encodes `data` with the Garmin variant: a leading `0x00`, a trailing
    /// `0x00`, and a trailing `0x01` block when the payload ends on a `0x00`.
    public static func encode(_ data: [UInt8]) -> [UInt8] {
        var encoded: [UInt8] = [0x00]
        var position = data.startIndex
        var lastByteWasZero = false

        while position < data.endIndex {
            let startPos = position
            var zeroIndex = position

            while position < data.endIndex {
                let byte = data[position]
                position += 1
                if byte == 0x00 { break }
                zeroIndex += 1
            }

            lastByteWasZero = position > zeroIndex

            var payloadSize = zeroIndex - startPos
            var offset = startPos

            while payloadSize >= 0xFE {
                encoded.append(0xFF)
                encoded.append(contentsOf: data[offset..<offset + 0xFE])
                payloadSize -= 0xFE
                offset += 0xFE
            }

            encoded.append(UInt8(payloadSize + 1))
            encoded.append(contentsOf: data[offset..<offset + payloadSize])
        }

        if lastByteWasZero {
            encoded.append(0x01)
        }

        encoded.append(0x00)
        return encoded
    }
}
