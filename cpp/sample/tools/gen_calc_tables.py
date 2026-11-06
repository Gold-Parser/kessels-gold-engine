#!/usr/bin/env python3
"""Generates ../calc_grammar.hpp: the DFA and LALR(1) tables of the Calc grammar.

This does what GOLD Parser Builder does for the .grm below (no GOLD needed): it builds the
lexer DFA from the terminal definitions and the LALR(1) tables from the rules, and writes them
in the exact table shape the Kessels engine consumes. Shift/reduce or reduce/reduce conflicts
abort generation.

    "Start Symbol" = <Add Exp>
    Number     = {Digit}+
    Whitespace = {Whitespace}+
    <Add Exp>    ::= <Add Exp> '+' <Mult Exp> | <Add Exp> '-' <Mult Exp> | <Mult Exp>
    <Mult Exp>   ::= <Mult Exp> '*' <Negate Exp> | <Mult Exp> '/' <Negate Exp> | <Negate Exp>
    <Negate Exp> ::= '-' <Value> | <Value>
    <Value>      ::= Number | '(' <Add Exp> ')'

Note: the original grammar text has <Value> ::= 'Number' (quoted). In GOLD that would be the
literal text "Number", not the digit terminal; it is treated here as the terminal Number.
"""
import json
import sys
from pathlib import Path

# ---- grammar definition ---------------------------------------------------------------
FIXED = [("Eof", "EOF"), ("Error", "Error"), ("Whitespace", "Whitespace")]   # engine convention: 0 = EOF, 1 = Error
TERMINALS = [("Number", "Number"), ("Plus", "+"), ("Minus", "-"), ("Star", "*"),
             ("Slash", "/"), ("LParen", "("), ("RParen", ")")]   # (C++ id, GOLD name)
NONTERMINALS = [("AddExp", "Add Exp"), ("MultExp", "Mult Exp"),
                ("NegateExp", "Negate Exp"), ("Value", "Value")]
START = "AddExp"
RULES = [  # (C++ id, head, [symbols])
    ("AddPlus", "AddExp", ["AddExp", "Plus", "MultExp"]),
    ("AddMinus", "AddExp", ["AddExp", "Minus", "MultExp"]),
    ("AddMult", "AddExp", ["MultExp"]),
    ("MultTimes", "MultExp", ["MultExp", "Star", "NegateExp"]),
    ("MultDivide", "MultExp", ["MultExp", "Slash", "NegateExp"]),
    ("MultNegate", "MultExp", ["NegateExp"]),
    ("NegateMinus", "NegateExp", ["Minus", "Value"]),
    ("NegateValue", "NegateExp", ["Value"]),
    ("ValueNumber", "Value", ["Number"]),
    ("ValueParens", "Value", ["LParen", "AddExp", "RParen"]),
]
DIGITS = [chr(c) for c in range(ord("0"), ord("9") + 1)]
WHITESPACE = [0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0xA0]       # GOLD {Whitespace}

SYMS = FIXED + TERMINALS + NONTERMINALS
ID = {cid: i for i, (cid, _) in enumerate(SYMS)}
NAME = {i: g for i, (_, g) in enumerate(SYMS)}
IS_TERM = {ID[c] for c, _ in TERMINALS} | {0}
EOF_ID = 0
R = [(ID[h], [ID[s] for s in rhs]) for _, h, rhs in RULES]
AUG = len(R)                                                  # augmented rule S' -> start
R.append((-1, [ID[START]]))

# ---- LR(1) -> LALR(1) -----------------------------------------------------------------
def first_of_seq(seq, la, first, nullable):
    out = set()
    for s in seq:
        out |= first[s] if s not in IS_TERM else {s}
        if s in IS_TERM or not nullable.get(s, False):
            return out
    return out | {la}

nullable, first = {}, {n: set() for n in range(len(SYMS)) if n not in IS_TERM}
changed = True
while changed:
    changed = False
    for h, rhs in R[:-1]:
        if all((s not in IS_TERM and nullable.get(s)) for s in rhs) and not nullable.get(h):
            nullable[h] = True; changed = True
        for s in rhs:
            add = {s} if s in IS_TERM else first[s]
            if not add <= first[h]:
                first[h] |= add; changed = True
            if s in IS_TERM or not nullable.get(s):
                break

