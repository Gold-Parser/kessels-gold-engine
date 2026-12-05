// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
const std = @import("std");
const Allocator = std.mem.Allocator;
const text_mod = @import("text.zig");

/// Parser output node: a terminal (`rule == terminal_rule`) or a reduction with children.
/// `line`/`column` are 1-based and mark the first unit. `offset`/`end_offset` are UTF-16 code-unit indexes from the
/// start of the input (end exclusive); `end_line`/`end_column` is the position just after the last unit. A reduction
/// spans its first to its last child (an empty reduction sits at the lookahead).
/// Tokens live in the arena of the ParseResult (or Lexer) that made them and point into the input text.
pub const Token = struct {
    /// Index of the rule of a reduction, or -1 for a terminal.
    rule: i32,
    /// Symbol index (a trimmed reduction changes it to the head of the rule that trimmed it).
    symbol: u32,
    line: u32,
    column: u32,
    offset: u32,
    end_line: u32,
    end_column: u32,
    end_offset: u32,
    /// Zero-copy view into the input text; null for reductions and EOF.
    data: ?[]const u16,
    children: []const *Token,

    pub const terminal_rule: i32 = -1;

    pub fn isReduction(self: *const Token) bool {
        return self.rule >= 0;
    }

    /// The rule index of a reduction (`rule` as usize); only for reductions.
    pub fn reductionRule(self: *const Token) usize {
        return @intCast(self.rule);
    }

    /// The data as a newly allocated UTF-8 string (a lone surrogate becomes U+FFFD); null when there is no data.
    pub fn dataText(self: *const Token, gpa: Allocator) Allocator.Error!?[]u8 {
        const data = self.data orelse return null;
        return try text_mod.utf16ToUtf8Alloc(gpa, data);
    }
};

/// Hands out tokens from chunks, much faster than one allocation per token. Chunks come from `allocator`
/// (an arena) and are never freed individually.
pub const TokenPool = struct {
    allocator: Allocator,
    chunk: []Token = &.{},
    used: usize = 0,
    next_size: usize = 256,

    pub fn init(allocator: Allocator) TokenPool {
        return .{ .allocator = allocator };
    }

    pub fn create(self: *TokenPool) Allocator.Error!*Token {
        if (self.used == self.chunk.len) {
            self.chunk = try self.allocator.alloc(Token, self.next_size);
            self.used = 0;
            if (self.next_size < 16384) self.next_size *= 2;
        }
        const token = &self.chunk[self.used];
        self.used += 1;
        return token;
    }
};
