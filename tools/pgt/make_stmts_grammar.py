#!/usr/bin/env python3
"""make_stmts_grammar.py - writes tools/pgt/stmts_grammar.json, the grammar used by the error-recovery tests.

GOLD Parser Builder is not available here, so this builds the tables itself (SLR(1), enough for this grammar) in the
same JSON layout as calc_grammar.json, so the existing templates and pgt_expand.py can use it.

    <Program> ::= <Stmts>
    <Stmts>   ::= <Stmts> <Stmt> | <Stmt>
    <Stmt>    ::= <Expr> ';' | '{' <Stmts> '}'
    <Expr>    ::= <Expr> '+' <Term> | <Expr> '-' <Term> | <Term>
    <Term>    ::= <Term> '*' <Factor> | <Factor>
    <Factor>  ::= Number | '(' <Expr> ')'

`;` and `}` are the natural synchronizing tokens.  Usage: make_stmts_grammar.py [OUTPUT.json]
"""
import json
import sys
from pathlib import Path

TERMINALS = ["Number", "+", "-", "*", "(", ")", ";", "{", "}"]
NONTERMINALS = ["Program", "Stmts", "Stmt", "Expr", "Term", "Factor"]
RULES = [  # (head, symbols)
    ("Program", ["Stmts"]),
    ("Stmts", ["Stmts", "Stmt"]), ("Stmts", ["Stmt"]),
    ("Stmt", ["Expr", ";"]), ("Stmt", ["{", "Stmts", "}"]),
    ("Expr", ["Expr", "+", "Term"]), ("Expr", ["Expr", "-", "Term"]), ("Expr", ["Term"]),
    ("Term", ["Term", "*", "Factor"]), ("Term", ["Factor"]),
    ("Factor", ["Number"]), ("Factor", ["(", "Expr", ")"]),
]


def build():
    names = ["EOF", "Error", "Whitespace"] + TERMINALS + NONTERMINALS
    index = {n: i for i, n in enumerate(names)}
    kinds = [3, 7, 2] + [1] * len(TERMINALS) + [0] * len(NONTERMINALS)
    symbols = [{"kind": k, "name": n} for k, n in zip(kinds, names)]
    rules = [{"head": index[h], "symbols": [index[s] for s in rs],
              "description": f"<{h}> ::= " + " ".join(f"<{s}>" if s in NONTERMINALS else s for s in rs)}
             for h, rs in RULES]

    # ---- SLR(1) ----
    nts = set(NONTERMINALS)
    first = {n: set() for n in nts}
    nullable = set()
    changed = True
    while changed:
        changed = False
        for h, rs in RULES:
            before = len(first[h])
            if rs[0] in nts:
                first[h] |= first[rs[0]]
            else:
                first[h].add(rs[0])
            if len(first[h]) != before:
                changed = True
    follow = {n: set() for n in nts}
    follow["Program"].add("EOF")
    changed = True
    while changed:
        changed = False
        for h, rs in RULES:
            for i, s in enumerate(rs):
                if s not in nts:
                    continue
                before = len(follow[s])
                if i + 1 < len(rs):
                    nxt = rs[i + 1]
                    follow[s] |= first[nxt] if nxt in nts else {nxt}
                else:
                    follow[s] |= follow[h]
                if len(follow[s]) != before:
                    changed = True

    def closure(items):
        items = set(items)
        work = list(items)
        while work:
            r, d = work.pop()
            rs = RULES[r][1]
            if d < len(rs) and rs[d] in nts:
                for k, (h, _) in enumerate(RULES):
                    if h == rs[d] and (k, 0) not in items:
                        items.add((k, 0))
                        work.append((k, 0))
        return frozenset(items)

    start = closure({(0, 0)})
    states, table, order = {start: 0}, [], [start]
    trans = {}
    i = 0
    while i < len(order):
        st = order[i]
        moves = {}
        for r, d in st:
            rs = RULES[r][1]
            if d < len(rs):
                moves.setdefault(rs[d], set()).add((r, d + 1))
        for sym in sorted(moves, key=lambda s: index[s]):
            tgt = closure(moves[sym])
            if tgt not in states:
                states[tgt] = len(order)
                order.append(tgt)
            trans[(i, sym)] = states[tgt]
        i += 1
    lalr_states = []
    for i, st in enumerate(order):
        acts = {}
        for (s, sym), t in trans.items():
            if s == i:
                acts[index[sym]] = (3 if sym in nts else 1, t)
        for r, d in st:
            rs = RULES[r][1]
            if d == len(rs):
                if r == 0:  # the start rule: accepted at the end of input
                    acts[index["EOF"]] = (4, 0)
                else:
                    for la in follow[RULES[r][0]]:
                        assert index[la] not in acts, f"conflict in state {i} on {la}"
                        acts[index[la]] = (2, r)
        lalr_states.append([{"symbol": s, "action": a, "value": v} for s, (a, v) in sorted(acts.items())])

    # ---- DFA: white space, Number, one state per single-character terminal ----
    charsets = [list(map(ord, "0123456789")), [9, 10, 11, 12, 13, 32]] + [[ord(c)] for c in "+-*();{}"]
    singles = "+-*();{}"
    dfa = [{"accept": -1, "edges": [{"target": 1, "charset": 0}, {"target": 2, "charset": 1}] +
            [{"target": 3 + k, "charset": 2 + k} for k in range(len(singles))]},
           {"accept": index["Number"], "edges": [{"target": 1, "charset": 0}]},
           {"accept": 2, "edges": [{"target": 2, "charset": 1}]}]
    for c in singles:
        dfa.append({"accept": index[c], "edges": []})
    return {
        "parameters": {"Name": "Stmts", "Author": "Kessels engine tests", "Version": "0.01",
                       "About": "Statements grammar for the error-recovery tests", "CaseSensitive": "False",
                       "StartSymbol": index["Program"]},
        "symbols": symbols, "dfa": {"initial": 0, "states": dfa}, "rules": rules,
        "lalr": {"initial": 0, "states": lalr_states}, "charsets": charsets,
    }


if __name__ == "__main__":
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).with_name("stmts_grammar.json")
    out.write_text(json.dumps(build(), indent=1) + "\n")
    print("wrote", out)
