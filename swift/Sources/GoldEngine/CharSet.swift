// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006

/// Sorted set of UTF-16 code units (replaces the C FindChar() helper).
public struct CharSet: Sendable {
    /// Below this size a linear scan beats a binary search.
    private static let linearLimit = 11

    private let units: [UInt16]

    public init(_ characters: String) {
        units = Array(characters.utf16).sorted()
    }

    /// Builds a set from UTF-16 code unit values (GOLD template output); the order does not matter.
    public init(units codeUnits: [Int]) {
        units = codeUnits.map { UInt16(truncatingIfNeeded: $0) }.sorted()
    }

    public static func fromUnits(_ codeUnits: [Int]) -> CharSet { CharSet(units: codeUnits) }

    public var count: Int { units.count }

    public func contains(_ unit: UInt16) -> Bool {
        if units.count < CharSet.linearLimit {
            for candidate in units where candidate == unit {
                return true
            }
            return false
        }
        var low = 0
        var high = units.count
        while low < high {
            let mid = (low + high) >> 1
            if units[mid] < unit {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low < units.count && units[low] == unit
    }
}
