"""Tree utilities: walking, visiting, searching, text extraction and S-expressions.

An add-on module: nothing in the engine core imports it (``from gold_engine.tree import ...``).
Every function is iterative, so very deep trees (long left-recursive chains) are safe.
The module is identical in design in every language port; see docs/TREE.md.
"""

from __future__ import annotations

from typing import Callable, Iterator

from .grammar import Grammar
from .token import Token

Predicate = Callable[[Token], bool]


def walk(root: Token) -> Iterator[Token]:
    """Every token of the tree, parents before children, children in order (pre-order)."""
    stack = [root]
    while stack:
        token = stack.pop()
        yield token
        stack.extend(reversed(token.children))


def visit(root: Token, enter: Callable[[Token], object] | None = None,
          leave: Callable[[Token], object] | None = None) -> None:
    """Depth-first visit with callbacks.

    ``enter(token)`` runs before the children; returning ``False`` skips them (``leave`` still runs).
    ``leave(token)`` runs after the children.  Either callback may be ``None``.
    """
    stack: list[tuple[Token, bool]] = [(root, False)]
    while stack:
        token, leaving = stack.pop()
        if leaving:
            if leave is not None:
                leave(token)
            continue
        descend = True if enter is None else enter(token) is not False
        stack.append((token, True))
        if descend:
            stack.extend((child, False) for child in reversed(token.children))


def terminals(root: Token) -> Iterator[Token]:
    """The terminals of the tree in source order."""
    return (token for token in walk(root) if not token.is_reduction)


def text(root: Token) -> str:
    """The texts of all terminals concatenated (no separators)."""
    return "".join(token.data_text or "" for token in terminals(root))


def symbol_name(grammar: Grammar, token: Token) -> str:
    """Name of the token's symbol (for a reduction: the rule's nonterminal)."""
    return grammar.symbols[token.symbol].name


def find_all(root: Token, predicate: Predicate) -> list[Token]:
    """All tokens (pre-order) for which ``predicate`` is true."""
    return [token for token in walk(root) if predicate(token)]


def find_first(root: Token, predicate: Predicate) -> Token | None:
    """The first token (pre-order) for which ``predicate`` is true, else ``None``."""
    return next((token for token in walk(root) if predicate(token)), None)


def children_named(grammar: Grammar, token: Token, name: str) -> list[Token]:
    """The direct children whose symbol is called ``name``."""
    return [child for child in token.children if grammar.symbols[child.symbol].name == name]


def child_named(grammar: Grammar, token: Token, name: str) -> Token | None:
    """The first direct child whose symbol is called ``name``, else ``None``."""
    return next((child for child in token.children if grammar.symbols[child.symbol].name == name), None)


def to_sexp(grammar: Grammar, root: Token, pretty: bool = False) -> str:
    """The tree as an S-expression.

    A reduction is ``(Name child ...)`` with spaces in the name written as ``_``; a terminal is its text.
    Text is written bare when it is non-empty and made of the characters ``!``..``~`` except ``( ) " ; \\``;
    otherwise it is double-quoted with ``\\"``, ``\\\\``, ``\\n``, ``\\r`` and ``\\t`` escapes.

    ``pretty=True`` puts every child of a reduction that has a reduction child on its own line,
    indented two spaces per level; a reduction whose children are all terminals stays on one line.
    """
    out: list[str] = []
    # frame: [token, next child index, indent, block]; block = children on their own lines
    stack: list[list] = []

    def open_reduction(token: Token, indent: int, newline: bool) -> None:
        block = pretty and any(child.is_reduction for child in token.children)
        if newline:
            out.append("\n" + "  " * indent)
        out.append("(" + atom(symbol_name(grammar, token).replace(" ", "_")))
        stack.append([token, 0, indent, block])

    if root.is_reduction:
        open_reduction(root, 0, False)
    else:
        out.append(atom(root.data_text or ""))
    while stack:
        frame = stack[-1]
        token, index, indent, block = frame
        if index >= len(token.children):
            out.append(")")
            stack.pop()
            continue
        frame[1] += 1
        child = token.children[index]
        if child.is_reduction:
            if block:
                open_reduction(child, indent + 1, True)
            else:
                out.append(" ")
                open_reduction(child, indent + 1, False)
        elif block:
            out.append("\n" + "  " * (indent + 1) + atom(child.data_text or ""))
        else:
            out.append(" " + atom(child.data_text or ""))
    return "".join(out)


_UNSAFE = set('()";\\')


def atom(value: str) -> str:
    """``value`` as an S-expression atom: bare when safe, otherwise quoted and escaped (see :func:`to_sexp`)."""
    if value and all("!" <= c <= "~" and c not in _UNSAFE for c in value):
        return value
    escaped = value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")
    return f'"{escaped}"'
