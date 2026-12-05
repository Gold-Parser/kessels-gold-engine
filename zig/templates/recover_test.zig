// Error-recovery test: parses fixed inputs with the Stmts grammar and prints what was found (run by run_test.sh).
// The output is compared with tools/pgt/recover_expected.txt, which every language reproduces.
const std = @import("std");
const gold = @import("gold");
const stmts = @import("Stmts_grammar.zig");
const kw_tables = @import("Kw_grammar.zig");

const Case = struct { source: []const u8, sync: []const []const u8, limit: usize };

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    var buffer: [8192]u8 = undefined;
    var stdout = std.Io.File.stdout().writer(init.io, &buffer);
    const out = &stdout.interface;
    defer out.flush() catch {};
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const grammar = stmts.create();
    const sync: []const []const u8 = &.{ ";", "}" };
    const cases = [_]Case{
        .{ .source = "1 + 2; 3 * 4;", .sync = sync, .limit = 100 },
        .{ .source = "1 + ; 2 * 3;", .sync = sync, .limit = 100 },
        .{ .source = "1 2; 3 + ; 4 * ; 5;", .sync = sync, .limit = 100 },
        .{ .source = "{ 1 + ; 2; } 3;", .sync = sync, .limit = 100 },
        .{ .source = "1 + 2; $ 3; 4 @ 5;", .sync = sync, .limit = 100 },
        .{ .source = "(1 +; 2; 3;", .sync = sync, .limit = 100 },
        .{ .source = "4; (1 + ; 5;", .sync = sync, .limit = 100 },
        .{ .source = "1 + 2", .sync = sync, .limit = 100 },
        .{ .source = "1; 2 + 3", .sync = sync, .limit = 100 },
        .{ .source = "1 +\n;\n2 * ;\n3;", .sync = sync, .limit = 100 },
        .{ .source = "1 2; 3 + ; 4 * ; 5;", .sync = sync, .limit = 2 },
        .{ .source = "1 + ; 2;", .sync = &.{}, .limit = 100 },
    };
    var parser = try gold.Parser.init(gpa, grammar);
    defer parser.deinit();
    var number: usize = 0;
    for (cases) |case| {
        number += 1;
        var result = try parser.parseString(case.source, .{ .trim_reductions = true, .sync_tokens = case.sync, .max_errors = case.limit });
        defer result.deinit();
        const text = try gold.Utf16Text.fromUtf8(arena, case.source);
        const label = if (case.limit != 100) "max_errors=2" else if (case.sync.len == 0) "no recovery" else "sync ; }";
        const shown = try std.mem.replaceOwned(u8, arena, case.source, "\n", "\\n");
        try out.print("== {d}: {s}  [{s}] ==\n", .{ number, shown, label });
        try out.print("status: {s}\n", .{gold.pascalName(result.status)});
        try out.print("errors: {d}\n", .{result.errors.len});
        try out.print("truncated: {s}\n", .{if (result.truncated) "true" else "false"});
        if (result.tree) |tree| {
            try out.print("tree: {s}\n", .{try gold.tree.toSexp(arena, grammar, tree, false)});
        } else {
            try out.writeAll("tree: (none)\n");
        }
        if (try gold.diagnostics.formatErrors(arena, grammar, &result, text, "input.txt")) |message| {
            try out.print("diagnostics:\n{s}\n", .{message});
            const errors = try gold.diagnostics.diagnoseAll(arena, grammar, &result, "input.txt");
            try out.writeAll("json:\n");
            try gold.diagnostics.renderJsonList(arena, out, errors, false);
            try out.writeAll("\nlsp:\n");
            try gold.diagnostics.renderLspList(arena, out, errors, false, gold.diagnostics.default_tool);
            try out.writeByte('\n');
        }
        try out.writeByte('\n');
    }
    if (parser.parseString("1;", .{ .sync_tokens = &.{"nope"} })) |*accepted| {
        var r = accepted.*;
        r.deinit();
        try out.writeAll("unknown sync token: accepted (wrong)\n");
    } else |err| {
        try out.writeAll(if (err == error.UnknownSyncToken) "unknown sync token: rejected\n" else "unknown sync token: wrong error\n");
    }

    // "did you mean": the Kw grammar has keywords next to an identifier class (see tools/pgt/make_kw_grammar.py)
    const kw = kw_tables.create();
    var kw_parser = try gold.Parser.init(gpa, kw);
    defer kw_parser.deinit();
    const hint_cases = [_][]const u8{
        "if x thne y = 1;",
        "while x dp y = 1;",
        "if x THEN y = 1;",
        "if x thn y = 1;",
        "if x thenn y = 1;",
        "if x qqqq y = 1;",
        "if x then;",
        "print 1",
        "while x d y = 1;",
        "pritn 1;",
        "print if;",
        "if x then y = 1; while (x dooo",
    };
    number = 0;
    for (hint_cases) |source| {
        number += 1;
        const text = try gold.Utf16Text.fromUtf8(arena, source);
        var result = try kw_parser.parseString(source, .{ .trim_reductions = true });
        defer result.deinit();
        const diagnostic = (try gold.diagnostics.diagnose(arena, kw, result.failure(), "input.txt")).?;
        try out.print("== hint {d}: {s} ==\n", .{ number, source });
        try gold.diagnostics.renderText(out, diagnostic, text);
        try out.writeAll("\njson:\n");
        try gold.diagnostics.renderJson(arena, out, diagnostic, false);
        try out.writeAll("\nlsp:\n");
        try gold.diagnostics.renderLsp(arena, out, diagnostic, false, gold.diagnostics.default_tool);
        try out.writeAll("\n\n");
    }
}
