// Benchmark: tokenizer-only and full parse of a large Calc input. Usage: bench FILE [rounds]
const std = @import("std");
const gold = @import("gold");
const calc = @import("Calc_grammar.zig");

fn seconds(start: std.Io.Timestamp, io: std.Io) f64 {
    const elapsed = start.untilNow(io, .awake);
    return @as(f64, @floatFromInt(elapsed.toNanoseconds())) / 1e9;
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const io = init.io;
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const args = try init.minimal.args.toSlice(arena_state.allocator());
    const rounds: usize = if (args.len > 2) try std.fmt.parseInt(usize, args[2], 10) else 5;
    var text = try gold.Utf16Text.fromFile(gpa, io, args[1]);
    defer text.deinit(gpa);
    const grammar = calc.create();
    const mb = @as(f64, @floatFromInt(text.length())) / 1e6;
    var parser = try gold.Parser.init(gpa, grammar);
    defer parser.deinit();
    var best_lex: f64 = 1e9;
    var best_parse: f64 = 1e9;
    var tokens: usize = 0;
    for (0..rounds) |_| {
        var start = std.Io.Timestamp.now(io, .awake);
        {
            var arena = std.heap.ArenaAllocator.init(gpa);
            defer arena.deinit();
            var tokenizer = gold.DfaTokenizer.init(&TOKENIZER_ARG, text.units);
            var pool = gold.TokenPool.init(arena.allocator());
            var count: usize = 0;
            while ((try tokenizer.nextToken(&pool)).?.symbol != 0) count += 1;
            tokens = count;
            best_lex = @min(best_lex, seconds(start, io));
        }

        start = std.Io.Timestamp.now(io, .awake);
        var result = try parser.parseBorrowed(text, .{ .trim_reductions = true });
        defer result.deinit();
        if (result.status != .accept) return error.ParseFailed;
        best_parse = @min(best_parse, seconds(start, io));
    }
    var buffer: [512]u8 = undefined;
    var stdout = std.Io.File.stdout().writer(io, &buffer);
    try stdout.interface.print("input {d:.1} MB, {d} tokens | tokenize {d:.3} s ({d:.0} MB/s) | parse {d:.3} s ({d:.0} MB/s)\n", .{ mb, tokens, best_lex, mb / best_lex, best_parse, mb / best_parse });
    try stdout.interface.flush();
}
