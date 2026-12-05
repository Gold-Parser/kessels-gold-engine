// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
//
// Root of the Zig port: `const gold = @import("gold");`
const grammar_mod = @import("grammar.zig");

pub const SymbolKind = grammar_mod.SymbolKind;
pub const ActionKind = grammar_mod.ActionKind;
pub const ParseStatus = grammar_mod.ParseStatus;
pub const LexStatus = grammar_mod.LexStatus;
pub const pascalName = grammar_mod.pascalName;
pub const CharSet = grammar_mod.CharSet;
pub const Symbol = grammar_mod.Symbol;
pub const DfaEdge = grammar_mod.DfaEdge;
pub const DfaState = grammar_mod.DfaState;
pub const Rule = grammar_mod.Rule;
pub const LalrAction = grammar_mod.LalrAction;
pub const LalrState = grammar_mod.LalrState;
pub const Grammar = grammar_mod.Grammar;

pub const text = @import("text.zig");
pub const Utf16Text = text.Utf16Text;
pub const Token = @import("token.zig").Token;
pub const TokenPool = @import("token.zig").TokenPool;
pub const Trace = @import("trace.zig").Trace;
pub const FlatTables = @import("flat_tables.zig").FlatTables;
pub const DfaTokenizer = @import("tokenizer.zig").DfaTokenizer;
pub const Lexer = @import("lexer.zig").Lexer;
pub const LalrMachine = @import("lalr.zig").LalrMachine;
pub const LalrStep = @import("lalr.zig").LalrStep;

const parser_mod = @import("parser.zig");
pub const Parser = parser_mod.Parser;
pub const ParserOptions = parser_mod.ParserOptions;
pub const ParseResult = parser_mod.ParseResult;
pub const Failure = parser_mod.Failure;

pub const tree = @import("tree.zig");
pub const diagnostics = @import("diagnostics.zig");
pub const Diagnostic = diagnostics.Diagnostic;
