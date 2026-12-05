// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Immutable UTF-16 input. A Dart [String] already is a sequence of UTF-16 code units; slices are `substring` copies
/// (Dart has no string views).
final class Utf16Text {
  Utf16Text._(this._units);

  final String _units;

  /// From a Dart string (UTF-16 code units, lone surrogates allowed).
  factory Utf16Text.fromString(String text) => Utf16Text._(text);

  /// Reads a file; a BOM selects UTF-8 / UTF-16LE / UTF-16BE, otherwise UTF-8 is assumed. Invalid UTF-8 becomes U+FFFD.
  factory Utf16Text.fromFile(String path) {
    final bytes = File(path).readAsBytesSync();
    if (bytes.length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF) {
      return Utf16Text._(utf8.decode(Uint8List.sublistView(bytes, 3), allowMalformed: true));
    }
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      return Utf16Text._(_decodeUtf16(bytes, 2, false));
    }
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      return Utf16Text._(_decodeUtf16(bytes, 2, true));
    }
    return Utf16Text._(utf8.decode(bytes, allowMalformed: true));
  }

  static String _decodeUtf16(Uint8List bytes, int start, bool bigEndian) {
    final count = (bytes.length - start) ~/ 2;
    final units = List<int>.filled(count, 0);
    for (var i = 0; i < count; i++) {
      final a = bytes[start + 2 * i];
      final b = bytes[start + 2 * i + 1];
      units[i] = bigEndian ? (a << 8) | b : (b << 8) | a;
    }
    return String.fromCharCodes(units);
  }

  int get length => _units.length;

  /// All code units as a string.
  String get units => _units;

  int at(int index) => _units.codeUnitAt(index);

  /// [length] code units starting at [start].
  String slice(int start, int length) => _units.substring(start, start + length);

  @override
  String toString() => _units;
}
