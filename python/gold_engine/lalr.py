"""LALR state machine (``ParseToken`` of the C engine, made iterative).

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
"""

from __future__ import annotations

from enum import Enum, auto

from .enums import ActionKind, SymbolKind
from .grammar import Grammar, LalrAction
from .token import Token
from .trace import ParseTrace


class LalrResult(Enum):
    SHIFT = auto()
    GOTO = auto()
    ACCEPT = auto()
    SYNTAX_ERROR = auto()


class LalrMachine:
    """Walks the LALR tables and owns the parse stack."""

    def __init__(self, grammar: Grammar, trim_reductions: bool = False,
                 trace: ParseTrace | None = None) -> None:
        self._grammar = grammar
        self._trim = trim_reductions
        self._trace = trace
        self._state = grammar.initial_lalr_state
        self._stack: list[tuple[Token, int]] = []  # (token, state before shift)

    @property
    def state(self) -> int:
        return self._state

    def top_token(self) -> Token | None:
        return self._stack[-1][0] if self._stack else None

    def feed(self, token: Token) -> LalrResult:
        """Feed one lookahead token, performing all reductions it triggers."""
        trace = self._trace
        while True:
            action = self._find_action(token.symbol)
            if action is None:
                if trace:
                    trace.write(f"LALR Syntax error: symbol {token.symbol} "
                                f"not found in LALR table {self._state}.")
                return LalrResult.SYNTAX_ERROR
            kind = action.kind
            if kind is ActionKind.ACCEPT:
                if trace:
                    trace.write(f"LALR Accept: Target={action.target}")
                return LalrResult.ACCEPT
            if kind is ActionKind.SHIFT or kind is ActionKind.GOTO:
                self._advance(token, action)
                return LalrResult.SHIFT if kind is ActionKind.SHIFT else LalrResult.GOTO
            if not self._reduce(action.target, token):
                return LalrResult.SYNTAX_ERROR

    # -- internals ---------------------------------------------------------

    def _find_action(self, symbol: int) -> LalrAction | None:
        for action in self._grammar.lalr_states[self._state].actions:
            if action.entry == symbol:
                return action
        return None

    def _advance(self, token: Token, action: LalrAction) -> None:
        previous = self._state
        self._state = action.target
        if self._trace:
            label = "Shift" if action.kind is ActionKind.SHIFT else "Goto"
            self._trace.write(f"LALR {label}: Lalr={self._state}")
        self._stack.append((token, previous))

    def _step_non_terminal(self, token: Token) -> bool:
        action = self._find_action(token.symbol)
        if action is None or action.kind not in (ActionKind.SHIFT, ActionKind.GOTO):
            return False
        self._advance(token, action)
        return True

    def _name(self, symbol: int) -> str:
        return f"{self._grammar.symbols[symbol].name}[{symbol}]"

    def _reduce(self, rule_index: int, lookahead: Token) -> bool:
        grammar, trace = self._grammar, self._trace
        rule = grammar.rules[rule_index]
        if trace:
            trace.write(f"LALR Reduce: Lalr={self._state} TargetRule={self._name(rule.head)}"
                        f" ==> {rule.description}")

        count = len(rule.symbols)
        if (self._trim and count == 1
                and grammar.symbols[rule.symbols[0]].kind is SymbolKind.NON_TERMINAL):
            if trace:
                trace.write("LALR TrimReduction.")
            if not self._stack:
                return False
            top, top_state = self._stack.pop()
            self._state = top_state
            top.symbol = rule.head
            return self._step_non_terminal(top)

        if len(self._stack) < count:
            return False
        children: list[Token] = [None] * count  # type: ignore[list-item]
        reduction = Token(rule_index, rule.head, None, lookahead.line, lookahead.column, children)
        for i in range(count, 0, -1):
            popped, popped_state = self._stack.pop()
            if trace:
                value = f" Value='{popped.data_text}'" if popped.data is not None else ""
                trace.write(f"  + Symbol={self._name(popped.symbol)} "
                            f"RuleSymbol={self._name(rule.symbols[i - 1])}{value} "
                            f"Lalr={popped_state}")
            children[i - 1] = popped
            self._state = popped_state
            reduction.line = popped.line
            reduction.column = popped.column

        if trace:
            trace.write(f"Calling Lalr 1: Lalr={self._state} Symbol={self._name(rule.head)}")
        if not self._step_non_terminal(reduction):
            return False
        if trace:
            trace.write(f"Calling Lalr 2: Lalr={self._state} Symbol={self._name(lookahead.symbol)}")
        return True
