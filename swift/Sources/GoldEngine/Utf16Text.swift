// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Darwin)
import Darwin
#endif

/// Thrown when an input file cannot be read.
public struct FileReadError: Error, CustomStringConvertible {
    public let path: String
    public var description: String { "could not read file: \(path)" }
}

/// Immutable UTF-16 input. Token data are zero-copy `ArraySlice`s of the same buffer.
public final class Utf16Text: Sendable {
    public let units: [UInt16]

    public init(units: [UInt16]) {
        self.units = units
    }

    /// From a Swift string (a lone surrogate cannot occur in a `String`).
    public static func fromString(_ text: String) -> Utf16Text {
        Utf16Text(units: Array(text.utf16))
    }

    /// Reads a file; a BOM selects UTF-8 / UTF-16LE / UTF-16BE, otherwise UTF-8 is assumed. Invalid UTF-8 becomes U+FFFD.
    public static func fromFile(_ path: String) throws -> Utf16Text {
        guard let bytes = readBytes(path) else { throw FileReadError(path: path) }
        if bytes.count >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF {
            return fromString(String(decoding: bytes[3...], as: UTF8.self))
        }
        if bytes.count >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE {
            return Utf16Text(units: decodeUtf16(bytes, from: 2, bigEndian: false))
        }
        if bytes.count >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF {
            return Utf16Text(units: decodeUtf16(bytes, from: 2, bigEndian: true))
        }
        return fromString(String(decoding: bytes, as: UTF8.self))
    }

    private static func decodeUtf16(_ bytes: [UInt8], from start: Int, bigEndian: Bool) -> [UInt16] {
        var result: [UInt16] = []
        var i = start
        while i + 1 < bytes.count {
            let a = UInt16(bytes[i])
            let b = UInt16(bytes[i + 1])
            result.append(bigEndian ? (a << 8) | b : (b << 8) | a)
            i += 2
        }
        return result
    }

    private static func readBytes(_ path: String) -> [UInt8]? {
        guard let file = fopen(path, "rb") else { return nil }
        defer { fclose(file) }
        var result: [UInt8] = []
        var buffer = [UInt8](repeating: 0, count: 65536)
        while true {
            let count = fread(&buffer, 1, buffer.count, file)
            if count > 0 { result.append(contentsOf: buffer[0..<count]) }
            if count < buffer.count { break }
        }
        return ferror(file) != 0 ? nil : result
    }

    public var length: Int { units.count }

    public func at(_ index: Int) -> UInt16 { units[index] }

    /// Zero-copy view of `length` code units starting at `start`.
    public func slice(_ start: Int, _ length: Int) -> ArraySlice<UInt16> { units[start..<(start + length)] }
}
