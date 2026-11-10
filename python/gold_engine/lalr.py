"""LALR state machine (``ParseToken`` of the C engine, made iterative).

Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
"""

from __future__ import annotations

from enum import Enum, auto

from .enums import ActionKind, SymbolKind
from .flat_tables import FlatTables
from .grammar import Grammar
from .token import Token
from .trace import ParseTrace


class LalrResult(Enum):
    SHIFT = auto()
    GOTO = auto()
    ACCEPT = auto()
    SYNTAX_ERROR = auto()


def _find(grammar: Grammar, state: int, symbol: int):
    for action in grammar.lalr_states[state].actions:
        if action.entry == symbol:
            return action
    return None


class LalrMachine:
    """Walks the LALR tables and owns the parse stack."""

    def __init__(self, grammar: "FlatTables | Grammar", trim_reductions: bool = False,
                 trace: ParseTrace | None = None) -> None:
        if not isinstance(grammar, FlatTables):
            grammar = FlatTables(grammar)
        self._tables = grammar
        grammar = grammar.grammar
        self._grammar = grammar
        self._trim = trim_reductions
        self._trace = trace
        self._state = grammar.initial_lalr_state
        self._stack: list[tuple[Token, int]] = []  # (token, state before shift)
        # Journal for exact error reporting: while one token is fed, every pop below the stack
        # height that existed when feed() started is remembered (``_low`` = lowest height reached).
        self._start_state = self._state
        self._low = 0
        self._journal: list[int] = []

    @property
    def state(self) -> int:
        return self._state

    def top_token(self) -> Token | None:
        return self._stack[-1][0] if self._stack else None

    def feed(self, token: Token) -> LalrResult:
        """Feed one lookahead token, performing all reductions it triggers."""
        trace = self._trace
        self._start_state = self._state
        self._low = len(self._stack)
        if self._journal:
            self._journal.clear()
        while True:
            cell = self._tables.lalr_cell(self._state, token.symbol)
            if cell == 0:
                if trace:
                    trace.write(f"LALR Syntax error: symbol {token.symbol} "
                                f"not found in LALR table {self._state}.")
                return LalrResult.SYNTAX_ERROR
            kind = cell & 7
            target = cell >> 3
            if kind == ActionKind.ACCEPT:
                if trace:
                    trace.write(f"LALR Accept: Target={target}")
                return LalrResult.ACCEPT
            if kind == ActionKind.SHIFT or kind == ActionKind.GOTO:
                self._advance(token, target, kind == ActionKind.SHIFT)
                return LalrResult.SHIFT if kind == ActionKind.SHIFT else LalrResult.GOTO
            if not self._reduce(target, token):
                return LalrResult.SYNTAX_ERROR

    def error_stack(self) -> tuple[int, ...]:
        """LALR state stack (bottom to top, ending with the current state) as it was when the
        last :meth:`feed` call started, i.e. before that token triggered any reductions."""
        below = [entry[1] for entry in self._stack[:self._low]]
        below.extend(reversed(self._journal))
        below.append(self._start_state)
        return tuple(below)

    @staticmethod
    def accepts(grammar: Grammar, states: "tuple[int, ...] | list[int]", symbol: int) -> bool:
        """Dry run: would the terminal ``symbol`` be accepted from this state stack?  Works on a
        copy of ``states`` (bottom to top); no tokens are needed, only the states."""
        stack = list(states)
        for _ in range(10_000):  # guards against cyclic (malformed) tables
            action = _find(grammar, stack[-1], symbol)
            if action is None:
                return False
            if action.kind is not ActionKind.REDUCE:
                return True  # shift or accept
            rule = grammar.rules[action.target]
            count = len(rule.symbols)
            if len(stack) <= count:
                return False
            del stack[len(stack) - count:]
            goto = _find(grammar, stack[-1], rule.head)
            if goto is None or goto.kind not in (ActionKind.SHIFT, ActionKind.GOTO):
                return False
            stack.append(goto.target)
        return False

    # -- error recovery ----------------------------------------------------

    @property
    def height(self) -> int:
        """Number of entries on the parse stack."""
        return len(self._stack)

    def accepts_at(self, height: int, symbol: int) -> bool:
        """Dry run: would the terminal ``symbol`` be accepted if the stack were cut to ``height`` entries?
        (Reductions are followed on a virtual stack; nothing is changed.)"""
        stack, tables, rules = self._stack, self._tables, self._grammar.rules
        count_now = len(stack)

        def state_at(i: int) -> int:
            return stack[i][1] if i < count_now else self._state

        base, extra = height, []
        for _ in range(10_000):  # guards against cyclic (malformed) tables
            top = extra[-1] if extra else state_at(base)
            cell = tables.lalr_cell(top, symbol)
            if cell == 0:
                return False
            if cell & 7 != ActionKind.REDUCE:
                return True  # shift or accept
            rule = rules[cell >> 3]
            pops = len(rule.symbols)
            while pops and extra:
                extra.pop()
                pops -= 1
            if pops > base:
                return False
            base -= pops
            goto = tables.lalr_cell(extra[-1] if extra else state_at(base), rule.head)
            if goto == 0 or goto & 7 not in (ActionKind.SHIFT, ActionKind.GOTO):
                return False
            extra.append(goto >> 3)
        return False

    def truncate(self, height: int) -> None:
        """Pop the parse stack down to ``height`` entries (the discarded tokens are dropped)."""
        if height < len(self._stack):
            self._state = self._stack[height][1]
            del self._stack[height:]

    # -- internals ---------------------------------------------------------

    def _advance(self, token: Token, target: int, shift: bool) -> None:
        previous = self._state
        self._state = target
        if self._trace:
            label = "Shift" if shift else "Goto"
            self._trace.write(f"LALR {label}: Lalr={self._state}")
        self._stack.append((token, previous))

    def _step_non_terminal(self, token: Token) -> bool:
        cell = self._tables.lalr_cell(self._state, token.symbol)
        kind = cell & 7
        if cell == 0 or (kind != ActionKind.SHIFT and kind != ActionKind.GOTO):
            return False
        self._advance(token, cell >> 3, kind == ActionKind.SHIFT)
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
            if len(self._stack) <= self._low:
                self._low = len(self._stack) - 1
                self._journal.append(self._stack[-1][1])
            top, top_state = self._stack.pop()
            self._state = top_state
            top.symbol = rule.head
            return self._step_non_terminal(top)

        if len(self._stack) < count:
            return False
        children: list[Token] = [None] * count  # type: ignore[list-item]
        # An empty reduction sits at the lookahead; otherwise the span is first child .. last child.
        reduction = Token(rule_index, rule.head, None, lookahead.line, lookahead.column, children,
                          lookahead.offset, lookahead.line, lookahead.column, lookahead.offset)
        for i in range(count, 0, -1):
            if len(self._stack) <= self._low:
                self._low = len(self._stack) - 1
                self._journal.append(self._stack[-1][1])
            popped, popped_state = self._stack.pop()
            if trace:
                value = f" Value='{popped.data_text}'" if popped.data is not None else ""
                trace.write(f"  + Symbol={self._name(popped.symbol)} "
                            f"RuleSymbol={self._name(rule.symbols[i - 1])}{value} "
                            f"Lalr={popped_state}")
            children[i - 1] = popped
            self._state = popped_state
            if i == count:
                reduction.end_line, reduction.end_column = popped.end_line, popped.end_column
                reduction.end_offset = popped.end_offset
            reduction.line = popped.line
            reduction.column = popped.column
            reduction.offset = popped.offset

        if trace:
            trace.write(f"Calling Lalr 1: Lalr={self._state} Symbol={self._name(rule.head)}")
        if not self._step_non_terminal(reduction):
            return False
        if trace:
            trace.write(f"Calling Lalr 2: Lalr={self._state} Symbol={self._name(lookahead.symbol)}")
        return True
