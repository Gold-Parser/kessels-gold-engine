// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
//
// Runs the documented sample cases; output must equal docs/expected_output.txt.
const std = @import("std");
const gold = @import("gold");
const sum = @import("sum_grammar.zig");

const grammar = &sum.grammar;
const Token = gold.Token;

var gpa: std.mem.Allocator = undefined;
/// Strings made by the helpers below; freed all at once at the end.
var scratch: std.mem.Allocator = undefined;
var io: std.Io = undefined;
var stdout: std.Io.File.Writer = undefined;
var w: *std.Io.Writer = undefined;
var parser: gold.Parser = undefined;

fn out(comptime fmt: []const u8, args: anytype) void {
    w.print(fmt, args) catch @panic("write failed");
}

fn utf8(units: []const u16) []const u8 {
    return gold.text.utf16ToUtf8Alloc(scratch, units) catch @panic("oom");
}

fn dataOf(t: *const Token) []const u8 {
    return if (t.data) |d| utf8(d) else "";
}

fn spanText(t: *const Token) []const u8 {
    return std.fmt.allocPrint(scratch, "{d}:{d}-{d}:{d} @{d}..{d}", .{ t.line, t.column, t.end_line, t.end_column, t.offset, t.end_offset }) catch @panic("oom");
}

fn lexLine(status: gold.LexStatus, t: *const Token) []const u8 {
    const data = if (t.data) |d| std.fmt.allocPrint(scratch, " '{s}'", .{utf8(d)}) catch @panic("oom") else "";
    return std.fmt.allocPrint(scratch, "{s} {s}{s} {s}", .{ gold.pascalName(status), grammar.nameOf(t.symbol), data, spanText(t) }) catch @panic("oom");
}

fn isEof(lexer: *const gold.Lexer, t: *const Token) bool {
    return lexer.status == .ok and grammar.kindOf(t.symbol) == .eof;
}

const Lines = std.ArrayList([]const u8);

fn lexWhole(arena: std.mem.Allocator, input: []const u8) !Lines {
    const text = try gold.Utf16Text.fromUtf8(arena, input);
    var lexer = gold.Lexer.init(arena, &parser.tables, text.units, null);
    var lines: Lines = .empty;
    while (true) {
        const t = (try lexer.next()).?;
        try lines.append(arena, lexLine(lexer.status, t));
        if (isEof(&lexer, t)) return lines;
    }
}

fn drain(arena: std.mem.Allocator, lexer: *gold.Lexer, lines: *Lines) !void {
    while (true) {
        const t = try lexer.next();
        if (lexer.status == .need_more) return;
        try lines.append(arena, lexLine(lexer.status, t.?));
        if (isEof(lexer, t.?)) return;
    }
}

fn lexChunked(arena: std.mem.Allocator, input: []const u8, size: usize) !Lines {
    const units = (try gold.Utf16Text.fromUtf8(arena, input)).units;
    var lexer = gold.Lexer.initStreaming(arena, &parser.tables, null);
    var lines: Lines = .empty;
    var start: usize = 0;
    while (start < units.len) {
        try lexer.feedUnits(units[start..@min(start + size, units.len)]);
        try drain(arena, &lexer, &lines);
        start += size;
    }
    lexer.finish();
    try drain(arena, &lexer, &lines);
    return lines;
}

fn sameLines(a: Lines, b: Lines) bool {
    if (a.items.len != b.items.len) return false;
    for (a.items, b.items) |x, y| if (!std.mem.eql(u8, x, y)) return false;
    return true;
}

fn indentBy(depth: usize) void {
    for (0..depth) |_| out("  ", .{});
}

fn dumpSpans(t: *const Token, depth: usize) void {
    indentBy(depth);
    out("{s}", .{grammar.nameOf(t.symbol)});
    if (!t.isReduction()) out(" '{s}'", .{dataOf(t)});
    out(" {s}\n", .{spanText(t)});
    for (t.children) |child| dumpSpans(child, depth + 1);
}

fn dump(token: *const Token, depth: usize) void {
    indentBy(depth);
    out("{s}", .{grammar.nameOf(token.symbol)});
    if (token.isReduction()) {
        out(" [rule {d}: {s}]", .{ token.rule, grammar.rules[token.reductionRule()].description });
    } else {
        out(" '{s}'", .{dataOf(token)});
    }
    out(" @{d}:{d}\n", .{ token.line, token.column });
    for (token.children) |child| dump(child, depth + 1);
}

