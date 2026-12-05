// Lexer-only and chunked access to the tokenizer (comments and white space handled).
// Added on top of the Kessels engine port; the layout is identical in every language port.
// The parser itself reads its tokens through this struct, so both always agree.
//
// Everything is allocated from the allocator you pass; use an arena and free it after the last token is used.
const std = @import("std");
const Allocator = std.mem.Allocator;
const g = @import("grammar.zig");
const FlatTables = @import("flat_tables.zig").FlatTables;
const DfaTokenizer = @import("tokenizer.zig").DfaTokenizer;
const token_mod = @import("token.zig");
const Token = token_mod.Token;
const TokenPool = token_mod.TokenPool;
const Trace = @import("trace.zig").Trace;
const text_mod = @import("text.zig");

pub const Lexer = struct {
    tables: *const FlatTables,
    allocator: Allocator,
    trace: ?Trace,
    streaming: bool,
    comments: std.ArrayList(*Token) = .empty,
    tokenizer: DfaTokenizer,
    /// The tokens are made here; the LALR machine of the parser takes its reductions from the same pool.
    pool: TokenPool,
    skipping_line: bool = false,

    /// Outcome of the last `next()`: `.ok`, `.need_more` (streaming, null returned) or an error, in which case
    /// the returned token (also kept in `error_token`) is the offending one.
    status: g.LexStatus = .ok,
    error_token: ?*Token = null,

    /// A lexer over a complete text (`units` must outlive the tokens).
    pub fn init(allocator: Allocator, tables: *const FlatTables, units: []const u16, trace: ?Trace) Lexer {
        return .{ .tables = tables, .allocator = allocator, .trace = trace, .streaming = false, .tokenizer = DfaTokenizer.init(tables, units), .pool = TokenPool.init(allocator) };
    }

    /// A lexer that is fed chunks with `feed` / `feedUnits` and closed with `finish`.
    pub fn initStreaming(allocator: Allocator, tables: *const FlatTables, trace: ?Trace) Lexer {
        return .{ .tables = tables, .allocator = allocator, .trace = trace, .streaming = true, .tokenizer = DfaTokenizer.initAt(tables, &.{}, 1, 1, 0, false), .pool = TokenPool.init(allocator) };
    }

    pub fn line(self: *const Lexer) u32 {
        return self.tokenizer.line;
    }

    pub fn column(self: *const Lexer) u32 {
        return self.tokenizer.column;
    }

    pub fn offset(self: *const Lexer) u32 {
        return self.tokenizer.offset();
    }

    /// Adds a chunk of UTF-16 code units (streaming lexers only). The unconsumed tail of the earlier chunks is kept.
    pub fn feedUnits(self: *Lexer, chunk: []const u16) !void {
        if (!self.streaming) return error.NotStreaming;
        const old = self.tokenizer;
        if (old.complete) return error.FeedAfterFinish;
        const rest = old.remaining();
        const joined = try self.allocator.alloc(u16, rest.len + chunk.len);
        @memcpy(joined[0..rest.len], rest);
        @memcpy(joined[rest.len..], chunk);
        self.tokenizer = DfaTokenizer.initAt(self.tables, joined, old.line, old.column, old.offset(), false);
    }

    /// Adds a chunk of UTF-8 text (streaming lexers only).
    pub fn feed(self: *Lexer, chunk: []const u8) !void {
        var units: std.ArrayList(u16) = .empty;
        defer units.deinit(self.allocator);
        try text_mod.appendUtf8AsUtf16(&units, self.allocator, chunk);
        try self.feedUnits(units.items);
    }

    /// Marks the end of the input (streaming lexers only); the next `next()` calls can then return EOF.
    pub fn finish(self: *Lexer) void {
        if (self.streaming) self.tokenizer.complete = true;
    }

    /// The next token the parser would see (white space and comments skipped), or null when more text is needed.
    /// The end of the text gives an EOF token; on an error `status` says which and the offending token is returned.
    pub fn next(self: *Lexer) Allocator.Error!?*Token {
        const grammar = self.tables.grammar;
        while (true) {
            if (self.skipping_line) {
                if (!self.tokenizer.skipLineComment()) {
                    self.status = .need_more;
                    return null;
                }
                self.skipping_line = false;
            }

            const token = (try self.tokenizer.nextToken(&self.pool)) orelse {
                self.status = .need_more;
                return null;
            };
            const kind = grammar.kindOf(token.symbol);

            if (self.comments.items.len > 0) {
                switch (kind) {
                    .comment_start => try self.comments.append(self.allocator, token),
                    .comment_end => _ = self.comments.pop(),
                    .eof => {
                        const start = self.comments.items[self.comments.items.len - 1];
                        self.comments.clearRetainingCapacity();
                        return self.fail(.comment_error, start);
                    },
                    else => {},
                }
                continue;
            }

            switch (kind) {
                .comment_start => {
                    if (self.trace) |t| t.write("Parse: skipping comment.");
                    try self.comments.append(self.allocator, token);
                },
                .comment_line => self.skipping_line = true,
                .@"error" => return self.fail(.lexical_error, token),
                .white_space => {},
                .non_terminal => {
                    if (self.trace) |t| {
                        const shown = try text_mod.utf16ToUtf8Alloc(self.allocator, token.data orelse &.{});
                        t.print(self.allocator, "Error: tokenizer returned SYMBOLNONTERMINAL '{s}'.", .{shown});
                    }
                    return self.fail(.token_error, token);
                },
                else => {
                    self.status = .ok;
                    return token;
                },
            }
        }
    }

    /// Iterator over the terminals up to (not including) EOF; it stops at an error or when more text is needed
    /// (check `status`).
    pub fn tokens(self: *Lexer) TokenIterator {
        return .{ .lexer = self };
    }

    pub const TokenIterator = struct {
        lexer: *Lexer,

        pub fn next(self: *TokenIterator) Allocator.Error!?*Token {
            const token = (try self.lexer.next()) orelse return null;
            if (self.lexer.status != .ok or self.lexer.tables.grammar.kindOf(token.symbol) == .eof) return null;
            return token;
        }
    };

    fn fail(self: *Lexer, failure: g.LexStatus, token: *Token) *Token {
        self.status = failure;
        self.error_token = token;
        return token;
    }
};
