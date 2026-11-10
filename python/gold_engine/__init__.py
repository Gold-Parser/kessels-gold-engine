"""Python port of the Kessels engine for GOLD (table driven DFA + LALR parser).

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
"""

from .diagnostics import exact_expected_symbols, expected_symbols, format_error, format_errors
from .enums import EOF_SYMBOL, ERROR_SYMBOL, ActionKind, ParseStatus, SymbolKind
from .flat_tables import FlatTables
from .grammar import (CharSet, DfaEdge, DfaState, Grammar, LalrAction, LalrState,
                      Rule, Symbol)
from .lalr import LalrMachine, LalrResult
from .lexer import Lexer, LexStatus
from .parser import Parser, ParseResult, ParserOptions
from .text import Utf16Text, decode_units
from .token import Token
from .tokenizer import DfaTokenizer
from .trace import ConsoleTrace, ParseTrace

__all__ = [
    "EOF_SYMBOL", "ERROR_SYMBOL", "ActionKind", "ParseStatus", "SymbolKind",
    "CharSet", "DfaEdge", "DfaState", "Grammar", "LalrAction", "LalrState", "Rule", "Symbol",
    "FlatTables", "Lexer", "LexStatus", "LalrMachine", "LalrResult", "Parser", "ParseResult", "ParserOptions",
    "exact_expected_symbols", "expected_symbols", "format_error", "format_errors", "Utf16Text", "decode_units", "Token", "DfaTokenizer", "ConsoleTrace", "ParseTrace",
]