fn report(result: *gold.ParseResult) void {
    defer result.deinit();
    out("status: {s}\n", .{gold.pascalName(result.status)});
    if (result.status == .syntax_error) out("lalr state: {d}\n", .{result.lalr_state});
    if (result.isAccepted()) {
        if (result.token) |token| {
            dump(token, 0);
        } else {
            out("(no tokens)\n", .{});
        }
    } else if (result.token) |token| {
        out("token: '{s}' @{d}:{d}\n", .{ dataOf(token), token.line, token.column });
    }
    out("\n", .{});
}

fn run(title: []const u8, source: []const u8, options: gold.ParserOptions) !void {
    out("== {s} ==\n", .{title});
    var result = try parser.parseString(source, options);
    report(&result);
}

fn parseTempFile(options: gold.ParserOptions) !gold.ParseResult {
    const path = "/tmp/kessels_gold_zig_sample.tmp";
    try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = path, .data = "40 +\r\n  2\r\n" });
    defer std.Io.Dir.cwd().deleteFile(io, path) catch {};
    return parser.parseFile(io, path, options);
}

fn nameIs(context: []const u8, t: *const Token) bool {
    return std.mem.eql(u8, grammar.nameOf(t.symbol), context);
}

const Events = struct {
    arena: std.mem.Allocator,
    list: Lines = .empty,

    pub fn enter(self: *Events, t: *const Token) bool {
        self.list.append(self.arena, std.fmt.allocPrint(self.arena, ">{s}", .{grammar.nameOf(t.symbol)}) catch @panic("oom")) catch @panic("oom");
        return !std.mem.eql(u8, grammar.nameOf(t.symbol), "Expr");
    }

    pub fn leave(self: *Events, t: *const Token) void {
        self.list.append(self.arena, std.fmt.allocPrint(self.arena, "<{s}", .{grammar.nameOf(t.symbol)}) catch @panic("oom")) catch @panic("oom");
    }
};

fn joinTokens(arena: std.mem.Allocator, tokens: []const *const Token, separator: []const u8, by_name: bool) ![]const u8 {
    var aw: std.Io.Writer.Allocating = .init(arena);
    for (tokens, 0..) |t, i| {
        if (i > 0) try aw.writer.writeAll(separator);
        try aw.writer.writeAll(if (by_name) grammar.nameOf(t.symbol) else dataOf(t));
    }
    return aw.written();
}

fn treeCases(arena: std.mem.Allocator, trim: gold.ParserOptions) !void {
    var result = try parser.parseString("1 +\n 22 + 3", trim);
    defer result.deinit();
    const root = result.token.?;
    out("== Q: tree utilities ==\n", .{});
    out("sexp: {s}\n", .{try gold.tree.toSexp(arena, grammar, root, false)});
    out("pretty:\n{s}\n", .{try gold.tree.toSexp(arena, grammar, root, true)});
    out("text: {s}\n", .{try gold.tree.text(arena, root)});
    out("terminals: {s}\n", .{try joinTokens(arena, try gold.tree.terminals(arena, root), " | ", false)});
    var walker = try gold.tree.walk(arena, root);
    var names: Lines = .empty;
    while (try walker.next()) |t| try names.append(arena, grammar.nameOf(t.symbol));
    out("walk: {s}\n", .{try std.mem.join(arena, " ", names.items)});
    out("find_all Number: {s}\n", .{try joinTokens(arena, try gold.tree.findAll(arena, root, @as([]const u8, "Number"), nameIs), " ", false)});
    out("find_first +: {s}\n", .{spanText((try gold.tree.findFirst(arena, root, @as([]const u8, "+"), nameIs)).?)});
    out("find_first Nope: {s}\n", .{if ((try gold.tree.findFirst(arena, root, @as([]const u8, "Nope"), nameIs)) == null) "(none)" else "found"});
    out("child_named Expr: {s}\n", .{try gold.tree.toSexp(arena, grammar, gold.tree.childNamed(grammar, root, "Expr").?, false)});
    out("children_named +: {d}\n", .{(try gold.tree.childrenNamed(arena, grammar, root, "+")).len});
    out("child_named Nope: {s}\n", .{if (gold.tree.childNamed(grammar, root, "Nope") == null) "(none)" else "found"});
    var events: Events = .{ .arena = arena };
    try gold.tree.visit(arena, root, &events);
    out("visit (skip Expr children): {s}\n", .{try std.mem.join(arena, " ", events.list.items)});
    out("quoting: {s} {s} {s} {s}\n", .{
        try gold.tree.atom(arena, "a \"b\"\\"), try gold.tree.atom(arena, ""),
        try gold.tree.atom(arena, "x;y"),       try gold.tree.atom(arena, "tab\there"),
    });
    var deep_source: std.ArrayList(u8) = .empty;
    try deep_source.append(arena, '1');
    for (0..20_000) |_| try deep_source.appendSlice(arena, " + 1");
    var deep_result = try parser.parseString(deep_source.items, trim);
    defer deep_result.deinit();
    const deep = deep_result.token.?;
    var count: usize = 0;
    var deep_walker = try gold.tree.walk(arena, deep);
    while (try deep_walker.next()) |_| count += 1;
    out("deep: {d} tokens, {d} terminals, sexp {d} chars, text {d} chars\n\n", .{
        count,
        (try gold.tree.terminals(arena, deep)).len,
        (try gold.tree.toSexp(arena, grammar, deep, false)).len,
        (try gold.tree.text(arena, deep)).len,
    });
}

