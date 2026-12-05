// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
//
// Enums and the grammar tables. The tables are plain constant data: a generated grammar file builds them at
// compile time (see templates/Zig - Kessels - Engine grammar.zig.pgt), so no allocation is needed.
const std = @import("std");

/// Kind of a grammar symbol (the numbers of the C engine).
pub const SymbolKind = enum(u8) {
    non_terminal = 0,
    terminal = 1,
    white_space = 2,
    eof = 3,
    comment_start = 4,
    comment_end = 5,
    comment_line = 6,
    @"error" = 7,
};

/// Kind of an LALR action (the numbers of the C engine).
pub const ActionKind = enum(u8) { shift = 1, reduce = 2, goto = 3, accept = 4 };

/// Result of a parse (the numbers of the C engine).
pub const ParseStatus = enum(u8) {
    accept = 0,
    lexical_error = 1,
    token_error = 2,
    syntax_error = 3,
    comment_error = 4,
    memory_error = 5,
};

/// Result of one lexer step.
pub const LexStatus = enum { ok, need_more, lexical_error, token_error, comment_error };

/// "syntax_error" becomes "SyntaxError": the spelling every other port prints for enum names.
pub fn pascalName(value: anytype) []const u8 {
    return switch (@TypeOf(value)) {
        ParseStatus => switch (value) {
            .accept => "Accept",
            .lexical_error => "LexicalError",
            .token_error => "TokenError",
            .syntax_error => "SyntaxError",
            .comment_error => "CommentError",
            .memory_error => "MemoryError",
        },
        LexStatus => switch (value) {
            .ok => "Ok",
            .need_more => "NeedMore",
            .lexical_error => "LexicalError",
            .token_error => "TokenError",
            .comment_error => "CommentError",
        },
        else => @compileError("pascalName: unsupported type"),
    };
}

/// A set of UTF-16 code units, kept sorted so membership is a binary search (a linear scan for small sets).
pub const CharSet = struct {
    units: []const u16,

    const linear_limit = 11;

    /// Builds a set at compile time from code units in any order (they are sorted here).
    pub fn fromUnits(comptime list: []const u16) CharSet {
        const sorted = comptime blk: {
            @setEvalBranchQuota(100_000_000);
            var copy: [list.len]u16 = undefined;
            @memcpy(&copy, list);
            if (!std.sort.isSorted(u16, &copy, {}, std.sort.asc(u16))) {
                std.mem.sort(u16, &copy, {}, std.sort.asc(u16));
            }
            break :blk copy;
        };
        return .{ .units = &sorted };
    }

    /// Builds a set at compile time from the characters of a UTF-8 string literal.
    pub fn fromString(comptime characters: []const u8) CharSet {
        return fromUnits(std.unicode.utf8ToUtf16LeStringLiteral(characters));
    }

    pub fn contains(self: CharSet, unit: u16) bool {
        const units = self.units;
        if (units.len < linear_limit) {
            for (units) |candidate| {
                if (candidate == unit) return true;
            }
            return false;
        }
        var low: usize = 0;
        var high: usize = units.len;
        while (low < high) {
            const mid = (low + high) >> 1;
            if (units[mid] < unit) {
                low = mid + 1;
            } else {
                high = mid;
            }
        }
        return low < units.len and units[low] == unit;
    }
};

pub const Symbol = struct {
    kind: SymbolKind,
    name: []const u8,
};

pub const DfaEdge = struct {
    target_state: usize,
    character_set: CharSet,
};

pub const DfaState = struct {
    /// Symbol index this state accepts, or -1.
    accept_symbol: i32,
    edges: []const DfaEdge,

    pub fn isAccepting(self: DfaState) bool {
        return self.accept_symbol >= 0;
    }

    /// The first edge whose character set contains `unit`.
    pub fn findEdge(self: DfaState, unit: u16) ?DfaEdge {
        for (self.edges) |edge| {
            if (edge.character_set.contains(unit)) return edge;
        }
        return null;
    }
};

pub const Rule = struct {
    head: usize,
    symbols: []const usize,
    description: []const u8,
};

pub const LalrAction = struct {
    entry: usize,
    kind: ActionKind,
    target: usize,
};

pub const LalrState = struct {
    actions: []const LalrAction,

    /// The first action for `symbol`.
    pub fn findAction(self: LalrState, symbol: usize) ?LalrAction {
        for (self.actions) |action| {
            if (action.entry == symbol) return action;
        }
        return null;
    }
};

pub const Grammar = struct {
    case_sensitive: bool,
    initial_symbol: usize,
    initial_dfa_state: usize,
    initial_lalr_state: usize,
    symbols: []const Symbol,
    rules: []const Rule,
    dfa_states: []const DfaState,
    lalr_states: []const LalrState,

    /// Index of the end-of-file symbol in every grammar.
    pub const eof_symbol: usize = 0;
    /// Index of the error symbol in every grammar.
    pub const error_symbol: usize = 1;

    pub fn kindOf(self: *const Grammar, symbol: usize) SymbolKind {
        return self.symbols[symbol].kind;
    }

    pub fn nameOf(self: *const Grammar, symbol: usize) []const u8 {
        return self.symbols[symbol].name;
    }
};
