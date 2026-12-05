# Tree utilities and typed AST template

Two add-ons for the parse tree the parser returns. Neither is part of the engine core: nothing in the core
imports them, and a program that does not use them pays nothing.

1. **Tree utilities** – one extra module per language: walk, visit, search, text, children by name, S-expression.
2. **Typed AST template** – one extra `.pgt` per language that generates a class (or record/struct) per grammar
   rule plus a visitor, built on the engine's `Token`.

## 1. Tree utilities

Java users: [JAVA_TREE_UTILITIES.md](JAVA_TREE_UTILITIES.md) and [JAVA_AST_USAGE.md](JAVA_AST_USAGE.md) are step-by-step guides with runnable samples.

All routines are iterative, so very deep trees (a long left-recursive chain) cannot overflow the stack.

| Operation | What it does |
|---|---|
| walk | every token, pre-order (parent before children, children in order) |
| visit(enter, leave) | depth-first; `enter` returns false to skip the children (`leave` still runs); both optional |
| terminals | the terminals in source order |
| text | the terminal texts concatenated, no separators |
| symbol_name | name of a token's symbol (for a reduction: the rule's nonterminal) |
| find_all / find_first | tokens (pre-order) matching a predicate |
| children_named / child_named | direct children whose symbol name matches |
| to_sexp(pretty) | S-expression of the tree |
| atom | quotes a string as an S-expression atom |

### Names per language

| Language | Module | Names |
|---|---|---|
| Python | `gold_engine.tree` | `walk visit terminals text symbol_name find_all find_first children_named child_named to_sexp atom` |
| Ruby | `gold_engine/tree` | same, snake_case |
| PHP | `GoldEngine\Tree` | static methods, camelCase (`findAll`, `toSexp`, ...) |
| JavaScript | `src/tree.js` | camelCase functions; `visit(root, {enter, leave})`, `toSexp(g, root, {pretty})` |
| TypeScript | `kessels-gold-engine/tree` | as JavaScript, typed |
| Java | `Tree` | static methods, camelCase |
| C# | `Tree` | static methods, PascalCase (`FindAll`, `ToSexp`, ...) |
| Rust | `gold_engine::tree` | snake_case functions; walk/terminals return iterators |
| Go | `tree` package | `Walk Visit Terminals Text SymbolName FindAll FindFirst ChildrenNamed ChildNamed ToSexp Atom` |
| C++ | `kessels/gold/tree.hpp` | namespace `kessels::gold::tree`, snake_case |
| Delphi | `Gold.Engine.Tree` | `Walk Visit Terminals Text SymbolName FindAll FindFirstToken ChildrenNamed ChildNamed ToSexp Atom` |
| D | `gold.engine.tree` | camelCase functions: `walk` (a lazy input range), `visit`, `terminals`, `textOf`, `symbolName`, `findAll`, `findFirst`, `childrenNamed`, `childNamed`, `toSexp`, `atom` |
| Dart | `Tree` (static class) | `walk` (lazy `Iterable`), `visit`, `terminals`, `text`, `symbolName`, `findAll`, `findFirst`, `childrenNamed`, `childNamed`, `toSexp`, `atom` |
| Swift | `Tree` (caseless enum) | the same names; `walk` returns an `AnySequence<Token>`, `visit(root, enter:, leave:)` |
| Zig | `gold.tree` | `walk` (a `Walker`: `while (try w.next()) \|t\|`), `visit` (visitor struct with optional `pub fn enter` / `leave`), `terminals`, `text`, `symbolName`, `findAll`, `findFirst`, `childrenNamed`, `childNamed`, `toSexp`, `atom`; results are allocated from the `gpa` you pass |
| C | `gold.h` (`gold_tree_*`, `gold_walker_*`) | `GoldWalker` (`gold_walker_next` until `NULL`), `gold_tree_visit` (`enter` returns false to skip, optional `leave`, a context pointer), `gold_tree_terminals`, `gold_tree_text`, `gold_tree_symbol_name`, `gold_tree_find_all`, `gold_tree_find_first`, `gold_tree_children_named`, `gold_tree_child_named`, `gold_tree_to_sexp`, `gold_tree_atom`; lists are `GoldTokenList` (free them), strings go into a `GoldBuf` |

Ownership: in Rust, Go, C++ and Delphi the results point into the tree and are not owned. In Delphi the lists
(`TTokenList`) are owned by the caller (free the list, never the tokens). Callbacks are method pointers
(`of object`) under Free Pascal and anonymous methods or method pointers in Delphi.

### S-expression format

* A reduction is `(Name child...)`; spaces in the nonterminal's name become `_` (`Add Exp` -> `Add_Exp`).
* A terminal is an atom: bare when its text is non-empty and every character is in `!`..`~` except `(`, `)`, `"`,
  `;` and `\`; otherwise double-quoted with `\\`, `\"`, `\n`, `\r`, `\t` escapes.
* `pretty` puts each child on its own line, indented two spaces per level, but only for a reduction that has a
  reduction child; a reduction of terminals stays on one line.

