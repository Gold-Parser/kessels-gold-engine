// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import 'dart:typed_data';

/// Sorted set of UTF-16 code units (replaces the C FindChar() helper).
final class CharSet {
  /// Below this size a linear scan beats a binary search.
  static const int _linearLimit = 11;

  final Uint16List _units;

  /// A set of the code units of [characters].
  CharSet(String characters) : this.fromUnits(characters.codeUnits);

  /// Builds a set from UTF-16 code unit values (GOLD template output); the order does not matter.
  CharSet.fromUnits(Iterable<int> codeUnits) : _units = Uint16List.fromList(codeUnits.toList()..sort());

  int get count => _units.length;

  bool contains(int unit) {
    final units = _units;
    if (units.length < _linearLimit) {
      for (var i = 0; i < units.length; i++) {
        if (units[i] == unit) {
          return true;
        }
      }
      return false;
    }
    var low = 0;
    var high = units.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (units[mid] < unit) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low < units.length && units[low] == unit;
  }
}
