#!/usr/bin/env python3
"""pgt_expand.py - a small GOLD Parser Builder template (.pgt) expander.

GOLD Parser Builder is a Windows GUI, so it cannot run in CI. This tool re-implements the
subset of the template language used by the Kessels-engine templates, so that every template
can be expanded, compiled and run automatically:

    pgt_expand.py TEMPLATE.pgt GRAMMAR.json OUTPUT

Template language implemented (derived from "C - Kessels - Engine grammar.h.pgt" and
"C - Kessels - Engine template.c.pgt")
  header   ##LANGUAGE ##TEMPLATE-NAME ##ENGINE-NAME ##SYSTEM-VERSION ##AUTHOR ##FILE-EXTENSION
           ##NOTES..##END-NOTES ##ID-SEPARATOR ##ID-SYMBOL-PREFIX ##ID-RULE-PREFIX ##DELIMITER
  blocks   ##PARAMETERS | ##SYMBOL-TABLE > ##SYMBOLS | ##RULE-TABLE > ##RULES > ##RULE-SYMBOLS
           ##DFA-TABLE > ##DFA-STATES > ##DFA-EDGES | ##CHAR-SET-TABLE > ##CHAR-SETS > ##CHARS
           ##LALR-TABLE > ##LALR-STATES > ##LALR-ACTIONS            (each closed by ##END-<NAME>)
  fields   %Name% %Author% %Version% %About% %CaseSensitive% %StartSymbol%        (PARAMETERS)
           %Count% %InitialState%                                                  (tables)
           %Index% %Value% %Value.Padded% %Name% %Kind% %ID% %Delimiter%           (SYMBOLS)
           %Index% %Value% %Value.Padded% %NonterminalIndex% %SymbolCount%
           %Description% %ID% %Delimiter%                                          (RULES)
           %SymbolIndex% %Index% %Delimiter%                                       (RULE-SYMBOLS)
           %Index% %AcceptIndex% %EdgeCount% %Delimiter%                           (DFA-STATES)
           %Target% %CharSetIndex% %Index% %Delimiter%                             (DFA-EDGES)
           %Index% %CharCount% %Delimiter%                                         (CHAR-SETS)
           %UnicodeIndex% %Index% %Delimiter%                                      (CHARS)
           %Index% %ActionCount% %Delimiter%                                       (LALR-STATES)
           %SymbolIndex% %Action% %Value% %Index% %Delimiter%                      (LALR-ACTIONS)
  Unknown %...% sequences (printf formats etc.) are left untouched, like GOLD does.
  %Delimiter% is the ##DELIMITER text for every item except the last of a loop.
"""
import json
import re
import sys
from pathlib import Path

LOOPS = {  # block -> (parent block, how to obtain its items from the parent's item / the grammar)
    "SYMBOLS": "SYMBOL-TABLE", "RULES": "RULE-TABLE", "RULE-SYMBOLS": "RULES",
    "DFA-STATES": "DFA-TABLE", "DFA-EDGES": "DFA-STATES",
    "CHAR-SETS": "CHAR-SET-TABLE", "CHARS": "CHAR-SETS",
    "LALR-STATES": "LALR-TABLE", "LALR-ACTIONS": "LALR-STATES",
}
SCOPES = {"PARAMETERS", "SYMBOL-TABLE", "RULE-TABLE", "DFA-TABLE", "CHAR-SET-TABLE", "LALR-TABLE"}
FIELD = re.compile(r"%([A-Za-z][A-Za-z.]*)%")

PUNCT = {"+": "Plus", "-": "Minus", "*": "Times", "/": "Div", "(": "Lparen", ")": "Rparen", "<": "Lt", ">": "Gt",
         "=": "Eq", ",": "Comma", ".": "Dot", ";": "Semi", ":": "Colon", "!": "Bang", "?": "Question",
         "[": "Lbracket", "]": "Rbracket", "{": "Lbrace", "}": "Rbrace", "&": "Amp", "|": "Pipe", "^": "Caret",
         "%": "Percent", "~": "Tilde", "@": "At", "#": "Hash", "$": "Dollar", "\\": "Backslash", "'": "Quote",
         '"': "Dquote", "`": "Backtick", "_": "Underscore"}


class Template:
    def __init__(self, text):
        self.header = {}
        self.body = []                       # tree of ("text", line) | ("block", name, children)
        lines = text.splitlines(keepends=True)
        i = 0
        while i < len(lines) and lines[i].startswith("##"):
            line = lines[i].rstrip("\r\n")
            key, _, rest = line[2:].partition(" ")
            if key == "NOTES":
                while not lines[i].startswith("##END-NOTES"):
                    i += 1
            else:
                self.header[key] = rest.strip().strip("'")
            i += 1
        self.delimiter = self.header.get("DELIMITER", ",")
        self.separator = self.header.get("ID-SEPARATOR", "_")
        self.symbol_prefix = self.header.get("ID-SYMBOL-PREFIX", "Symbol")
        self.rule_prefix = self.header.get("ID-RULE-PREFIX", "Rule")
        self.body, _ = self._parse(lines, i, None)

    def _parse(self, lines, i, closing):
        out = []
        while i < len(lines):
            stripped = lines[i].strip()
            if stripped.startswith("##"):
                name = stripped[2:].split()[0]
                if name.startswith("END-"):
                    if name[4:] != closing:
                        raise SyntaxError(f"line {i + 1}: ##{name} closes {closing!r}")
                    return out, i + 1
                if name not in SCOPES and name not in LOOPS:
                    raise SyntaxError(f"line {i + 1}: unknown directive ##{name}")
                children, i = self._parse(lines, i + 1, name)
                out.append(("block", name, children))
            else:
                out.append(("text", lines[i]))
                i += 1
        if closing:
            raise SyntaxError(f"missing ##END-{closing}")
        return out, i


