// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
//
// The input text as UTF-16 code units, so offsets and columns match every other port.
const std = @import("std");
const Allocator = std.mem.Allocator;

pub const Utf16Text = struct {
    units: []const u16,

    /// Wraps code units that the caller keeps alive (tokens point into them).
    pub fn fromUnits(units: []const u16) Utf16Text {
        return .{ .units = units };
    }

    /// Converts UTF-8 (invalid sequences become U+FFFD). Free with `deinit`.
    pub fn fromUtf8(gpa: Allocator, bytes: []const u8) Allocator.Error!Utf16Text {
        var out = try std.ArrayList(u16).initCapacity(gpa, bytes.len);
        errdefer out.deinit(gpa);
        try appendUtf8AsUtf16(&out, gpa, bytes);
        return .{ .units = try out.toOwnedSlice(gpa) };
    }

    /// Reads a text file: UTF-8 (default), or UTF-8 / UTF-16 LE / UTF-16 BE with a byte order mark. Free with `deinit`.
    pub fn fromFile(gpa: Allocator, io: std.Io, path: []const u8) !Utf16Text {
        const bytes = try std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .unlimited);
        defer gpa.free(bytes);
        return fromBytes(gpa, bytes);
    }

    /// The same BOM sniffing as `fromFile`, on bytes already in memory.
    pub fn fromBytes(gpa: Allocator, bytes: []const u8) Allocator.Error!Utf16Text {
        if (bytes.len >= 3 and bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF) {
            return fromUtf8(gpa, bytes[3..]);
        }
        if (bytes.len >= 2 and ((bytes[0] == 0xFF and bytes[1] == 0xFE) or (bytes[0] == 0xFE and bytes[1] == 0xFF))) {
            const big = bytes[0] == 0xFE;
            const count = (bytes.len - 2) / 2;
            const units = try gpa.alloc(u16, count);
            for (0..count) |i| {
                const a: u16 = bytes[2 + 2 * i];
                const b: u16 = bytes[3 + 2 * i];
                units[i] = if (big) (a << 8) | b else (b << 8) | a;
            }
            return .{ .units = units };
        }
        return fromUtf8(gpa, bytes);
    }

    /// Frees units made by `fromUtf8`, `fromFile` or `fromBytes`.
    pub fn deinit(self: *Utf16Text, gpa: Allocator) void {
        gpa.free(self.units);
        self.units = &.{};
    }

    pub fn length(self: Utf16Text) usize {
        return self.units.len;
    }

    pub fn slice(self: Utf16Text, start: usize, count: usize) []const u16 {
        return self.units[start .. start + count];
    }
};

/// Appends the UTF-16 form of UTF-8 bytes; an invalid sequence becomes U+FFFD.
pub fn appendUtf8AsUtf16(out: *std.ArrayList(u16), gpa: Allocator, bytes: []const u8) Allocator.Error!void {
    var i: usize = 0;
    while (i < bytes.len) {
        const length = std.unicode.utf8ByteSequenceLength(bytes[i]) catch {
            try out.append(gpa, 0xFFFD);
            i += 1;
            continue;
        };
        if (i + length > bytes.len) {
            try out.append(gpa, 0xFFFD);
            i += 1;
            continue;
        }
        const scalar = std.unicode.utf8Decode(bytes[i .. i + length]) catch {
            try out.append(gpa, 0xFFFD);
            i += 1;
            continue;
        };
        i += length;
        if (scalar >= 0x10000) {
            const v = scalar - 0x10000;
            try out.append(gpa, @intCast(0xD800 + (v >> 10)));
            try out.append(gpa, @intCast(0xDC00 + (v & 0x3FF)));
        } else {
            try out.append(gpa, @intCast(scalar));
        }
    }
}

/// UTF-16 to UTF-8 into a writer; a lone surrogate becomes U+FFFD.
pub fn writeUtf16AsUtf8(w: *std.Io.Writer, units: []const u16) std.Io.Writer.Error!void {
    var i: usize = 0;
    var buf: [4]u8 = undefined;
    while (i < units.len) {
        var scalar: u21 = units[i];
        i += 1;
        if (scalar >= 0xD800 and scalar <= 0xDBFF and i < units.len and units[i] >= 0xDC00 and units[i] <= 0xDFFF) {
            scalar = 0x10000 + ((scalar - 0xD800) << 10) + (units[i] - 0xDC00);
            i += 1;
        } else if (scalar >= 0xD800 and scalar <= 0xDFFF) {
            scalar = 0xFFFD;
        }
        const n = std.unicode.utf8Encode(scalar, &buf) catch unreachable;
        try w.writeAll(buf[0..n]);
    }
}

/// UTF-16 to a newly allocated UTF-8 string (a lone surrogate becomes U+FFFD).
pub fn utf16ToUtf8Alloc(gpa: Allocator, units: []const u16) Allocator.Error![]u8 {
    var aw: std.Io.Writer.Allocating = .init(gpa);
    errdefer aw.deinit();
    writeUtf16AsUtf8(&aw.writer, units) catch return error.OutOfMemory;
    return aw.toOwnedSlice();
}
