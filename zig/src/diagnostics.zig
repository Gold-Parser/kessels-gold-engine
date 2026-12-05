// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
//
// Compiler-style error messages for failed parses (see docs/DIAGNOSTICS.md).
// Added on top of the engine port; the layout is identical in every language port.
//
// Functions that build data (Diagnostic, strings) allocate from the allocator you pass and never free
// individually: pass an arena and free it when you are done with the diagnostics.
const std = @import("std");
const Allocator = std.mem.Allocator;
const Writer = std.Io.Writer;
const g = @import("grammar.zig");
const Token = @import("token.zig").Token;
const LalrMachine = @import("lalr.zig").LalrMachine;
const parser_mod = @import("parser.zig");
const Failure = parser_mod.Failure;
const ParseResult = parser_mod.ParseResult;
const text_mod = @import("text.zig");

const max_found_units = 40;
const max_listed = 6;
const max_suggest_units = 64;

pub const Position = struct { offset: usize, line: usize, column: usize };
pub const SourceRange = struct { start: Position, end: Position };
pub const Found = struct { symbol: []const u8, text: ?[]const u8 };
pub const Hint = struct { kind: []const u8, message: []const u8, replacement: []const u8 };

/// Structured description of one error; render it with `renderText`, `renderJson` or `renderLsp`.
pub const Diagnostic = struct {
    severity: []const u8,
    code: []const u8,
    message: []const u8,
    label: ?[]const u8,
    source: []const u8,
    range: ?SourceRange,
    found: ?Found,
    expected: []const []const u8,
    hints: []const Hint,
};

/// Terminals that have an action in an LALR state (not exact: reductions that fail later are included), then EOF.
pub fn expectedSymbols(a: Allocator, grammar: *const g.Grammar, lalr_state: isize) Allocator.Error![]usize {
    if (lalr_state < 0 or lalr_state >= grammar.lalr_states.len) return &.{};
    const present = try a.alloc(bool, grammar.symbols.len);
    @memset(present, false);
    for (grammar.lalr_states[@intCast(lalr_state)].actions) |action| {
        if (action.kind != .goto) present[action.entry] = true;
    }
    return collect(a, grammar, present, null);
}

fn collect(a: Allocator, grammar: *const g.Grammar, present: ?[]const bool, states: ?[]const usize) Allocator.Error![]usize {
    var out: std.ArrayList(usize) = .empty;
    inline for (.{ g.SymbolKind.terminal, g.SymbolKind.eof }) |kind| {
        for (grammar.symbols, 0..) |symbol, i| {
            if (symbol.kind != kind) continue;
            if (present) |p| {
                if (!p[i]) continue;
            }
            if (states) |s| {
                if (!try LalrMachine.accepts(a, grammar, s, i)) continue;
            }
            try out.append(a, i);
        }
    }
    return out.items;
}

/// The terminals that really could come next: each is checked by a dry run on the LALR state stack.
pub fn exactExpectedSymbols(a: Allocator, grammar: *const g.Grammar, lalr_stack: []const usize) Allocator.Error![]usize {
    if (lalr_stack.len == 0) return &.{};
    for (lalr_stack) |s| if (s >= grammar.lalr_states.len) return &.{};
    return collect(a, grammar, null, lalr_stack);
}

fn fold(unit: u16) u16 {
    return if (unit >= 65 and unit <= 90) unit + 32 else unit;
}

fn wordLike(units: []const u16) bool {
    if (units.len == 0 or (units[0] >= 48 and units[0] <= 57)) return false;
    for (units) |u| {
        if (!((u >= 65 and u <= 90) or (u >= 97 and u <= 122) or (u >= 48 and u <= 57) or u == 95)) return false;
    }
    return true;
}

/// Optimal-string-alignment distance (insert, delete, replace, swap of neighbours), ASCII case-insensitive.
pub fn editDistance(a: Allocator, left: []const u16, right: []const u16) Allocator.Error!usize {
    const n = left.len;
    const m = right.len;
    if (n == 0) return m;
    var previous2 = try a.alloc(usize, m + 1);
    var previous = try a.alloc(usize, m + 1);
    var row = try a.alloc(usize, m + 1);
    defer a.free(previous2);
    defer a.free(previous);
    defer a.free(row);
    @memset(previous2, 0);
    for (0..m + 1) |j| previous[j] = j;
    for (1..n + 1) |i| {
        row[0] = i;
        for (1..m + 1) |j| {
            const cost: usize = if (fold(left[i - 1]) == fold(right[j - 1])) 0 else 1;
            row[j] = @min(previous[j] + 1, @min(row[j - 1] + 1, previous[j - 1] + cost));
            if (i > 1 and j > 1 and fold(left[i - 1]) == fold(right[j - 2]) and fold(left[i - 2]) == fold(right[j - 1])) {
                row[j] = @min(row[j], previous2[j - 2] + 1);
            }
        }
        const tmp = previous2;
        previous2 = previous;
        previous = row;
        row = tmp;
    }
    return previous[m];
}

