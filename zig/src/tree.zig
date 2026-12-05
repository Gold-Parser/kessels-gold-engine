// Tree utilities: walking, visiting, searching, text extraction and S-expressions.
//
// An add-on: nothing in the engine core uses it. Every function is iterative, so very deep trees (long
// left-recursive chains) are safe. Identical in design in every language port; see docs/TREE.md.
// Functions that return memory allocate it from `gpa` and the caller frees it.
const std = @import("std");
const Allocator = std.mem.Allocator;
const g = @import("grammar.zig");
const Token = @import("token.zig").Token;
const text_mod = @import("text.zig");

/// Depth-first, pre-order walk (a node before its children, children left to right).
pub const Walker = struct {
    gpa: Allocator,
    stack: std.ArrayList(*const Token) = .empty,

    pub fn deinit(self: *Walker) void {
        self.stack.deinit(self.gpa);
    }

    pub fn next(self: *Walker) Allocator.Error!?*const Token {
        const token = self.stack.pop() orelse return null;
        var i = token.children.len;
        while (i > 0) {
            i -= 1;
            try self.stack.append(self.gpa, token.children[i]);
        }
        return token;
    }
};

pub fn walk(gpa: Allocator, root: *const Token) Allocator.Error!Walker {
    var walker: Walker = .{ .gpa = gpa };
    errdefer walker.deinit();
    try walker.stack.append(gpa, root);
    return walker;
}

/// Calls `visitor.enter(token) bool` before and `visitor.leave(token)` after the children of every node (both
/// optional, and must be `pub`). `enter` returning false skips the children. `visitor` is a pointer to a struct.
pub fn visit(gpa: Allocator, root: *const Token, visitor: anytype) Allocator.Error!void {
    const V = switch (@typeInfo(@TypeOf(visitor))) {
        .pointer => |p| p.child,
        else => @TypeOf(visitor),
    };
    const Item = struct { token: *const Token, leaving: bool };
    var stack: std.ArrayList(Item) = .empty;
    defer stack.deinit(gpa);
    try stack.append(gpa, .{ .token = root, .leaving = false });
    while (stack.pop()) |item| {
        if (item.leaving) {
            if (@hasDecl(V, "leave")) visitor.leave(item.token);
            continue;
        }
        const descend = if (@hasDecl(V, "enter")) visitor.enter(item.token) else true;
        try stack.append(gpa, .{ .token = item.token, .leaving = true });
        if (descend) {
            var i = item.token.children.len;
            while (i > 0) {
                i -= 1;
                try stack.append(gpa, .{ .token = item.token.children[i], .leaving = false });
            }
        }
    }
}

/// The terminals below `root` (or `root` itself), left to right.
pub fn terminals(gpa: Allocator, root: *const Token) Allocator.Error![]*const Token {
    var out: std.ArrayList(*const Token) = .empty;
    errdefer out.deinit(gpa);
    var walker = try walk(gpa, root);
    defer walker.deinit();
    while (try walker.next()) |token| {
        if (!token.isReduction()) try out.append(gpa, token);
    }
    return out.toOwnedSlice(gpa);
}

/// The texts of all terminals below `root`, concatenated, as UTF-8.
pub fn text(gpa: Allocator, root: *const Token) Allocator.Error![]u8 {
    var aw: std.Io.Writer.Allocating = .init(gpa);
    errdefer aw.deinit();
    var walker = try walk(gpa, root);
    defer walker.deinit();
    while (try walker.next()) |token| {
        if (token.data) |data| text_mod.writeUtf16AsUtf8(&aw.writer, data) catch return error.OutOfMemory;
    }
    return aw.toOwnedSlice();
}

pub fn symbolName(grammar: *const g.Grammar, token: *const Token) []const u8 {
    return grammar.nameOf(token.symbol);
}

/// All tokens for which `predicate(context, token)` holds, in walk order.
pub fn findAll(gpa: Allocator, root: *const Token, context: anytype, comptime predicate: fn (@TypeOf(context), *const Token) bool) Allocator.Error![]*const Token {
    var out: std.ArrayList(*const Token) = .empty;
    errdefer out.deinit(gpa);
    var walker = try walk(gpa, root);
    defer walker.deinit();
    while (try walker.next()) |token| {
        if (predicate(context, token)) try out.append(gpa, token);
    }
    return out.toOwnedSlice(gpa);
}

/// The first token for which `predicate(context, token)` holds, in walk order.
pub fn findFirst(gpa: Allocator, root: *const Token, context: anytype, comptime predicate: fn (@TypeOf(context), *const Token) bool) Allocator.Error!?*const Token {
    var walker = try walk(gpa, root);
    defer walker.deinit();
    while (try walker.next()) |token| {
        if (predicate(context, token)) return token;
    }
    return null;
}

/// The direct children of `token` whose symbol has the given name.
pub fn childrenNamed(gpa: Allocator, grammar: *const g.Grammar, token: *const Token, name: []const u8) Allocator.Error![]*const Token {
    var out: std.ArrayList(*const Token) = .empty;
    errdefer out.deinit(gpa);
    for (token.children) |child| {
        if (std.mem.eql(u8, symbolName(grammar, child), name)) try out.append(gpa, child);
    }
    return out.toOwnedSlice(gpa);
}

