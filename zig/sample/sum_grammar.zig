// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
const gold = @import("gold");

/// Hand-built tables of the sample "Sum" grammar (see docs/DESIGN.md section 8).
const symbols = [_]gold.Symbol{
    .{ .kind = .eof, .name = "EOF" },
    .{ .kind = .@"error", .name = "Error" },
    .{ .kind = .white_space, .name = "Whitespace" },
    .{ .kind = .comment_line, .name = "//" },
    .{ .kind = .comment_start, .name = "/*" },
    .{ .kind = .comment_end, .name = "*/" },
    .{ .kind = .terminal, .name = "Number" },
    .{ .kind = .terminal, .name = "+" },
    .{ .kind = .non_terminal, .name = "Expr" },
    .{ .kind = .non_terminal, .name = "Program" },
};

const digits = gold.CharSet.fromString("0123456789");
const plus = gold.CharSet.fromString("+");
const slash = gold.CharSet.fromString("/");
const star = gold.CharSet.fromString("*");
const whitespace = gold.CharSet.fromString("\t\n\x0B\x0C\r \u{00A0}\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}");

const dfa = [_]gold.DfaState{
    .{ .accept_symbol = -1, .edges = &.{
        .{ .target_state = 1, .character_set = digits },
        .{ .target_state = 2, .character_set = plus },
        .{ .target_state = 3, .character_set = whitespace },
        .{ .target_state = 4, .character_set = slash },
        .{ .target_state = 7, .character_set = star },
    } },
    .{ .accept_symbol = 6, .edges = &.{.{ .target_state = 1, .character_set = digits }} },
    .{ .accept_symbol = 7, .edges = &.{} },
    .{ .accept_symbol = 2, .edges = &.{.{ .target_state = 3, .character_set = whitespace }} },
    .{ .accept_symbol = -1, .edges = &.{
        .{ .target_state = 5, .character_set = slash },
        .{ .target_state = 6, .character_set = star },
    } },
    .{ .accept_symbol = 3, .edges = &.{} },
    .{ .accept_symbol = 4, .edges = &.{} },
    .{ .accept_symbol = -1, .edges = &.{.{ .target_state = 8, .character_set = slash }} },
    .{ .accept_symbol = 5, .edges = &.{} },
};

const rules = [_]gold.Rule{
    .{ .head = 9, .symbols = &.{8}, .description = "<Program> ::= <Expr>" },
    .{ .head = 8, .symbols = &.{ 8, 7, 6 }, .description = "<Expr> ::= <Expr> + Number" },
    .{ .head = 8, .symbols = &.{6}, .description = "<Expr> ::= Number" },
};

const lalr = [_]gold.LalrState{
    .{ .actions = &.{
        .{ .entry = 6, .kind = .shift, .target = 1 },
        .{ .entry = 8, .kind = .goto, .target = 2 },
        .{ .entry = 9, .kind = .goto, .target = 3 },
    } },
    .{ .actions = &.{
        .{ .entry = 0, .kind = .reduce, .target = 2 },
        .{ .entry = 7, .kind = .reduce, .target = 2 },
    } },
    .{ .actions = &.{
        .{ .entry = 0, .kind = .reduce, .target = 0 },
        .{ .entry = 7, .kind = .shift, .target = 4 },
    } },
    .{ .actions = &.{.{ .entry = 0, .kind = .accept, .target = 0 }} },
    .{ .actions = &.{.{ .entry = 6, .kind = .shift, .target = 5 }} },
    .{ .actions = &.{
        .{ .entry = 0, .kind = .reduce, .target = 1 },
        .{ .entry = 7, .kind = .reduce, .target = 1 },
    } },
};

pub const grammar: gold.Grammar = .{
    .case_sensitive = true,
    .initial_symbol = 9,
    .initial_dfa_state = 0,
    .initial_lalr_state = 0,
    .symbols = &symbols,
    .rules = &rules,
    .dfa_states = &dfa,
    .lalr_states = &lalr,
};
