#!/usr/bin/env python3
"""make_kw_grammar.py - writes tools/pgt/kw_grammar.json, the grammar used by the "did you mean" tests.

Like make_stmts_grammar.py (GOLD Parser Builder is not available here) it builds SLR(1) tables and a DFA itself, in
the layout of calc_grammar.json. This grammar has keywords next to an identifier class, which is what the hints need:

    <Program> ::= <Stmts>
    <Stmts>   ::= <Stmts> <Stmt> | <Stmt>
    <Stmt>    ::= 'print' <Expr> ';' | Id '=' <Expr> ';' | 'while' <Expr> 'do' <Stmt>
                | 'if' <Expr> 'then' <Stmt> | '{' <Stmts> '}'
    <Expr>    ::= <Expr> '+' <Term> | <Term>
    <Term>    ::= Id | Number | '(' <Expr> ')'

Keywords are lower case and case sensitive; any other word is an Id.  Usage: make_kw_grammar.py [OUTPUT.json]
"""
import json
import sys
from pathlib import Path

KEYWORDS = ["print", "while", "do", "if", "then"]
SINGLES = "=+;(){}"
TERMINALS = ["Id", "Number"] + KEYWORDS + list(SINGLES)
NONTERMINALS = ["Program", "Stmts", "Stmt", "Expr", "Term"]
RULES = [  # (head, symbols)
    ("Program", ["Stmts"]),
    ("Stmts", ["Stmts", "Stmt"]), ("Stmts", ["Stmt"]),
    ("Stmt", ["print", "Expr", ";"]), ("Stmt", ["Id", "=", "Expr", ";"]),
    ("Stmt", ["while", "Expr", "do", "Stmt"]), ("Stmt", ["if", "Expr", "then", "Stmt"]),
    ("Stmt", ["{", "Stmts", "}"]),
    ("Expr", ["Expr", "+", "Term"]), ("Expr", ["Term"]),
    ("Term", ["Id"]), ("Term", ["Number"]), ("Term", ["(", "Expr", ")"]),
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

    # ---- DFA: white space, Number, single characters, keywords (a trie that falls back to Id), Id ----
    charsets = []

    def charset(chars):
        units = sorted(set(map(ord, chars)))
        if units not in charsets:
            charsets.append(units)
        return charsets.index(units)

    letters = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_"
    idchars = letters + "0123456789"
    dfa = [{"accept": -1, "edges": []}]  # 0: start
    number, white, ident = len(dfa), len(dfa) + 1, len(dfa) + 2
    dfa += [{"accept": index["Number"], "edges": [{"target": number, "charset": charset("0123456789")}]},
            {"accept": 2, "edges": [{"target": white, "charset": charset("\t\n\v\f\r ")}]},
            {"accept": index["Id"], "edges": []}]  # edges filled in below
    dfa[ident]["edges"].append({"target": ident, "charset": charset(idchars)})
    dfa[0]["edges"] += [{"target": number, "charset": charset("0123456789")},
                        {"target": white, "charset": charset("\t\n\v\f\r ")}]
    for c in SINGLES:
        dfa.append({"accept": index[c], "edges": []})
        dfa[0]["edges"].append({"target": len(dfa) - 1, "charset": charset(c)})
    nodes = {"": 0}  # trie prefix -> DFA state (the empty prefix is the start state)

    def node(prefix):
        if prefix not in nodes:
            nodes[prefix] = len(dfa)
            dfa.append({"accept": index[prefix] if prefix in KEYWORDS else index["Id"], "edges": []})
        return nodes[prefix]

    for word in KEYWORDS:
        for k in range(1, len(word) + 1):
            node(word[:k])
    for prefix, state in sorted(nodes.items(), key=lambda kv: kv[1]):
        nxt = sorted({w[len(prefix)] for w in KEYWORDS if w.startswith(prefix) and len(w) > len(prefix)})
        for c in nxt:
            dfa[state]["edges"].append({"target": nodes[prefix + c], "charset": charset(c)})
        rest = [c for c in (idchars if prefix else letters) if c not in nxt]
        dfa[state]["edges"].append({"target": ident, "charset": charset(rest)})
    return {
        "parameters": {"Name": "Kw", "Author": "Kessels engine tests", "Version": "0.01",
                       "About": "Keyword grammar for the did-you-mean tests", "CaseSensitive": "True",
                       "StartSymbol": index["Program"]},
        "symbols": symbols, "dfa": {"initial": 0, "states": dfa}, "rules": rules,
        "lalr": {"initial": 0, "states": lalr_states}, "charsets": charsets,
    }


if __name__ == "__main__":
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).with_name("kw_grammar.json")
    out.write_text(json.dumps(build(), indent=1) + "\n")
    print("wrote", out)