fn lexerCases(arena: std.mem.Allocator, trim: gold.ParserOptions) !void {
    const mixed = "40 +\r\n 22 /* a\n b */ + 3 // x\r+ 4";
    out("== N: lexer-only token list with positions ==\n", .{});
    out("{s}\n\n", .{try std.mem.join(arena, "\n", (try lexWhole(arena, mixed)).items)});

    out("== O: chunked lexing equals whole-text lexing ==\n", .{});
    const sources = [_][]const u8{ mixed, "1 $ 2", "1 + /* never closed", "7 // tail\r\n+ 8" };
    for (sources, 0..) |input, index| {
        const whole = try lexWhole(arena, input);
        const length = (try gold.Utf16Text.fromUtf8(arena, input)).length();
        var same = true;
        for (1..length + 1) |size| {
            const chunked = try lexChunked(arena, input, size);
            same = same and sameLines(chunked, whole);
        }
        out("input {d}: {d} tokens, chunk sizes 1..{d} {s}\n", .{ index + 1, whole.items.len, length, if (same) "identical" else "DIFFER" });
        for (whole.items) |line| {
            if (!std.mem.startsWith(u8, line, "Ok ")) out("  problem: {s}\n", .{line});
        }
    }
    out("\n", .{});

    out("== P: parse tree spans ==\n", .{});
    var spans_result = try parser.parseString("1 +\n 22 + 3", trim);
    defer spans_result.deinit();
    dumpSpans(spans_result.token.?, 0);
    out("\n", .{});

    try treeCases(arena, trim);
}

pub fn main(init: std.process.Init) !void {
    gpa = init.gpa;
    io = init.io;
    var buffer: [8192]u8 = undefined;
    stdout = std.Io.File.stdout().writer(io, &buffer);
    w = &stdout.interface;
    defer w.flush() catch {};
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    scratch = arena;

    parser = try gold.Parser.init(gpa, grammar);
    defer parser.deinit();

    const no_trim: gold.ParserOptions = .{};
    const trim: gold.ParserOptions = .{ .trim_reductions = true };
    try run("A: string, trim=off", "1 + 2 /* block */ + 3 // trailing\n", no_trim);
    try run("B: string, trim=on", "1 + 2 /* block */ + 3 // trailing\n", trim);
    {
        out("== C: file with CRLF, trim=on ==\n", .{});
        var result = try parseTempFile(trim);
        report(&result);
    }
    try run("D: syntax error", "1 + + 2", no_trim);
    try run("E: lexical error", "1 $ 2", no_trim);
    try run("F: unterminated comment", "1 + /* never closed", no_trim);
    try run("G: empty input", "", no_trim);
    try run("H: unicode whitespace", "1\u{00A0}+\u{3000}2", no_trim);
    try run("I: trace, trim=on", "1 + 2", .{ .trim_reductions = true, .trace = gold.Trace.toWriter(w) });
    try run("J: syntax error at first token", "+ 1", no_trim);
    try run("K: nested comments", "1 /* a /* b */ c */ + 2", trim);
    try run("L: line comment at EOF", "1 + 2 // no newline", trim);
    try run("M: lone CR and CRLF line breaks", "1\r+\r\n2", trim);
    try lexerCases(arena, trim);
}
