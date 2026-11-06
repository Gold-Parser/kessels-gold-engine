// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.CharBuffer;
import java.nio.charset.Charset;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;

/** Immutable UTF-16 input. Slices are zero-copy views over the same buffer. */
public final class Utf16Text {
    private final CharBuffer buffer;

    private Utf16Text(CharBuffer buffer) {
        this.buffer = buffer.asReadOnlyBuffer();
    }

    public static Utf16Text fromString(String text) {
        return new Utf16Text(CharBuffer.wrap(text));
    }

    /** Reads a file; a BOM selects UTF-8 / UTF-16LE / UTF-16BE, otherwise UTF-8 is assumed. */
    public static Utf16Text fromFile(Path path) throws IOException {
        byte[] bytes = Files.readAllBytes(path);
        int offset = 0;
        Charset charset = StandardCharsets.UTF_8;
        if (startsWith(bytes, 0xEF, 0xBB, 0xBF)) {
            offset = 3;
        } else if (startsWith(bytes, 0xFF, 0xFE)) {
            charset = StandardCharsets.UTF_16LE;
            offset = 2;
        } else if (startsWith(bytes, 0xFE, 0xFF)) {
            charset = StandardCharsets.UTF_16BE;
            offset = 2;
        }
        return new Utf16Text(charset.decode(ByteBuffer.wrap(bytes, offset, bytes.length - offset)));
    }

    private static boolean startsWith(byte[] bytes, int... prefix) {
        if (bytes.length < prefix.length) {
            return false;
        }
        for (int i = 0; i < prefix.length; i++) {
            if ((bytes[i] & 0xFF) != prefix[i]) {
                return false;
            }
        }
        return true;
    }

    public int length() { return buffer.length(); }

    public char at(int index) { return buffer.get(index); }

    /** Zero-copy view of {@code length} code units starting at {@code start}. */
    public CharSequence slice(int start, int length) {
        return buffer.subSequence(start, start + length);
    }
}
