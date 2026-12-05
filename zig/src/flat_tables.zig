// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
//
// Flat lookup tables built once per grammar: DFA transitions for code units below 256 and a dense LALR table.
const std = @import("std");
const Allocator = std.mem.Allocator;
const g = @import("grammar.zig");

pub const FlatTables = struct {
    grammar: *const g.Grammar,
    dfa_ascii: []i32,
    dfa_accept_table: []i32,
    symbol_count: usize,
    /// Dense LALR table (`(target << 3) | kind`, 0 = no action), or null when it would be too large.
    lalr_dense: ?[]i32,

    const ascii_limit = 256;
    const max_dense_lalr_cells = 4_000_000;

    pub fn init(gpa: Allocator, grammar: *const g.Grammar) Allocator.Error!FlatTables {
        const dfa_count = grammar.dfa_states.len;
        const ascii = try gpa.alloc(i32, dfa_count * ascii_limit);
        errdefer gpa.free(ascii);
        @memset(ascii, -1);
        const accept = try gpa.alloc(i32, dfa_count);
        errdefer gpa.free(accept);
        for (grammar.dfa_states, 0..) |state, s| {
            accept[s] = state.accept_symbol;
            for (state.edges) |edge| {
                // first matching edge wins, like the scan
                for (0..ascii_limit) |unit| {
                    const cell = s * ascii_limit + unit;
                    if (ascii[cell] < 0 and edge.character_set.contains(@intCast(unit))) {
                        ascii[cell] = @intCast(edge.target_state);
                    }
                }
            }
        }

        const symbol_count = grammar.symbols.len;
        const lalr_count = grammar.lalr_states.len;
        var dense: ?[]i32 = null;
        if (lalr_count * symbol_count <= max_dense_lalr_cells) {
            const table = try gpa.alloc(i32, lalr_count * symbol_count);
            @memset(table, 0);
            for (grammar.lalr_states, 0..) |state, s| {
                for (state.actions) |action| {
                    const cell = s * symbol_count + action.entry;
                    if (table[cell] == 0) table[cell] = encode(action); // first action wins
                }
            }
            dense = table;
        }
        return .{ .grammar = grammar, .dfa_ascii = ascii, .dfa_accept_table = accept, .symbol_count = symbol_count, .lalr_dense = dense };
    }

    pub fn deinit(self: *FlatTables, gpa: Allocator) void {
        gpa.free(self.dfa_ascii);
        gpa.free(self.dfa_accept_table);
        if (self.lalr_dense) |dense| gpa.free(dense);
    }

    pub fn initialDfaState(self: *const FlatTables) usize {
        return self.grammar.initial_dfa_state;
    }

    /// Next DFA state for `unit`, or -1.
    pub inline fn dfaNext(self: *const FlatTables, state: usize, unit: u16) i64 {
        if (unit < ascii_limit) return self.dfa_ascii[state * ascii_limit + unit];
        if (self.grammar.dfa_states[state].findEdge(unit)) |edge| return @intCast(edge.target_state);
        return -1;
    }

    /// Accepted symbol of a DFA state, or -1.
    pub inline fn dfaAccept(self: *const FlatTables, state: usize) i32 {
        return self.dfa_accept_table[state];
    }

    /// LALR cell: `(target << 3) | kind`, or 0 when there is no action.
    pub inline fn lalrCell(self: *const FlatTables, state: usize, symbol: usize) i32 {
        if (self.lalr_dense) |dense| return dense[state * self.symbol_count + symbol];
        const action = self.grammar.lalr_states[state].findAction(symbol) orelse return 0;
        return encode(action);
    }

    fn encode(action: g.LalrAction) i32 {
        return @intCast((action.target << 3) | @intFromEnum(action.kind));
    }
};