Example (`(1 + 2) * 3`, trimmed, pretty): see the end of `tools/pgt/ast_expected.txt`.

## 2. Typed AST template

Files (all registered with the same `##ID-RULE-PREFIX 'Ast'`):

| Language | Template | Generated |
|---|---|---|
| Python | `Python - Kessels - Engine ast.py.pgt` | `<Name>_ast.py` |
| Ruby | `Ruby - Kessels - Engine ast.rb.pgt` | `<Name>_ast.rb` |
| PHP | `PHP - Kessels - Engine ast.php.pgt` | `<Name>Ast.php` |
| JavaScript | `JavaScript - Kessels - Engine ast.js.pgt` | `<Name>Ast.js` |
| TypeScript | `TypeScript - Kessels - Engine ast.ts.pgt` | `<Name>Ast.ts` |
| Java | `Java - Kessels - Engine ast.java.pgt` | `<Name>Ast.java` |
| C# | `C# - Kessels - Engine ast.cs.pgt` | `<Name>Ast.cs` |
| Rust | `Rust - Kessels - Engine ast.rs.pgt` | `<Name>_ast.rs` |
| Go | `Go - Kessels - Engine ast.go.pgt` | `<Name>_ast.go` |
| C++ | `C++ - Kessels - Engine ast.hpp.pgt` | `<Name>_ast.hpp` |
| Delphi | `Delphi - Kessels - Engine ast.pas.pgt` | `<Name>Ast.pas` |
| D | `D - Kessels - Engine ast.d.pgt` | `<Name>_ast.d` |
| Dart | `Dart - Kessels - Engine ast.dart.pgt` | `<Name>_ast.dart` |
| Swift | `Swift - Kessels - Engine ast.swift.pgt` | `<Name>Ast.swift` |
| Zig | `Zig - Kessels - Engine ast.zig.pgt` | `<Name>_ast.zig` |
| C | `C11 - Kessels - Engine ast.h.pgt` | `<Name>_ast.h` |

(The exact file name to save is given in each template's `##NOTES`.)

Each generated module contains:

* a base node (span: symbol, line, column, offset and end position; children; `text`; rule and head indexes),
* a terminal node,
* **one class/record per grammar rule**, named from the rule, e.g. `Ast_AddExp_AddExp_Plus_MultExp` for
  `<Add Exp> ::= <Add Exp> + <Mult Exp>`, carrying the rule index and the nonterminal index as constants,
* a **visitor** with one visit method per rule and one for terminals; each method defaults to visiting the
  children, so you override only what you need (Go: a struct of optional handler functions; Rust: a trait with
  default methods; Java/C#: a generic visitor returning a value; the other languages: visitor classes with state),
* `build_ast(token)`, which converts the parse tree into nodes. It dispatches on `token.reduction_rule` and is
  iterative.

### Limits (honest ones)

* The template language gives a rule only the *indexes* of its symbols, and it has no conditionals. So a class is
  typed per rule, but a node's children are all the generic node type. Read them by position, or by
  `span.symbol`. Per-symbol typed fields (`left`, `right`) would need a change in the template expander
  (or in GOLD Parser Builder itself), which was left alone on purpose.
* With `trim_reductions` the parser removes reductions of the form `<A> ::= <B>`, so those rule classes never
  occur. The evaluator in the tests parses with trimming off.
* Rust, Go, C++ and Delphi nodes copy span and text, so they do not borrow from the input or the parse tree.
* Freeing a deep node tree is iterative in Rust, C++ and Delphi (the garbage-collected languages need nothing).
  Deep-tree behaviour of the AST was not stress-tested in every language; the tree utilities are written
  iteratively throughout.
* D has no virtual template methods, so `node.accept!R(visitor)` is a final template that calls `AstVisitor!R.visit`, which switches on the rule number; `R` must not be `void`.
* Dart and Swift get one class per rule with a visitor class (`AstVisitor<R>`; Dart's `visitDefault` returns `null as R`, so use a
  nullable `R`; Swift's initializer takes the `defaultResult`). Zig has no classes: the rules are the tags of an enum `Kind`,
  `Node` is one struct, and `accept(R, node, &visitor)` dispatches by `@hasDecl` to `visit_<Kind>` (which must be `pub`); the
  `Ast` owns its nodes in an arena. Zig's `visitChildren` returns the zero value of `R`.
* Pascal is case-insensitive, so the Delphi constants are `RuleIndex` / `HeadIndex` (not `Rule` / `Head`).
* The templates were verified only with `tools/pgt/pgt_expand.py`, a Python re-implementation of the GOLD
  template language; GOLD Parser Builder itself was never run on them.

## Tests

Each language's `templates/run_test.sh` expands the AST template for the Calc grammar, builds a small program
(`ast_test.*`) that evaluates `10 / 2 + 1 * (3 - 4) - -5` through the generated visitor and exercises the tree
utilities, and diffs its output with `tools/pgt/ast_expected.txt` (one shared oracle, generated by the Python
version). `python/tests/test_tree.py` covers the Python module in more detail. `./verify.sh` runs everything.
