// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
//
// The parser: tokenizer + LALR machine, with optional error recovery (synchronizing tokens).
const std = @import("std");
const Allocator = std.mem.Allocator;
const g = @import("grammar.zig");
const FlatTables = @import("flat_tables.zig").FlatTables;
const Token = @import("token.zig").Token;
const Trace = @import("trace.zig").Trace;
const Lexer = @import("lexer.zig").Lexer;
const LalrMachine = @import("lalr.zig").LalrMachine;
const text_mod = @import("text.zig");
const Utf16Text = text_mod.Utf16Text;

pub const ParserOptions = struct {
    /// Remove reductions of the form `<A> ::= <B>` from the tree.
    trim_reductions: bool = false,
    /// Receives the engine's trace lines.
    trace: ?Trace = null,
    /// Names of terminals that end a statement. Empty: stop at the first error. Otherwise the parser reports an
    /// error, skips to the next synchronizing token, resumes there and goes on (see docs/RECOVERY.md).
    sync_tokens: []const []const u8 = &.{},
    /// Recovery stops after this many errors (`truncated` is then set).
    max_errors: usize = 100,
};

/// One failure: the status, the offending token and (syntax errors) the LALR state and state stack.
pub const Failure = struct {
    status: g.ParseStatus,
    token: ?*Token = null,
    /// LALR state of a syntax error, -1 otherwise.
    lalr_state: isize = -1,
    /// State stack of a syntax error, bottom to top (for exact expected symbols); empty otherwise.
    lalr_stack: []const usize = &.{},
};

/// The result of a parse. Everything (tokens, errors, the copy of a string input) lives in `arena`: call `deinit`
/// when you are done with the tree. The top-level `status`, `token`, `lalr_state` and `lalr_stack` are those of the
/// first error when there are errors.
pub const ParseResult = struct {
    status: g.ParseStatus,
    /// The root of the tree after an accept, else the offending token.
    token: ?*Token,
    lalr_state: isize,
    lalr_stack: []const usize,
    /// All errors found (recovery mode), in input order.
    errors: []const Failure,
    /// With recovery: the tree of what could be parsed, after an accept (also when errors were found), else null.
    tree: ?*Token,
    /// Recovery stopped because `max_errors` was reached.
    truncated: bool,
    arena: *std.heap.ArenaAllocator,

    pub fn deinit(self: *ParseResult) void {
        const child = self.arena.child_allocator;
        self.arena.deinit();
        child.destroy(self.arena);
    }

    pub fn isAccepted(self: *const ParseResult) bool {
        return self.status == .accept;
    }

    /// The top-level fields as a Failure.
    pub fn failure(self: *const ParseResult) Failure {
        return .{ .status = self.status, .token = self.token, .lalr_state = self.lalr_state, .lalr_stack = self.lalr_stack };
    }
};

