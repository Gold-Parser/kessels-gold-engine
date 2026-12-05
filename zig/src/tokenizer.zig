// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
//
// The DFA tokenizer. Tokens come from the TokenPool passed to `nextToken` and point into `units`.
const std = @import("std");
const Allocator = std.mem.Allocator;
const g = @import("grammar.zig");
const FlatTables = @import("flat_tables.zig").FlatTables;
const token_mod = @import("token.zig");
const Token = token_mod.Token;
const TokenPool = token_mod.TokenPool;

pub const DfaTokenizer = struct {
    tables: *const FlatTables,
    units: []const u16,
    base: u32,
    position: usize = 0,
    /// False while more text may follow (streaming): a match that touches the end is then not final.
    complete: bool,
    line: u32,
    column: u32,

    pub fn init(tables: *const FlatTables, units: []const u16) DfaTokenizer {
        return initAt(tables, units, 1, 1, 0, true);
    }

    pub fn initAt(tables: *const FlatTables, units: []const u16, line: u32, column: u32, start_offset: u32, complete: bool) DfaTokenizer {
        return .{ .tables = tables, .units = units, .base = start_offset, .complete = complete, .line = line, .column = column };
    }

    /// Offset of the next unit, counted from the start of the whole input.
    pub fn offset(self: *const DfaTokenizer) u32 {
        return self.base + @as(u32, @intCast(self.position));
    }

    /// The units not consumed yet.
    pub fn remaining(self: *const DfaTokenizer) []const u16 {
        return self.units[self.position..];
    }

    /// The next token (EOF at the end), or null when more text is needed (streaming).
    pub fn nextToken(self: *DfaTokenizer, pool: *TokenPool) Allocator.Error!?*Token {
        const start_line = self.line;
        const start_column = self.column;
        const units = self.units;
        const length = units.len;
        if (self.position >= length) {
            if (!self.complete) return null;
            return try make(pool, g.Grammar.eof_symbol, null, start_line, start_column, self.offset(), start_line, start_column, self.offset());
        }

        const tables = self.tables;
        var dfa: usize = tables.initialDfaState();
        var scanned: usize = 0;
        var accept_dfa: i64 = -1;
        var accept_length: usize = 0;
        while (self.position + scanned < length) {
            if (tables.dfaAccept(dfa) >= 0) {
                accept_dfa = @intCast(dfa);
                accept_length = scanned;
            }
            const next = tables.dfaNext(dfa, units[self.position + scanned]);
            if (next < 0) break;
            dfa = @intCast(next);
            scanned += 1;
        }

        if (!self.complete and self.position + scanned >= length) return null; // the match might still grow
        if (tables.dfaAccept(dfa) >= 0) {
            return try self.read(pool, @intCast(tables.dfaAccept(dfa)), scanned, start_line, start_column);
        }
        if (accept_dfa >= 0) {
            return try self.read(pool, @intCast(tables.dfaAccept(@intCast(accept_dfa))), accept_length, start_line, start_column);
        }
        return try self.read(pool, g.Grammar.error_symbol, 1, start_line, start_column);
    }

    /// Skips the rest of a line comment, including its line break. False when the break might still be coming.
    pub fn skipLineComment(self: *DfaTokenizer) bool {
        const units = self.units;
        const length = units.len;
        while (self.position < length and units[self.position] != 13 and units[self.position] != 10) self.position += 1;
        if (!self.complete and (self.position >= length or (units[self.position] == 13 and self.position + 1 >= length))) return false;
        if (self.position < length and units[self.position] == 13) self.position += 1;
        if (self.position < length and units[self.position] == 10) self.position += 1;
        self.line += 1;
        self.column = 1;
        return true;
    }

    fn make(pool: *TokenPool, symbol: usize, data: ?[]const u16, line: u32, column: u32, off: u32, end_line: u32, end_column: u32, end_offset: u32) Allocator.Error!*Token {
        const token = try pool.create();
        token.* = .{
            .rule = Token.terminal_rule,
            .symbol = @intCast(symbol),
            .line = line,
            .column = column,
            .offset = off,
            .end_line = end_line,
            .end_column = end_column,
            .end_offset = end_offset,
            .data = data,
            .children = &.{},
        };
        return token;
    }

    fn read(self: *DfaTokenizer, pool: *TokenPool, symbol: usize, count: usize, start_line: u32, start_column: u32) Allocator.Error!*Token {
        const units = self.units;
        const length = units.len;
        const start = self.position;
        for (0..count) |_| {
            const unit = units[self.position];
            if (unit == 13 and self.position + 1 < length and units[self.position + 1] != 10) {
                self.line += 1;
                self.column = 0;
            }
            if (unit == 10) {
                self.line += 1;
                self.column = 0;
            }
            self.position += 1;
            self.column += 1;
        }
        return make(pool, symbol, units[start .. start + count], start_line, start_column, self.base + @as(u32, @intCast(start)), self.line, self.column, self.base + @as(u32, @intCast(self.position)));
    }
};