class Grammar:
    def __init__(self, doc, template):
        self.doc = doc
        self.p = doc["parameters"]
        self.symbols = doc["symbols"]
        self.rules = doc["rules"]
        self.symbol_ids = self._ids([(self.template_symbol_id(template, s["name"])) for s in self.symbols])
        self.rule_ids = self._ids([self.template_rule_id(template, r) for r in self.rules])

    @staticmethod
    def _words(name):
        if not any(c.isalnum() for c in name):
            return "".join(PUNCT.get(c, f"U{ord(c):04X}") for c in name)
        return "".join(w[:1].upper() + w[1:] for w in re.split(r"[^A-Za-z0-9]+", name) if w)

    def template_symbol_id(self, t, name):
        return t.symbol_prefix + t.separator + self._words(name)

    def template_rule_id(self, t, rule):
        parts = [self._words(self.symbols[rule["head"]]["name"])] + [self._words(self.symbols[s]["name"]) for s in rule["symbols"]]
        return t.rule_prefix + t.separator + t.separator.join(parts)

    @staticmethod
    def _ids(ids):                          # make identifiers unique
        seen, out = {}, []
        for i in ids:
            n = seen.get(i, 0)
            seen[i] = n + 1
            out.append(i if n == 0 else f"{i}{n}")
        return out


def pad(value, count):
    return str(value).rjust(len(str(max(count - 1, 0))))


def expand(template, grammar):
    doc, out = grammar.doc, []
    dfa, lalr, charsets = doc["dfa"], doc["lalr"], doc["charsets"]

    def lookup(stack, name):
        for scope in reversed(stack):
            if name in scope:
                return scope[name]
        return None

    def render(nodes, stack):
        for node in nodes:
            if node[0] == "text":
                out.append(FIELD.sub(lambda m: str(lookup(stack, m.group(1))) if lookup(stack, m.group(1)) is not None else m.group(0), node[1]))
                continue
            _, name, children = node
            if name == "PARAMETERS":
                render(children, stack + [{k: str(v) for k, v in grammar.p.items()}])
            elif name == "SYMBOL-TABLE":
                render(children, stack + [{"Count": len(grammar.symbols), "_items": grammar.symbols}])
            elif name == "RULE-TABLE":
                render(children, stack + [{"Count": len(grammar.rules), "_items": grammar.rules}])
            elif name == "DFA-TABLE":
                render(children, stack + [{"Count": len(dfa["states"]), "InitialState": dfa["initial"], "_items": dfa["states"]}])
            elif name == "LALR-TABLE":
                render(children, stack + [{"Count": len(lalr["states"]), "InitialState": lalr["initial"], "_items": lalr["states"]}])
            elif name == "CHAR-SET-TABLE":
                render(children, stack + [{"Count": len(charsets), "_items": charsets}])
            else:
                for index, fields in enumerate(items_of(name, stack)):
                    fields["Index"] = fields.setdefault("Index", index)
                    fields["Delimiter"] = template.delimiter if index < fields.pop("_last") else ""
                    render(children, stack + [fields])

    def items_of(name, stack):
        parent = lookup(stack, "_items")
        if name == "SYMBOLS":
            n = len(parent)
            return [{"Index": i, "Value": i, "Value.Padded": pad(i, n), "Name": s["name"], "Kind": s["kind"],
                     "ID": grammar.symbol_ids[i], "_last": n - 1} for i, s in enumerate(parent)]
        if name == "RULES":
            n = len(parent)
            return [{"Index": i, "Value": i, "Value.Padded": pad(i, n), "NonterminalIndex": r["head"],
                     "SymbolCount": len(r["symbols"]), "Description": r["description"], "ID": grammar.rule_ids[i],
                     "_rule": r, "_last": n - 1} for i, r in enumerate(parent)]
        if name == "RULE-SYMBOLS":
            syms = lookup(stack, "_rule")["symbols"]
            return [{"SymbolIndex": s, "_last": len(syms) - 1} for s in syms]
        if name == "DFA-STATES":
            n = len(parent)
            return [{"Index": i, "AcceptIndex": s["accept"], "EdgeCount": len(s["edges"]), "_edges": s["edges"],
                     "_last": n - 1} for i, s in enumerate(parent)]
        if name == "DFA-EDGES":
            edges = lookup(stack, "_edges")
            return [{"Target": e["target"], "CharSetIndex": e["charset"], "_last": len(edges) - 1} for e in edges]
        if name == "CHAR-SETS":
            n = len(parent)
            return [{"Index": i, "CharCount": len(c), "_chars": c, "_last": n - 1} for i, c in enumerate(parent)]
        if name == "CHARS":
            chars = lookup(stack, "_chars")
            return [{"UnicodeIndex": u, "_last": len(chars) - 1} for u in chars]
        if name == "LALR-STATES":
            n = len(parent)
            return [{"Index": i, "ActionCount": len(s), "_actions": s, "_last": n - 1} for i, s in enumerate(parent)]
        if name == "LALR-ACTIONS":
            actions = lookup(stack, "_actions")
            return [{"SymbolIndex": a["symbol"], "Action": a["action"], "Value": a["value"], "_last": len(actions) - 1} for a in actions]
        raise AssertionError(name)

    render(template.body, [])
    return "".join(out)


def main(argv):
    if len(argv) != 4:
        sys.exit(__doc__)
    template = Template(Path(argv[1]).read_text(encoding="utf-8"))
    grammar = Grammar(json.loads(Path(argv[2]).read_text(encoding="utf-8")), template)
    Path(argv[3]).write_text(expand(template, grammar), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main(sys.argv)