/// Does the DFA read exactly `units` as the terminal `symbol`?
pub fn lexesAs(grammar: *const g.Grammar, symbol: usize, units: []const u16) bool {
    var state = grammar.initial_dfa_state;
    for (units) |unit| {
        const edge = grammar.dfa_states[state].findEdge(unit) orelse return false;
        state = edge.target_state;
    }
    return grammar.dfa_states[state].accept_symbol == @as(i32, @intCast(symbol));
}

fn utf16Of(a: Allocator, bytes: []const u8) Allocator.Error![]u16 {
    var units: std.ArrayList(u16) = .empty;
    try text_mod.appendUtf8AsUtf16(&units, a, bytes);
    return units.items;
}

/// A keyword of the expected set that looks like the found word (a typo of it), or null.
pub fn didYouMean(a: Allocator, grammar: *const g.Grammar, found_symbol: usize, found: []const u16, expected: []const usize) Allocator.Error!?Hint {
    if (found.len < 2 or found.len > max_suggest_units or !wordLike(found)) return null;
    if (std.mem.eql(u16, try utf16Of(a, grammar.nameOf(found_symbol)), found)) return null; // right spelling, wrong place

    var best_distance: usize = 0;
    var best_name: ?[]const u8 = null;
    for (expected) |symbol| {
        if (grammar.kindOf(symbol) != .terminal or symbol == found_symbol) continue;
        const name = grammar.nameOf(symbol);
        const candidate = try utf16Of(a, name);
        if (candidate.len < 2 or !wordLike(candidate) or !lexesAs(grammar, symbol, candidate)) continue;
        const distance = try editDistance(a, found, candidate);
        if ((distance == 0 and std.mem.eql(u16, candidate, found)) or distance > @max(1, @max(found.len, candidate.len) / 3)) continue;
        if (best_name == null or distance < best_distance) {
            best_distance = distance;
            best_name = name;
        }
    }
    const name = best_name orelse return null;
    return .{ .kind = "did-you-mean", .message = try std.fmt.allocPrint(a, "did you mean `{s}`?", .{name}), .replacement = name };
}

fn hex4(w: *Writer, unit: u16) Writer.Error!void {
    try w.print("{X:0>4}", .{unit});
}

fn quote(a: Allocator, data: []const u16) Allocator.Error![]const u8 {
    var aw: Writer.Allocating = .init(a);
    const w = &aw.writer;
    quoteInto(w, data) catch return error.OutOfMemory;
    return aw.toOwnedSlice();
}

fn quoteInto(w: *Writer, data: []const u16) Writer.Error!void {
    try w.writeByte('`');
    for (data[0..@min(data.len, max_found_units)]) |unit| {
        if (unit >= 32 and unit <= 126) {
            try w.writeByte(@intCast(unit));
        } else {
            try w.writeByte('[');
            try hex4(w, unit);
            try w.writeByte(']');
        }
    }
    if (data.len > max_found_units) try w.writeAll("...");
    try w.writeByte('`');
}

fn symbolDescription(a: Allocator, grammar: *const g.Grammar, symbol: usize) Allocator.Error![]const u8 {
    if (grammar.kindOf(symbol) == .eof) return "end of input";
    return std.fmt.allocPrint(a, "`{s}`", .{grammar.nameOf(symbol)});
}

fn list(a: Allocator, names: []const []const u8) Allocator.Error![]const u8 {
    if (names.len == 1) return names[0];
    var aw: Writer.Allocating = .init(a);
    const w = &aw.writer;
    listInto(w, names) catch return error.OutOfMemory;
    return aw.toOwnedSlice();
}