pub const Parser = struct {
    gpa: Allocator,
    grammar: *const g.Grammar,
    tables: FlatTables,

    pub fn init(gpa: Allocator, grammar: *const g.Grammar) Allocator.Error!Parser {
        return .{ .gpa = gpa, .grammar = grammar, .tables = try FlatTables.init(gpa, grammar) };
    }

    pub fn deinit(self: *Parser) void {
        self.tables.deinit(self.gpa);
    }

    fn newArena(self: *Parser) Allocator.Error!*std.heap.ArenaAllocator {
        const arena = try self.gpa.create(std.heap.ArenaAllocator);
        arena.* = std.heap.ArenaAllocator.init(self.gpa);
        return arena;
    }

    fn destroyArena(self: *Parser, arena: *std.heap.ArenaAllocator) void {
        arena.deinit();
        self.gpa.destroy(arena);
    }

    /// Parses UTF-8 text (converted to UTF-16 inside the result).
    pub fn parseString(self: *Parser, source: []const u8, options: ParserOptions) !ParseResult {
        const arena = try self.newArena();
        errdefer self.destroyArena(arena);
        var units: std.ArrayList(u16) = .empty;
        try text_mod.appendUtf8AsUtf16(&units, arena.allocator(), source);
        return self.run(arena, units.items, options);
    }

    /// Parses a file (BOM sniffing, default UTF-8).
    pub fn parseFile(self: *Parser, io: std.Io, path: []const u8, options: ParserOptions) !ParseResult {
        var text = try Utf16Text.fromFile(self.gpa, io, path);
        defer text.deinit(self.gpa);
        return self.parse(text, options);
    }

    /// Parses UTF-16 text; the units are copied into the result, so `text` may be freed afterwards.
    pub fn parse(self: *Parser, text: Utf16Text, options: ParserOptions) !ParseResult {
        const arena = try self.newArena();
        errdefer self.destroyArena(arena);
        const units = try arena.allocator().dupe(u16, text.units);
        return self.run(arena, units, options);
    }

    /// Parses UTF-16 text without copying it: `text.units` must outlive the result.
    pub fn parseBorrowed(self: *Parser, text: Utf16Text, options: ParserOptions) !ParseResult {
        const arena = try self.newArena();
        errdefer self.destroyArena(arena);
        return self.run(arena, text.units, options);
    }

    fn finish(self: *Parser, arena: *std.heap.ArenaAllocator, errors: []const Failure, tree: ?*Token, truncated: bool) Allocator.Error!ParseResult {
        _ = self;
        const first = errors[0];
        return .{
            .status = first.status,
            .token = first.token,
            .lalr_state = first.lalr_state,
            .lalr_stack = first.lalr_stack,
            .errors = try arena.allocator().dupe(Failure, errors),
            .tree = tree,
            .truncated = truncated,
            .arena = arena,
        };
    }

    fn single(arena: *std.heap.ArenaAllocator, failure: Failure) ParseResult {
        return .{
            .status = failure.status,
            .token = failure.token,
            .lalr_state = failure.lalr_state,
            .lalr_stack = failure.lalr_stack,
            .errors = &.{},
            .tree = null,
            .truncated = false,
            .arena = arena,
        };
    }

    fn run(self: *Parser, arena: *std.heap.ArenaAllocator, units: []const u16, options: ParserOptions) !ParseResult {
        if (units.len == 0) {
            return single(arena, .{ .status = .accept });
        }

        const gpa = self.gpa;
        const grammar = self.grammar;
        const aa = arena.allocator();
        const trace = options.trace;
        const sync = try self.resolveSyncTokens(options);
        defer if (sync) |flags| gpa.free(flags);
        const recover = sync != null;
        const max_errors = options.max_errors;
        var lexer = Lexer.init(aa, &self.tables, units, trace);
        var machine = LalrMachine.init(gpa, aa, &self.tables, options.trim_reductions, trace);
        defer machine.deinit();
        var errors: std.ArrayList(Failure) = .empty;
        defer errors.deinit(gpa);

        var skipping = false; // after a syntax error: dropping tokens until a synchronizing token
        var pending: ?*Token = null;
        while (true) {
            if (pending == null) {
                const read = (try lexer.next()).?;
                pending = read;
                if (lexer.status != .ok) {
                    const fail_status: g.ParseStatus = switch (lexer.status) {
                        .lexical_error => .lexical_error,
                        .token_error => .token_error,
                        else => .comment_error,
                    };
                    const failure: Failure = .{ .status = fail_status, .token = read };
                    const broken = lexer.status == .token_error;
                    pending = null;
                    if (!recover or broken) {
                        if (errors.items.len > 0) {
                            try errors.append(gpa, failure);
                            return self.finish(arena, errors.items, null, false);
                        }
                        return single(arena, failure);
                    }
                    try errors.append(gpa, failure); // lexical and comment errors: report, drop the token, go on
                    if (errors.items.len >= max_errors) return self.finish(arena, errors.items, null, true);
                    continue;
                }
            }
            const token = pending.?;
            const symbol: usize = token.symbol;
            const at_end = grammar.kindOf(symbol) == .eof;

            if (skipping) {
                // Panic mode: drop tokens up to a synchronizing token (or the end) that some stack entry accepts.
                if ((!sync.?[symbol] and !at_end) or !try resync(&machine, symbol)) {
                    if (at_end) return self.finish(arena, errors.items, null, false);
                    pending = null;
                    continue;
                }
                skipping = false;
            }

            if (trace) |t| {
                const value = if (token.data) |data| try text_mod.utf16ToUtf8Alloc(gpa, data) else null;
                defer if (value) |v| gpa.free(v);
                t.print(gpa, "Token Read: Lalr={d} Symbol={s}[{d}] Value='{s}'", .{ machine.state, grammar.nameOf(symbol), symbol, value orelse "(null)" });
            }
            const step = try machine.feed(token, &lexer.pool);
            if (step == .syntax_error) {
                const failure: Failure = .{
                    .status = .syntax_error,
                    .token = token,
                    .lalr_state = @intCast(machine.state),
                    .lalr_stack = try machine.errorStack(aa),
                };
                if (!recover) return single(arena, failure);
                try errors.append(gpa, failure);
                if (errors.items.len >= max_errors) return self.finish(arena, errors.items, null, true);
                skipping = true; // the offending token is looked at again: it may be the synchronizing token
                continue;
            }
            pending = null;
            if (step == .accept) {
                const root = machine.top();
                if (errors.items.len > 0) return self.finish(arena, errors.items, root, false);
                var result = single(arena, .{ .status = .accept, .token = root });
                result.tree = if (recover) root else null;
                return result;
            }
        }
    }

    /// Cuts the stack at the deepest entry that accepts `symbol`; false if no entry does.
    fn resync(machine: *LalrMachine, symbol: usize) Allocator.Error!bool {
        var height: isize = @intCast(machine.height());
        while (height >= 0 and !try machine.acceptsAt(@intCast(height), symbol)) height -= 1;
        if (height < 0) return false;
        machine.truncate(@intCast(height));
        return true;
    }

    fn resolveSyncTokens(self: *Parser, options: ParserOptions) !?[]bool {
        if (options.sync_tokens.len == 0) return null;
        const grammar = self.grammar;
        const flags = try self.gpa.alloc(bool, grammar.symbols.len);
        errdefer self.gpa.free(flags);
        @memset(flags, false);
        for (options.sync_tokens) |name| {
            var index: ?usize = null;
            for (grammar.symbols, 0..) |symbol, i| {
                if (symbol.kind == .terminal and std.mem.eql(u8, symbol.name, name)) {
                    index = i;
                    break;
                }
            }
            flags[index orelse return error.UnknownSyncToken] = true;
        }
        return flags;
    }
};
