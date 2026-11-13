"""Error-recovery test: parses fixed inputs with the Stmts grammar and prints what was found (see run_test.sh).
The output is compared with tools/pgt/recover_expected.txt, which every language reproduces."""
from gold_engine import Parser, ParserOptions, Utf16Text, diagnose, diagnose_all, format_errors, render_json, render_lsp, render_text, render_json_list, render_lsp_list, tree

from Kw_grammar import create_Kw_grammar
from Stmts_grammar import create_Stmts_grammar

grammar = create_Stmts_grammar()
SYNC = (";", "}")

CASES = [
    ("1 + 2; 3 * 4;", SYNC, 100),
    ("1 + ; 2 * 3;", SYNC, 100),
    ("1 2; 3 + ; 4 * ; 5;", SYNC, 100),
    ("{ 1 + ; 2; } 3;", SYNC, 100),
    ("1 + 2; $ 3; 4 @ 5;", SYNC, 100),
    ("(1 +; 2; 3;", SYNC, 100),
    ("4; (1 + ; 5;", SYNC, 100),
    ("1 + 2", SYNC, 100),
    ("1; 2 + 3", SYNC, 100),
    ("1 +\n;\n2 * ;\n3;", SYNC, 100),
    ("1 2; 3 + ; 4 * ; 5;", SYNC, 2),
    ("1 + ; 2;", (), 100),
]

for number, (source, sync, limit) in enumerate(CASES, 1):
    parser = Parser(grammar, ParserOptions(trim_reductions=True, sync_tokens=sync, max_errors=limit))
    text = Utf16Text.from_string(source)
    result = parser.parse(text)
    label = "max_errors=2" if limit != 100 else "no recovery" if not sync else "sync ; }"
    print(f"== {number}: {source.replace(chr(10), chr(92) + 'n')}  [{label}] ==")
    print(f"status: {result.status.display_name}")
    print(f"errors: {len(result.errors)}")
    print(f"truncated: {'true' if result.truncated else 'false'}")
    print(f"tree: {tree.to_sexp(grammar, result.tree) if result.tree is not None else '(none)'}")
    message = format_errors(grammar, result, text, "input.txt")
    if message is not None:
        print("diagnostics:")
        print(message)
        errors = diagnose_all(grammar, result, "input.txt")
        print("json:")
        print(render_json_list(errors))
        print("lsp:")
        print(render_lsp_list(errors))
    print()

try:
    Parser(grammar, ParserOptions(sync_tokens=("nope",)))
    print("unknown sync token: accepted (wrong)")
except ValueError:
    print("unknown sync token: rejected")

# "did you mean": the Kw grammar has keywords next to an identifier class (see tools/pgt/make_kw_grammar.py)
kw_grammar = create_Kw_grammar()
HINT_CASES = [
    "if x thne y = 1;",
    "while x dp y = 1;",
    "if x THEN y = 1;",
    "if x thn y = 1;",
    "if x thenn y = 1;",
    "if x qqqq y = 1;",
    "if x then;",
    "print 1",
    "while x d y = 1;",
    "pritn 1;",
    "print if;",
    "if x then y = 1; while (x dooo",
]
for number, source in enumerate(HINT_CASES, 1):
    text = Utf16Text.from_string(source)
    result = Parser(kw_grammar, ParserOptions(trim_reductions=True)).parse(text)
    print(f"== hint {number}: {source} ==")
    diagnostic = diagnose(kw_grammar, result, "input.txt")
    print(render_text(diagnostic, text))
    print("json:")
    print(render_json(diagnostic))
    print("lsp:")
    print(render_lsp(diagnostic))
    print()
