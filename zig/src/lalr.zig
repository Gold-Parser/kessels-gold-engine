// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
//
// The LALR(1) machine (the C engine's ParseToken), iterative.
const std = @import("std");
const Allocator = std.mem.Allocator;
const g = @import("grammar.zig");
const FlatTables = @import("flat_tables.zig").FlatTables;
const token_mod = @import("token.zig");
const Token = token_mod.Token;
const TokenPool = token_mod.TokenPool;
const Trace = @import("trace.zig").Trace;
const text_mod = @import("text.zig");

pub const LalrStep = enum { shift, goto, accept, syntax_error };

pub const LalrMachine = struct {
    const Entry = struct { token: *Token, state_before_shift: usize };

    tables: *const FlatTables,
    grammar: *const g.Grammar,
    trim_reductions: bool,
    trace: ?Trace,
    /// For the stack, the journal and trace lines.
    gpa: Allocator,
    /// Reductions are allocated here (an arena that outlives the machine).
    arena: Allocator,
    stack: std.ArrayList(Entry) = .empty,

    // Journal for exact error reporting: while one token is fed, every pop below the stack height that
    // existed when feed() started is remembered (low = lowest height reached).
    journal: std.ArrayList(usize) = .empty,
    start_state: usize,
    low: usize = 0,

    /// The current LALR state.
    state: usize,

    pub fn init(gpa: Allocator, arena: Allocator, tables: *const FlatTables, trim_reductions: bool, trace: ?Trace) LalrMachine {
        const grammar = tables.grammar;
        return .{
            .tables = tables,
            .grammar = grammar,
            .trim_reductions = trim_reductions,
            .trace = trace,
            .gpa = gpa,
            .arena = arena,
            .state = grammar.initial_lalr_state,
            .start_state = grammar.initial_lalr_state,
        };
    }

    pub fn deinit(self: *LalrMachine) void {
        self.stack.deinit(self.gpa);
        self.journal.deinit(self.gpa);
    }

    pub fn height(self: *const LalrMachine) usize {
        return self.stack.items.len;
    }

    /// The token on top of the stack (the root after an accept).
    pub fn top(self: *const LalrMachine) ?*Token {
        if (self.stack.items.len == 0) return null;
        return self.stack.items[self.stack.items.len - 1].token;
    }

    /// The LALR state stack as it was when the last `feed` started (states bottom to top), for exact expected
    /// symbols after a syntax error. Allocated from `allocator`.
    pub fn errorStack(self: *const LalrMachine, allocator: Allocator) Allocator.Error![]usize {
        var states: std.ArrayList(usize) = .empty;
        errdefer states.deinit(allocator);
        for (self.stack.items[0..self.low]) |entry| try states.append(allocator, entry.state_before_shift);
        var i = self.journal.items.len;
        while (i > 0) {
            i -= 1;
            try states.append(allocator, self.journal.items[i]);
        }
        try states.append(allocator, self.start_state);
        return states.toOwnedSlice(allocator);
    }

    /// Dry run on a copy of a state stack: would `symbol` be accepted (shift, accept, or reductions leading to one)?
    pub fn accepts(gpa: Allocator, grammar: *const g.Grammar, states: []const usize, symbol: usize) Allocator.Error!bool {
        var stack: std.ArrayList(usize) = .empty;
        defer stack.deinit(gpa);
        try stack.appendSlice(gpa, states);
        for (0..10_000) |_| { // guards against cyclic (malformed) tables
            const action = grammar.lalr_states[stack.items[stack.items.len - 1]].findAction(symbol) orelse return false;
            if (action.kind != .reduce) return true; // shift or accept
            const rule = grammar.rules[action.target];
            const count = rule.symbols.len;
            if (stack.items.len <= count) return false;
            stack.shrinkRetainingCapacity(stack.items.len - count);
            const go = grammar.lalr_states[stack.items[stack.items.len - 1]].findAction(rule.head) orelse return false;
            if (go.kind != .shift and go.kind != .goto) return false;
            try stack.append(gpa, go.target);
        }
        return false;
    }

    fn stateAt(self: *const LalrMachine, i: usize) usize {
        return if (i < self.stack.items.len) self.stack.items[i].state_before_shift else self.state;
    }

    /// Would `symbol` be accepted if the stack were cut to `cut` entries? (Dry run for error recovery.)
    pub fn acceptsAt(self: *const LalrMachine, cut: usize, symbol: usize) Allocator.Error!bool {
        var base_height = cut;
        var extra: std.ArrayList(usize) = .empty;
        defer extra.deinit(self.gpa);
        for (0..10_000) |_| { // guards against cyclic (malformed) tables
            const top_state = if (extra.items.len > 0) extra.items[extra.items.len - 1] else self.stateAt(base_height);
            const cell = self.tables.lalrCell(top_state, symbol);
            if (cell == 0) return false;
            if ((cell & 7) != @intFromEnum(g.ActionKind.reduce)) return true; // shift or accept
            const rule = self.grammar.rules[@intCast(cell >> 3)];
            var pops = rule.symbols.len;
            while (pops > 0 and extra.items.len > 0) {
                _ = extra.pop();
                pops -= 1;
            }
            if (pops > base_height) return false;
            base_height -= pops;
            const go_state = if (extra.items.len > 0) extra.items[extra.items.len - 1] else self.stateAt(base_height);
            const go = self.tables.lalrCell(go_state, rule.head);
            const go_kind = go & 7;
            if (go == 0 or (go_kind != @intFromEnum(g.ActionKind.shift) and go_kind != @intFromEnum(g.ActionKind.goto))) return false;
            try extra.append(self.gpa, @intCast(go >> 3));
        }
        return false;
    }

    /// Cuts the stack to `cut` entries and restores the state of that point.
    pub fn truncate(self: *LalrMachine, cut: usize) void {
        if (cut < self.stack.items.len) {
            self.state = self.stack.items[cut].state_before_shift;
            self.stack.shrinkRetainingCapacity(cut);
        }
    }

    fn journalPop(self: *LalrMachine) Allocator.Error!void {
        if (self.stack.items.len <= self.low) {
            self.low = self.stack.items.len - 1;
            try self.journal.append(self.gpa, self.stack.items[self.stack.items.len - 1].state_before_shift);
        }
    }

    /// Feeds one terminal: performs reductions until it is shifted, accepted or rejected.
    pub fn feed(self: *LalrMachine, input: *Token, pool: *TokenPool) Allocator.Error!LalrStep {
        self.start_state = self.state;
        self.low = self.stack.items.len;
        self.journal.clearRetainingCapacity();
        while (true) {
            const cell = self.tables.lalrCell(self.state, input.symbol);
            if (cell == 0) {
                if (self.trace) |t| t.print(self.gpa, "LALR Syntax error: symbol {d} not found in LALR table {d}.", .{ input.symbol, self.state });
                return .syntax_error;
            }
            const target: usize = @intCast(cell >> 3);
            switch (cell & 7) {
                @intFromEnum(g.ActionKind.accept) => {
                    if (self.trace) |t| t.print(self.gpa, "LALR Accept: Target={d}", .{target});
                    return .accept;
                },
                @intFromEnum(g.ActionKind.shift) => return try self.advance(input, target, true),
                @intFromEnum(g.ActionKind.goto) => return try self.advance(input, target, false),
                @intFromEnum(g.ActionKind.reduce) => {
                    if (!try self.reduce(input, target, pool)) return .syntax_error;
                },
                else => return .syntax_error,
            }
        }
    }

    fn advance(self: *LalrMachine, token: *Token, target: usize, shift: bool) Allocator.Error!LalrStep {
        const previous = self.state;
        self.state = target;
        if (self.trace) |t| t.print(self.gpa, "{s}: Lalr={d}", .{ if (shift) "LALR Shift" else "LALR Goto", self.state });
        try self.stack.append(self.gpa, .{ .token = token, .state_before_shift = previous });
        return if (shift) .shift else .goto;
    }

    fn stepNonTerminal(self: *LalrMachine, token: *Token) Allocator.Error!bool {
        const cell = self.tables.lalrCell(self.state, token.symbol);
        const kind = cell & 7;
        if (cell == 0 or (kind != @intFromEnum(g.ActionKind.goto) and kind != @intFromEnum(g.ActionKind.shift))) return false;
        _ = try self.advance(token, @intCast(cell >> 3), kind == @intFromEnum(g.ActionKind.shift));
        return true;
    }

    fn describe(self: *const LalrMachine, symbol: usize) struct { []const u8, usize } {
        return .{ self.grammar.nameOf(symbol), symbol };
    }

    fn reduce(self: *LalrMachine, input: *Token, rule_index: usize, pool: *TokenPool) Allocator.Error!bool {
        const rule = self.grammar.rules[rule_index];
        const gpa = self.gpa;
        if (self.trace) |t| {
            const head = self.describe(rule.head);
            t.print(gpa, "LALR Reduce: Lalr={d} TargetRule={s}[{d}] ==> {s}", .{ self.state, head[0], head[1], rule.description });
        }
        const symbols = rule.symbols;

        if (self.trim_reductions and symbols.len == 1 and self.grammar.kindOf(symbols[0]) == .non_terminal) {
            if (self.trace) |t| t.write("LALR TrimReduction.");
            if (self.stack.items.len == 0) return false;
            try self.journalPop();
            const entry = self.stack.pop().?;
            self.state = entry.state_before_shift;
            entry.token.symbol = @intCast(rule.head);
            return self.stepNonTerminal(entry.token);
        }

        const count = symbols.len;
        if (self.stack.items.len < count) return false;
        const reduction = try pool.create();
        reduction.* = .{
            .rule = @intCast(rule_index),
            .symbol = @intCast(rule.head),
            .line = input.line,
            .column = input.column,
            .offset = input.offset,
            .end_line = input.line,
            .end_column = input.column,
            .end_offset = input.offset,
            .data = null,
            .children = &.{},
        };
        const children = try self.arena.alloc(*Token, count);
        var i = count;
        while (i > 0) {
            try self.journalPop();
            const popped = self.stack.pop().?;
            if (self.trace) |t| try self.tracePop(t, popped, symbols[i - 1]);
            children[i - 1] = popped.token;
            self.state = popped.state_before_shift;
            if (i == count) {
                reduction.end_line = popped.token.end_line;
                reduction.end_column = popped.token.end_column;
                reduction.end_offset = popped.token.end_offset;
            }
            reduction.line = popped.token.line;
            reduction.column = popped.token.column;
            reduction.offset = popped.token.offset;
            i -= 1;
        }
        reduction.children = children;
        if (self.trace) |t| {
            const head = self.describe(rule.head);
            t.print(gpa, "Calling Lalr 1: Lalr={d} Symbol={s}[{d}]", .{ self.state, head[0], head[1] });
        }
        if (!try self.stepNonTerminal(reduction)) return false;
        if (self.trace) |t| {
            const sym = self.describe(input.symbol);
            t.print(gpa, "Calling Lalr 2: Lalr={d} Symbol={s}[{d}]", .{ self.state, sym[0], sym[1] });
        }
        return true;
    }

    fn tracePop(self: *const LalrMachine, t: Trace, popped: Entry, rule_symbol: usize) Allocator.Error!void {
        const sym = self.describe(popped.token.symbol);
        const rs = self.describe(rule_symbol);
        if (popped.token.data) |data| {
            const value = try text_mod.utf16ToUtf8Alloc(self.gpa, data);
            defer self.gpa.free(value);
            t.print(self.gpa, "  + Symbol={s}[{d}] RuleSymbol={s}[{d}] Value='{s}' Lalr={d}", .{ sym[0], sym[1], rs[0], rs[1], value, popped.state_before_shift });
        } else {
            t.print(self.gpa, "  + Symbol={s}[{d}] RuleSymbol={s}[{d}] Lalr={d}", .{ sym[0], sym[1], rs[0], rs[1], popped.state_before_shift });
        }
    }
};
