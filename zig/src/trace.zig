// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
const std = @import("std");

/// Receiver of the parser's trace lines (the C engine's `Debug` output). Create one with `Trace.toWriter`.
pub const Trace = struct {
    context: *anyopaque,
    write_fn: *const fn (context: *anyopaque, line: []const u8) void,

    pub fn write(self: Trace, line: []const u8) void {
        self.write_fn(self.context, line);
    }

    /// Formats a line (allocating briefly from `gpa`) and writes it; a formatting failure drops the line.
    pub fn print(self: Trace, gpa: std.mem.Allocator, comptime fmt: []const u8, args: anytype) void {
        const line = std.fmt.allocPrint(gpa, fmt, args) catch return;
        defer gpa.free(line);
        self.write(line);
    }

    /// Writes every line, followed by a newline, to `writer` (errors are ignored).
    pub fn toWriter(writer: *std.Io.Writer) Trace {
        const Impl = struct {
            fn write(context: *anyopaque, line: []const u8) void {
                const w: *std.Io.Writer = @ptrCast(@alignCast(context));
                w.writeAll(line) catch return;
                w.writeByte('\n') catch return;
            }
        };
        return .{ .context = writer, .write_fn = Impl.write };
    }
};