def closure(items):
    items = set(items); work = list(items)
    while work:
        r, d, la = work.pop()
        rhs = R[r][1]
        if d < len(rhs) and rhs[d] not in IS_TERM:
            for la2 in first_of_seq(rhs[d + 1:], la, first, nullable):
                for ri, (h, _) in enumerate(R[:-1]):
                    if h == rhs[d] and (ri, 0, la2) not in items:
                        items.add((ri, 0, la2)); work.append((ri, 0, la2))
    return frozenset(items)

def goto(items, x):
    return closure({(r, d + 1, la) for r, d, la in items if d < len(R[r][1]) and R[r][1][d] == x})

start = closure({(AUG, 0, EOF_ID)})
states, index, trans, queue = [start], {start: 0}, {}, [start]
while queue:
    s = queue.pop(0)
    for x in sorted({R[r][1][d] for r, d, _ in s if d < len(R[r][1])}):
        t = goto(s, x)
        if t not in index:
            index[t] = len(states); states.append(t); queue.append(t)
        trans[(index[s], x)] = index[t]

core = lambda s: frozenset((r, d) for r, d, _ in s)
merged, remap = {}, {}
for i, s in enumerate(states):
    k = core(s)
    merged.setdefault(k, len(merged)); remap[i] = merged[k]
n_states = len(merged)
actions = [dict() for _ in range(n_states)]            # symbol -> (kind, target)

def put(state, sym, act):
    if actions[state].get(sym, act) != act:
        sys.exit(f"CONFLICT in state {state} on {NAME[sym]}: {actions[state][sym]} vs {act}")
    actions[state][sym] = act

SHIFT, REDUCE, GOTO, ACCEPT = 1, 2, 3, 4
for i, s in enumerate(states):
    m = remap[i]
    for r, d, la in s:
        rhs = R[r][1]
        if d < len(rhs):
            x = rhs[d]
            put(m, x, (SHIFT if x in IS_TERM else GOTO, remap[trans[(i, x)]]))
        elif r == AUG:
            put(m, la, (ACCEPT, 0))
        else:
            put(m, la, (REDUCE, r))

# ---- lexer DFA --------------------------------------------------------------------------
def cs(units):
    return "u\"" + "".join(f"\\x{u:04x}" if not (0x20 < u < 0x7f) or chr(u) in "\"\\" else chr(u)
                           for u in sorted(units)) + "\""
def charset(units):
    return "CharSet{" + cs(units) + "}"

lit = {c: g for c, g in TERMINALS if c != "Number"}
DIGIT_UNITS = [ord(c) for c in DIGITS]
edges0 = [(DIGIT_UNITS, 1), (WHITESPACE, 2)]            # (sorted UTF-16 code units, target state)
dfa_states = [None, (ID["Number"], [(DIGIT_UNITS, 1)]), (2, [(WHITESPACE, 2)])]
for n, (cid, g) in enumerate(lit.items()):
    dfa_states.append((ID[cid], []))
    edges0.append(([ord(g)], 3 + n))
dfa_states[0] = (-1, edges0)

# ---- emit -------------------------------------------------------------------------------
def desc(h, rhs):
    sym = lambda s: (f"<{NAME[s]}>" if s not in IS_TERM else (NAME[s] if NAME[s] == "Number" else f"'{NAME[s]}'"))
    return f"<{NAME[h]}> ::= " + " ".join(sym(s) for s in rhs)

