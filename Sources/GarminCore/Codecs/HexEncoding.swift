import Foundation

/// Hex encoding utilities for debug and logging output.
public enum HexEncoding {
    /// Encodes bytes as a concatenated hex string (e.g. "deadbeef").
    public static func encode<S: Sequence>(_ bytes: S) -> String where S.Element == UInt8 {
        bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// Encodes bytes as a space-separated hex string (e.g. "de ad be ef").
    public static func encodeSpaced<S: Sequence>(_ bytes: S) -> String where S.Element == UInt8 {
        bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
    }

    /// Encodes a single byte as a two-character hex string (e.g. "de").
    public static func encode(_ byte: UInt8) -> String {
        String(format: "%02x", byte)
    }
}