fn listInto(w: *Writer, names: []const []const u8) Writer.Error!void {
    if (names.len <= max_listed) {
        for (names[0 .. names.len - 1], 0..) |name, i| {
            if (i > 0) try w.writeAll(", ");
            try w.writeAll(name);
        }
        try w.writeAll(" or ");
        try w.writeAll(names[names.len - 1]);
        return;
    }
    try w.writeAll("one of ");
    for (names[0..max_listed], 0..) |name, i| {
        if (i > 0) try w.writeAll(", ");
        try w.writeAll(name);
    }
    try w.print(" or {d} more", .{names.len - max_listed});
}

/// Builds the Diagnostic of one failure; null for an accepted parse.
pub fn diagnose(a: Allocator, grammar: *const g.Grammar, failure: Failure, source_name: []const u8) Allocator.Error!?Diagnostic {
    if (failure.status == .accept) return null;
    if (failure.status == .memory_error) {
        return .{ .severity = "error", .code = "memory-error", .message = "out of memory", .label = null, .source = source_name, .range = null, .found = null, .expected = &.{}, .hints = &.{} };
    }

    const token = failure.token;
    const data: ?[]const u16 = if (token) |t| t.data else null;
    const shown: ?[]const u8 = if (data) |d| try quote(a, d) else null;
    var message: []const u8 = undefined;
    var label: []const u8 = undefined;
    var code: []const u8 = undefined;
    var expected_names: []const []const u8 = &.{};
    var hints: []const Hint = &.{};
    switch (failure.status) {
        .syntax_error => {
            const found = shown orelse "end of input";
            const expected = if (failure.lalr_stack.len == 0)
                try expectedSymbols(a, grammar, failure.lalr_state)
            else
                try exactExpectedSymbols(a, grammar, failure.lalr_stack);
            const names = try a.alloc([]const u8, expected.len);
            const raw = try a.alloc([]const u8, expected.len);
            for (expected, 0..) |symbol, i| {
                names[i] = try symbolDescription(a, grammar, symbol);
                raw[i] = grammar.nameOf(symbol);
            }
            expected_names = raw;
            if (token != null and data != null) {
                if (try didYouMean(a, grammar, token.?.symbol, data.?, expected)) |hint| {
                    const one = try a.alloc(Hint, 1);
                    one[0] = hint;
                    hints = one;
                }
            }
            message = if (names.len == 0)
                try std.fmt.allocPrint(a, "unexpected {s}", .{found})
            else
                try std.fmt.allocPrint(a, "expected {s}, found {s}", .{ try list(a, names), found });
            label = if (names.len == 1)
                try std.fmt.allocPrint(a, "expected {s} here", .{names[0]})
            else if (shown != null) "unexpected token" else "unexpected end of input";
            code = "syntax-error";
        },
        .lexical_error => {
            message = try std.fmt.allocPrint(a, "unexpected character {s}", .{shown orelse "end of input"});
            label = "not recognised";
            code = "lexical-error";
        },
        .token_error => {
            message = try std.fmt.allocPrint(a, "invalid token {s}", .{shown orelse "end of input"});
            label = "invalid token";
            code = "tokenizer-error";
        },
        else => {
            message = "unterminated comment";
            label = "comment starts here";
            code = "comment-error";
        },
    }

    const t = token orelse {
        return .{ .severity = "error", .code = code, .message = message, .label = null, .source = source_name, .range = null, .found = null, .expected = expected_names, .hints = &.{} };
    };
    return .{
        .severity = "error",
        .code = code,
        .message = message,
        .label = label,
        .source = source_name,
        .range = .{
            .start = .{ .offset = t.offset, .line = t.line, .column = t.column },
            .end = .{ .offset = t.end_offset, .line = t.end_line, .column = t.end_column },
        },
        .found = .{
            .symbol = grammar.nameOf(t.symbol),
            .text = if (data) |d| try text_mod.utf16ToUtf8Alloc(a, d) else null,
        },
        .expected = expected_names,
        .hints = hints,
    };
}

/// One Diagnostic per error of a recovery parse, or the single failure of a normal parse.
pub fn diagnoseAll(a: Allocator, grammar: *const g.Grammar, result: *const ParseResult, source_name: []const u8) Allocator.Error![]Diagnostic {
    var out: std.ArrayList(Diagnostic) = .empty;
    if (result.errors.len == 0) {
        if (try diagnose(a, grammar, result.failure(), source_name)) |d| try out.append(a, d);
    } else {
        for (result.errors) |failure| {
            if (try diagnose(a, grammar, failure, source_name)) |d| try out.append(a, d);
        }
    }
    return out.items;
}

