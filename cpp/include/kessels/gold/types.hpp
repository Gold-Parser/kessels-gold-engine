// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#pragma once

namespace kessels::gold {

/// SymbolStruct.Kind values defined by GOLD (SYMBOL* defines in engine.h).
enum class SymbolKind : int {
    NonTerminal = 0,
    Terminal = 1,
    WhiteSpace = 2,
    Eof = 3,
    CommentStart = 4,
    CommentEnd = 5,
    CommentLine = 6,
    Error = 7,
};

/// ActionStruct.Action values defined by GOLD (ACTION* defines in engine.h).
enum class ActionKind : int {
    Shift = 1,
    Reduce = 2,
    Goto = 3,
    Accept = 4,
};

/// Return values of Parse() (PARSE* defines in engine.h).
enum class ParseStatus : int {
    Accept = 0,
    LexicalError = 1,
    TokenError = 2,
    SyntaxError = 3,
    CommentError = 4,
    MemoryError = 5,
};

/// GOLD convention hard-coded by the C engine: symbol 0 is EOF, symbol 1 is Error.
inline constexpr int eof_symbol_index = 0;
inline constexpr int error_symbol_index = 1;

}  // namespace kessels::gold
