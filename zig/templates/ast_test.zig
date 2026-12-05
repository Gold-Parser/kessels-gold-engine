// Evaluates a Calc expression through the generated typed AST (run by run_test.sh).
const std = @import("std");
const gold = @import("gold");
const ast = @import("Calc_ast.zig");
const calc = @import("Calc_grammar.zig");

const Node = ast.Node;

const Evaluator = struct {
    pub fn visit_Ast_AddExp_AddExp_Plus_MultExp(self: *Evaluator, n: *const Node) i64 {
        return ast.accept(i64, n.children[0], self) + ast.accept(i64, n.children[2], self);
    }
    pub fn visit_Ast_AddExp_AddExp_Minus_MultExp(self: *Evaluator, n: *const Node) i64 {
        return ast.accept(i64, n.children[0], self) - ast.accept(i64, n.children[2], self);
    }
    pub fn visit_Ast_AddExp_MultExp(self: *Evaluator, n: *const Node) i64 {
        return ast.accept(i64, n.children[0], self);
    }
    pub fn visit_Ast_MultExp_MultExp_Times_NegateExp(self: *Evaluator, n: *const Node) i64 {
        return ast.accept(i64, n.children[0], self) * ast.accept(i64, n.children[2], self);
    }
    pub fn visit_Ast_MultExp_MultExp_Div_NegateExp(self: *Evaluator, n: *const Node) i64 {
        return @divTrunc(ast.accept(i64, n.children[0], self), ast.accept(i64, n.children[2], self));
    }
    pub fn visit_Ast_MultExp_NegateExp(self: *Evaluator, n: *const Node) i64 {
        return ast.accept(i64, n.children[0], self);
    }
    pub fn visit_Ast_NegateExp_Minus_Value(self: *Evaluator, n: *const Node) i64 {
        return -ast.accept(i64, n.children[1], self);
    }
    pub fn visit_Ast_NegateExp_Value(self: *Evaluator, n: *const Node) i64 {
        return ast.accept(i64, n.children[0], self);
    }
    pub fn visit_Ast_Value_Number(_: *Evaluator, n: *const Node) i64 {
        var value: i64 = 0;
        for (n.children[0].token.data.?) |unit| value = value * 10 + (unit - '0');
        return value;
    }
    pub fn visit_Ast_Value_Lparen_AddExp_Rparen(self: *Evaluator, n: *const Node) i64 {
        return ast.accept(i64, n.children[1], self);
    }
};

const Counter = struct {
    nodes: usize = 0,

    pub fn visitDefault(self: *Counter, node: *const Node) void {
        self.nodes += 1;
        ast.visitChildren(void, node, self);
    }
};

fn isNumber(_: void, t: *const gold.Token) bool {
    return std.mem.eql(u8, calc.grammar.nameOf(t.symbol), "Number");
}

const Depth = struct {
    depth: usize = 0,
    max: usize = 0,
    entered: usize = 0,
    skip_value: bool = false,

    pub fn enter(self: *Depth, t: *const gold.Token) bool {
        self.depth += 1;
        self.max = @max(self.max, self.depth);
        self.entered += 1;
        return !(self.skip_value and std.mem.eql(u8, calc.grammar.nameOf(t.symbol), "Value"));
    }

    pub fn leave(self: *Depth, _: *const gold.Token) void {
        self.depth -= 1;
    }
};

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    var buffer: [8192]u8 = undefined;
    var stdout = std.Io.File.stdout().writer(init.io, &buffer);
    const out = &stdout.interface;
    defer out.flush() catch {};
    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const grammar = calc.create();
    var parser = try gold.Parser.init(gpa, grammar);
    defer parser.deinit();
    var result = try parser.parseString("10 / 2 + 1 * (3 - 4) - -5", .{});
    defer result.deinit();
    var tree = try ast.Ast.build(gpa, result.token.?);
    defer tree.deinit();
    const root = tree.root;
    var counter: Counter = .{};
    ast.accept(void, root, &counter);
    var evaluator: Evaluator = .{};
    try out.print("value: {d}\n", .{ast.accept(i64, root, &evaluator)});
    try out.print("root: {s} rule {d} head {d}\n", .{ root.name(), root.rule(), root.head() });
    try out.print("nodes: {d} text: {s}\n", .{ counter.nodes, try root.text(arena) });

    // tree utilities on the generic parse tree
    const top = result.token.?;
    const terminals = try gold.tree.terminals(arena, top);
    try out.writeAll("terminals:");
    for (terminals, 0..) |t, i| try out.print("{s}{s}", .{ if (i == 0) " " else " ", try gold.text.utf16ToUtf8Alloc(arena, t.data.?) });
    try out.writeAll("\n");
    const numbers = try gold.tree.findAll(arena, top, {}, isNumber);
    try out.writeAll("numbers: ");
    for (numbers, 0..) |t, i| try out.print("{s}{s}", .{ if (i == 0) "" else ",", try gold.text.utf16ToUtf8Alloc(arena, t.data.?) });
    try out.writeAll("\n");
    try out.print("named: {d} {s}\n", .{
        (try gold.tree.childrenNamed(arena, grammar, top, "Add Exp")).len,
        try gold.tree.text(arena, gold.tree.childNamed(grammar, top, "Mult Exp").?),
    });
    var depth: Depth = .{};
    try gold.tree.visit(arena, top, &depth);
    try out.print("depth: {d}\n", .{depth.max});
    var skip: Depth = .{ .skip_value = true };
    try gold.tree.visit(arena, top, &skip);
    try out.print("skip-value: {d}\n", .{skip.entered});
    try out.print("sexp: {s}\n", .{try gold.tree.toSexp(arena, grammar, top, false)});
    var small = try parser.parseString("(1 + 2) * 3", .{ .trim_reductions = true });
    defer small.deinit();
    try out.writeAll("pretty:\n");
    try out.print("{s}\n", .{try gold.tree.toSexp(arena, grammar, small.token.?, true)});
}