fn lineBounds(units: []const u16, line: usize) struct { usize, usize } {
    var start: usize = 0;
    var current: usize = 1;
    var index: usize = 0;
    while (current < line and index < units.len) {
        const unit = units[index];
        if (unit == 10 or (unit == 13 and index + 1 < units.len and units[index + 1] != 10)) {
            current += 1;
            start = index + 1;
        }
        index += 1;
    }
    var end = start;
    while (end < units.len and units[end] != 10 and units[end] != 13) end += 1;
    return .{ start, end };
}

fn isHigh(u: u16) bool {
    return u >= 0xD800 and u <= 0xDBFF;
}

fn isLow(u: u16) bool {
    return u >= 0xDC00 and u <= 0xDFFF;
}

fn width(units: []const u16, index: usize, start: usize) usize {
    const unit = units[index];
    if (unit == 9) return 4;
    return if (isLow(unit) and index > start and isHigh(units[index - 1])) 0 else 1;
}

fn display(w: *Writer, units: []const u16, start: usize, end: usize) Writer.Error!void {
    var shown: [1]u16 = undefined;
    var i = start;
    while (i < end) : (i += 1) {
        const unit = units[i];
        if (unit == 9) {
            try w.writeAll("    ");
            continue;
        }
        shown[0] = if (unit < 32 or unit == 127) 63 else unit;
        // a surrogate pair must stay together: write it as one piece
        if (isHigh(shown[0]) and i + 1 < end and isLow(units[i + 1])) {
            try text_mod.writeUtf16AsUtf8(w, units[i .. i + 2]);
            i += 1;
        } else {
            try text_mod.writeUtf16AsUtf8(w, &shown);
        }
    }
}

fn digits(n: usize) usize {
    var count: usize = 1;
    var v = n;
    while (v >= 10) : (v /= 10) count += 1;
    return count;
}

fn pad(w: *Writer, count: usize, c: u8) Writer.Error!void {
    for (0..count) |_| try w.writeByte(c);
}

fn numbered(w: *Writer, number: usize, gutter: usize, units: []const u16, start: usize, end: usize) Writer.Error!void {
    try pad(w, gutter -| digits(number), ' ');
    try w.print("{d} |", .{number});
    if (end > start) {
        try w.writeByte(' ');
        try display(w, units, start, end);
    }
}

/// The compiler-style message: headline, location, source line with `^^^` under the token, and hints.
pub fn renderText(w: *Writer, diagnostic: Diagnostic, text: text_mod.Utf16Text) Writer.Error!void {
    try w.print("{s}: {s}", .{ diagnostic.severity, diagnostic.message });
    const range = diagnostic.range orelse return;
    const units = text.units;
    const line = range.start.line;
    const column = range.start.column;
    const length = range.end.offset -| range.start.offset;
    const start, const end = lineBounds(units, line);
    const first = @max(start, @min(start + column - 1, end));
    const last = @max(first, @min(first + length, end));
    var offset: usize = 0;
    for (start..first) |i| offset += width(units, i, start);
    var span: usize = 0;
    for (first..last) |i| span += width(units, i, start);
    span = @max(1, span);
    const gutter = digits(line);

    try w.writeByte('\n');
    try pad(w, gutter, ' ');
    try w.print("--> {s}:{d}:{d}\n", .{ diagnostic.source, line, column });
    try pad(w, gutter, ' ');
    try w.writeAll(" |");
    if (line > 1) {
        const ps, const pe = lineBounds(units, line - 1);
        try w.writeByte('\n');
        try numbered(w, line - 1, gutter, units, ps, pe);
    }
    try w.writeByte('\n');
    try numbered(w, line, gutter, units, start, end);
    try w.writeByte('\n');
    try pad(w, gutter, ' ');
    try w.writeAll(" | ");
    try pad(w, offset, ' ');
    try pad(w, span, '^');
    try w.writeByte(' ');
    try w.writeAll(diagnostic.label orelse "");
    for (diagnostic.hints) |hint| {
        try w.writeByte('\n');
        try pad(w, gutter, ' ');
        try w.print(" = help: {s}", .{hint.message});
    }
}