/// The first direct child of `token` whose symbol has the given name.
pub fn childNamed(grammar: *const g.Grammar, token: *const Token, name: []const u8) ?*const Token {
    for (token.children) |child| {
        if (std.mem.eql(u8, symbolName(grammar, child), name)) return child;
    }
    return null;
}

const Frame = struct {
    token: *const Token,
    indent: usize,
    block: bool,
    next: usize = 0,
};

/// The tree as an S-expression: `(Symbol child ...)`, terminals as atoms. With `pretty`, a node that has
/// nonterminal children is spread over lines, indented two spaces per level.
pub fn toSexp(gpa: Allocator, grammar: *const g.Grammar, root: *const Token, pretty: bool) Allocator.Error![]u8 {
    var aw: std.Io.Writer.Allocating = .init(gpa);
    errdefer aw.deinit();
    var stack: std.ArrayList(Frame) = .empty;
    defer stack.deinit(gpa);
    const w = &aw.writer;
    sexpInto(gpa, w, &stack, grammar, root, pretty) catch return error.OutOfMemory;
    return aw.toOwnedSlice();
}

fn spaces(w: *std.Io.Writer, count: usize) !void {
    for (0..count) |_| try w.writeByte(' ');
}

fn open(gpa: Allocator, w: *std.Io.Writer, stack: *std.ArrayList(Frame), grammar: *const g.Grammar, token: *const Token, indent: usize, newline: bool, pretty: bool) !void {
    var block = false;
    if (pretty) {
        for (token.children) |child| {
            if (child.isReduction()) {
                block = true;
                break;
            }
        }
    }
    if (newline) {
        try w.writeByte('\n');
        try spaces(w, indent * 2);
    }
    try w.writeByte('(');
    var name_buf: std.ArrayList(u8) = .empty;
    defer name_buf.deinit(gpa);
    for (symbolName(grammar, token)) |c| try name_buf.append(gpa, if (c == ' ') '_' else c);
    try writeAtom(w, name_buf.items);
    try stack.append(gpa, .{ .token = token, .indent = indent, .block = block });
}

fn writeTerminal(gpa: Allocator, w: *std.Io.Writer, token: *const Token) !void {
    const utf8 = try text_mod.utf16ToUtf8Alloc(gpa, token.data orelse &.{});
    defer gpa.free(utf8);
    try writeAtom(w, utf8);
}

fn sexpInto(gpa: Allocator, w: *std.Io.Writer, stack: *std.ArrayList(Frame), grammar: *const g.Grammar, root: *const Token, pretty: bool) !void {
    if (root.isReduction()) {
        try open(gpa, w, stack, grammar, root, 0, false, pretty);
    } else {
        try writeTerminal(gpa, w, root);
    }
    while (stack.items.len > 0) {
        const index = stack.items.len - 1;
        const frame = stack.items[index];
        if (frame.next >= frame.token.children.len) {
            try w.writeByte(')');
            _ = stack.pop();
            continue;
        }
        stack.items[index].next += 1;
        const child = frame.token.children[frame.next];
        if (child.isReduction()) {
            if (!frame.block) try w.writeByte(' ');
            try open(gpa, w, stack, grammar, child, frame.indent + 1, frame.block, pretty);
        } else if (frame.block) {
            try w.writeByte('\n');
            try spaces(w, (frame.indent + 1) * 2);
            try writeTerminal(gpa, w, child);
        } else {
            try w.writeByte(' ');
            try writeTerminal(gpa, w, child);
        }
    }
}

/// Writes a value as an S-expression atom: bare when it is non-empty and made of printable ASCII without
/// `( ) " ; \`, otherwise quoted with backslash escapes for `\ " \n \r \t`.
pub fn writeAtom(w: *std.Io.Writer, value: []const u8) std.Io.Writer.Error!void {
    var bare = value.len > 0;
    for (value) |c| {
        if (c < 33 or c > 126 or c == '(' or c == ')' or c == '"' or c == ';' or c == '\\') {
            bare = false;
            break;
        }
    }
    if (bare) return w.writeAll(value);
    try w.writeByte('"');
    for (value) |c| {
        switch (c) {
            '\\' => try w.writeAll("\\\\"),
            '"' => try w.writeAll("\\\""),
            '\n' => try w.writeAll("\\n"),
            '\r' => try w.writeAll("\\r"),
            '\t' => try w.writeAll("\\t"),
            else => try w.writeByte(c),
        }
    }
    try w.writeByte('"');
}

/// `writeAtom` into a newly allocated string.
pub fn atom(gpa: Allocator, value: []const u8) Allocator.Error![]u8 {
    var aw: std.Io.Writer.Allocating = .init(gpa);
    errdefer aw.deinit();
    writeAtom(&aw.writer, value) catch return error.OutOfMemory;
    return aw.toOwnedSlice();
}