out = []
w = out.append
w("// <auto-generated> by sample/tools/gen_calc_tables.py - do not edit; regenerate instead.")
w("// DFA + LALR(1) tables of the Calc grammar (see the generator for the .grm source).")
w("#pragma once\n\n#include \"kessels/gold/grammar.hpp\"\n\nnamespace sample::calc {\n")
w("/// Symbol indices into Grammar::symbols.\nnamespace symbol {")
for i, (cid, _) in enumerate(SYMS): w(f"inline constexpr int {cid} = {i};")
w("}  // namespace symbol\n\n/// Rule indices into Grammar::rules (== Token::reduction_rule).\nnamespace rule {")
for i, (cid, _, _) in enumerate(RULES): w(f"inline constexpr int {cid} = {i};")
w("}  // namespace rule\n")
w("inline kessels::gold::Grammar make_grammar() {\n    using namespace kessels::gold;\n    using A = ActionKind;\n    Grammar g;")
w(f"    g.case_sensitive = false;\n    g.initial_symbol = symbol::{START};\n    g.initial_dfa_state = 0;\n    g.initial_lalr_state = 0;\n")
kinds = {0: "Eof", 1: "Error", 2: "WhiteSpace"}
w("    g.symbols = {")
for i, (cid, gname) in enumerate(SYMS):
    k = kinds.get(i) or ("Terminal" if i in IS_TERM else "NonTerminal")
    w(f"        {{SymbolKind::{k}, u\"{gname}\"}},")
w("    };\n")
w("    g.dfa_states = {")
for acc, edges in dfa_states:
    es = ", ".join(f"{{{t}, {charset(c)}}}" for c, t in edges)
    w(f"        {{{acc}, {{{es}}}}},")
w("    };\n")
w("    g.rules = {")
for h, rhs in R[:-1]:
    w(f"        {{{h}, {{{', '.join(map(str, rhs))}}}, u\"{desc(h, rhs)}\"}},")
w("    };\n")
an = {SHIFT: "Shift", REDUCE: "Reduce", GOTO: "Goto", ACCEPT: "Accept"}
w("    g.lalr_states = {")
for st in actions:
    acts = ", ".join(f"{{{s}, A::{an[k]}, {t}}}" for s, (k, t) in sorted(st.items()))
    w(f"        {{{{{acts}}}}},")
w("    };\n    return g;\n}\n\n}  // namespace sample::calc")
target = Path(__file__).resolve().parent.parent / "calc_grammar.hpp"
target.write_text("\n".join(out) + "\n")
print(f"wrote {target}: {len(SYMS)} symbols, {len(RULES)} rules, {len(dfa_states)} DFA states, {n_states} LALR states, no conflicts")


# ---- optional: GOLD-style table dump for the .pgt template expander (tools/pgt) ---------------
if "--json" in sys.argv:
    def gold_desc(h, rhs):          # GOLD prints literals without quotes
        return f"<{NAME[h]}> ::= " + " ".join(f"<{NAME[s]}>" if s not in IS_TERM else NAME[s] for s in rhs)
    charsets, cs_index = [], {}
    def cs_id(units):
        key = tuple(sorted(units))
        if key not in cs_index:
            cs_index[key] = len(charsets); charsets.append(list(key))
        return cs_index[key]
    kind_of = lambda i: kinds.get(i) and {"Eof": 3, "Error": 7, "WhiteSpace": 2}[kinds[i]] or (1 if i in IS_TERM else 0)
    doc = {
        "parameters": {"Name": "Calc", "Author": "GOLD Parser Builder and Nick Sabalausky", "Version": "0.01",
                       "About": "Basic Calculator Grammar", "CaseSensitive": "False", "StartSymbol": ID[START]},
        "symbols": [{"kind": kind_of(i), "name": g} for i, (_, g) in enumerate(SYMS)],
        "dfa": {"initial": 0, "states": [
            {"accept": acc, "edges": [{"target": t, "charset": cs_id(c)} for c, t in edges]}
            for acc, edges in dfa_states]},
        "rules": [{"head": h, "symbols": rhs, "description": gold_desc(h, rhs)} for h, rhs in R[:-1]],
        "lalr": {"initial": 0, "states": [
            [{"symbol": sym, "action": k, "value": t} for sym, (k, t) in sorted(st.items())] for st in actions]},
    }
    doc["charsets"] = charsets
    path = Path(sys.argv[sys.argv.index("--json") + 1])
    path.write_text(json.dumps(doc, indent=1) + "\n")
    print(f"wrote {path}")