/// `renderText` into a newly allocated string.
pub fn textAlloc(a: Allocator, diagnostic: Diagnostic, text: text_mod.Utf16Text) Allocator.Error![]u8 {
    var aw: Writer.Allocating = .init(a);
    errdefer aw.deinit();
    renderText(&aw.writer, diagnostic, text) catch return error.OutOfMemory;
    return aw.toOwnedSlice();
}

/// The message of a failed parse (null if it was accepted).
pub fn formatError(a: Allocator, grammar: *const g.Grammar, failure: Failure, text: text_mod.Utf16Text, source_name: []const u8) Allocator.Error!?[]u8 {
    const diagnostic = (try diagnose(a, grammar, failure, source_name)) orelse return null;
    return try textAlloc(a, diagnostic, text);
}

/// The messages of all errors of a recovery parse, separated by blank lines, then a summary line.
/// Without recovery errors it is `formatError` of the single failure.
pub fn formatErrors(a: Allocator, grammar: *const g.Grammar, result: *const ParseResult, text: text_mod.Utf16Text, source_name: []const u8) Allocator.Error!?[]u8 {
    if (result.errors.len == 0) return formatError(a, grammar, result.failure(), text, source_name);
    var aw: Writer.Allocating = .init(a);
    errdefer aw.deinit();
    const w = &aw.writer;
    const count = result.errors.len;
    for (result.errors) |failure| {
        if (try formatError(a, grammar, failure, text, source_name)) |block| w.writeAll(block) catch return error.OutOfMemory;
        w.writeAll("\n\n") catch return error.OutOfMemory;
    }
    w.print("{d} {s} found", .{ count, if (count == 1) "error" else "errors" }) catch return error.OutOfMemory;
    if (result.truncated) w.print(" (stopped after {d}: too many errors)", .{count}) catch return error.OutOfMemory;
    return try aw.toOwnedSlice();
}

// ---- JSON and LSP: one writer, so the output is byte-identical in every language ----

const Json = union(enum) {
    null,
    number: usize,
    string: []const u8,
    object: []const Entry,
    array: []const Json,

    const Entry = struct { []const u8, Json };

    fn text(value: ?[]const u8) Json {
        return if (value) |v| .{ .string = v } else .null;
    }
};

fn escape(w: *Writer, value: []const u8) Writer.Error!void {
    try w.writeByte('"');
    for (value) |c| switch (c) {
        '"' => try w.writeAll("\\\""),
        '\\' => try w.writeAll("\\\\"),
        8 => try w.writeAll("\\b"),
        9 => try w.writeAll("\\t"),
        10 => try w.writeAll("\\n"),
        12 => try w.writeAll("\\f"),
        13 => try w.writeAll("\\r"),
        0...7, 11, 14...31 => try w.print("\\u{x:0>4}", .{c}),
        else => try w.writeByte(c),
    };
    try w.writeByte('"');
}

fn indent(w: *Writer, level: usize) Writer.Error!void {
    try w.writeByte('\n');
    try pad(w, 2 * level, ' ');
}

fn dump(w: *Writer, value: Json, pretty: bool, level: usize) Writer.Error!void {
    switch (value) {
        .null => try w.writeAll("null"),
        .number => |n| try w.print("{d}", .{n}),
        .string => |s| try escape(w, s),
        .object => |fields| {
            if (fields.len == 0) return w.writeAll("{}");
            try w.writeByte('{');
            for (fields, 0..) |entry, i| {
                if (i > 0) try w.writeByte(',');
                if (pretty) try indent(w, level + 1);
                try escape(w, entry[0]);
                try w.writeAll(if (pretty) ": " else ":");
                try dump(w, entry[1], pretty, level + 1);
            }
            if (pretty) try indent(w, level);
            try w.writeByte('}');
        },
        .array => |items| {
            if (items.len == 0) return w.writeAll("[]");
            try w.writeByte('[');
            for (items, 0..) |item, i| {
                if (i > 0) try w.writeByte(',');
                if (pretty) try indent(w, level + 1);
                try dump(w, item, pretty, level + 1);
            }
            if (pretty) try indent(w, level);
            try w.writeByte(']');
        },
    }
}

fn entries(a: Allocator, items: []const Json.Entry) Allocator.Error!Json {
    return .{ .object = try a.dupe(Json.Entry, items) };
}

fn positionObject(a: Allocator, p: Position) Allocator.Error!Json {
    return entries(a, &.{ .{ "offset", .{ .number = p.offset } }, .{ "line", .{ .number = p.line } }, .{ "column", .{ .number = p.column } } });
}

fn foundObject(a: Allocator, f: ?Found) Allocator.Error!Json {
    const found = f orelse return .null;
    return entries(a, &.{ .{ "symbol", .{ .string = found.symbol } }, .{ "text", Json.text(found.text) } });
}

fn hintsList(a: Allocator, d: Diagnostic) Allocator.Error!Json {
    const items = try a.alloc(Json, d.hints.len);
    for (d.hints, 0..) |h, i| {
        items[i] = try entries(a, &.{ .{ "kind", .{ .string = h.kind } }, .{ "message", .{ .string = h.message } }, .{ "replacement", .{ .string = h.replacement } } });
    }
    return .{ .array = items };
}

fn expectedList(a: Allocator, d: Diagnostic) Allocator.Error!Json {
    const items = try a.alloc(Json, d.expected.len);
    for (d.expected, 0..) |name, i| items[i] = .{ .string = name };
    return .{ .array = items };
}

fn jsonObject(a: Allocator, d: Diagnostic) Allocator.Error!Json {
    const range: Json = if (d.range) |r|
        try entries(a, &.{ .{ "start", try positionObject(a, r.start) }, .{ "end", try positionObject(a, r.end) } })
    else
        .null;
    return entries(a, &.{
        .{ "severity", .{ .string = d.severity } },
        .{ "code", .{ .string = d.code } },
        .{ "message", .{ .string = d.message } },
        .{ "label", Json.text(d.label) },
        .{ "source", .{ .string = d.source } },
        .{ "range", range },
        .{ "found", try foundObject(a, d.found) },
        .{ "expected", try expectedList(a, d) },
        .{ "hints", try hintsList(a, d) },
    });
}

fn point(a: Allocator, line: usize, character: usize) Allocator.Error!Json {
    return entries(a, &.{ .{ "line", .{ .number = line } }, .{ "character", .{ .number = character } } });
}

fn lspObject(a: Allocator, d: Diagnostic, tool: []const u8) Allocator.Error!Json {
    var start = try point(a, 0, 0);
    var end = try point(a, 0, 0);
    if (d.range) |r| {
        start = try point(a, r.start.line - 1, r.start.column - 1);
        end = try point(a, r.end.line - 1, r.end.column - 1);
    }
    return entries(a, &.{
        .{ "range", try entries(a, &.{ .{ "start", start }, .{ "end", end } }) },
        .{ "severity", .{ .number = 1 } },
        .{ "code", .{ .string = d.code } },
        .{ "source", .{ .string = tool } },
        .{ "message", .{ .string = d.message } },
        .{ "data", try entries(a, &.{
            .{ "file", .{ .string = d.source } },
            .{ "label", Json.text(d.label) },
            .{ "found", try foundObject(a, d.found) },
            .{ "expected", try expectedList(a, d) },
            .{ "hints", try hintsList(a, d) },
        }) },
    });
}

pub const default_tool = "kessels-gold";

/// One Diagnostic as JSON (`a` is for temporary data; an arena is best). Fixed key order, compact or `pretty`.
pub fn renderJson(a: Allocator, w: *Writer, diagnostic: Diagnostic, pretty: bool) !void {
    try dump(w, try jsonObject(a, diagnostic), pretty, 0);
}

/// A JSON array of Diagnostics.
pub fn renderJsonList(a: Allocator, w: *Writer, diagnostics: []const Diagnostic, pretty: bool) !void {
    const items = try a.alloc(Json, diagnostics.len);
    for (diagnostics, 0..) |d, i| items[i] = try jsonObject(a, d);
    try dump(w, .{ .array = items }, pretty, 0);
}

/// One Diagnostic as an LSP diagnostic object (0-based positions, `source` = `tool`).
pub fn renderLsp(a: Allocator, w: *Writer, diagnostic: Diagnostic, pretty: bool, tool: []const u8) !void {
    try dump(w, try lspObject(a, diagnostic, tool), pretty, 0);
}

/// A JSON array of LSP diagnostics.
pub fn renderLspList(a: Allocator, w: *Writer, diagnostics: []const Diagnostic, pretty: bool, tool: []const u8) !void {
    const items = try a.alloc(Json, diagnostics.len);
    for (diagnostics, 0..) |d, i| items[i] = try lspObject(a, d, tool);
    try dump(w, .{ .array = items }, pretty, 0);
}
