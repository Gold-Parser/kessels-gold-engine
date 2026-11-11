# Java: the typed AST of "Kessels - Engine ast"

The template **`Java - Kessels - Engine ast.java.pgt`** generates a typed syntax tree for your grammar: one Java
class per grammar rule, a visitor with one method per rule, and a builder that turns the parse tree of `Parser`
into those classes. It is an add-on: the engine core is not involved, and the generated file imports only `Token`.

Why use it instead of the raw parse tree (`Token`)? You write `visit_Ast_Value_Number(...)` instead of checking
`token.reductionRule() == 8`, and the compiler tells you when a rule is missing or renamed after the grammar
changes.

The code of this document is in [`java/docs-samples/AstDemo.java`](../java/docs-samples/AstDemo.java). It is compiled
and run by `java/templates/run_test.sh` against the AST generated for the Calc grammar (numbers, `+ - * /`, unary
`-`, parentheses), and every output below is its real output. Build instructions:
[`java/docs-samples/README.md`](../java/docs-samples/README.md). For the tree utilities (`Tree.walk` and friends) see
[JAVA_TREE_UTILITIES.md](JAVA_TREE_UTILITIES.md).

## 1. Generate the AST file

With GOLD Parser Builder, open your grammar, choose the template `Java - Kessels - Engine ast.java` and save the
output as **`<Name>Ast.java`** (for the grammar *Calc*: `CalcAst.java`). Use the grammar template
`Java - Kessels - Engine grammar.java` for the tables (`CalcGrammar.java`) as usual.

In this repository, where Parser Builder is not available, `tools/pgt/pgt_expand.py` expands the same templates:

```
python3 tools/pgt/pgt_expand.py "java/templates/Java - Kessels - Engine ast.java.pgt" tools/pgt/calc_grammar.json CalcAst.java
```

The generated file declares its classes **without `public` and in the default package**, so the file name is free
and your code that uses them must be in the default package too (or see section 8 to change that).

## 2. What is generated

| Type | What it is |
|---|---|
| `AstNode` | base class of all nodes (below) |
| `AstTerminal` | a terminal of the parse tree (a token such as `+` or `Number`) |
| `Ast_<Head>_<Symbols>...` | **one class per rule**, e.g. `Ast_AddExp_AddExp_Plus_MultExp` for `<Add Exp> ::= <Add Exp> + <Mult Exp>` |
| `AstVisitor<R>` | one `visit_<class name>(node)` method per rule, plus `visitTerminal` and `visitDefault`; `R` is what the visit methods return |
| `AstBuilder` | `AstBuilder.build(token)` converts the parse tree into nodes (iterative) |

`AstNode` gives you:

| Member | Meaning |
|---|---|
| `token()` | the engine `Token` of the node: `line()`, `column()`, `endLine()`, `endColumn()`, `offset()`, ... |
| `children()` | the child nodes, in the order of the rule (`List<AstNode>`) |
| `text()` | the texts of all terminals below the node, concatenated (no blanks) |
| `name()` | the class name, e.g. `"Ast_Value_Number"` (`"AstTerminal"` for a terminal) |
| `rule()` | the rule index (`-1` for a terminal), the same as `token().reductionRule()` |
| `head()` | the index of the rule's nonterminal (`-1` for a terminal) |
| `accept(visitor)` | calls the visit method of this node's class and returns its result |

A rule class looks like this (generated, the comment is the rule):

```java
/** <Value> ::= Number */
final class Ast_Value_Number extends AstNode {
    static final int RULE = 8;
    static final int HEAD = 13;

    Ast_Value_Number(Token token, List<AstNode> children) { super(token, children); }

    @Override String name() { return "Ast_Value_Number"; }
    @Override int rule() { return RULE; }
    @Override int head() { return HEAD; }
    @Override <R> R accept(AstVisitor<R> visitor) { return visitor.visit_Ast_Value_Number(this); }
}
```

**Class names.** `Ast` (the prefix of the template), then the nonterminal, then the symbols of the right-hand
side, each cleaned up to a valid identifier: spaces are dropped (`Add Exp` -> `AddExp`) and punctuation gets a
name (`+` -> `Plus`, `(` -> `Lparen`, `)` -> `Rparen`).

## 3. Build the AST from a parse

```java
static AstNode parse(Grammar grammar, String source) {
    ParseResult result = new Parser(grammar)
            .parse(Utf16Text.fromString(source), ParserOptions.defaults().withTrimReductions(false));
    if (!result.isAccepted()) {
        throw new IllegalArgumentException("syntax error in '" + source + "' (" + result.status() + ")");
    }
    return AstBuilder.build(result.token());
}
```

* **Always check `isAccepted()`** before building. On an error `result.token()` is the offending token, not a tree.
* **Use `withTrimReductions(false)`.** With trimming the parser removes `<A> ::= <B>` reductions, so the classes of
  those rules (in Calc: `Ast_AddExp_MultExp`, `Ast_MultExp_NegateExp`, `Ast_NegateExp_Value`) never appear in the
  tree. The builder still works, but a visitor that relies on those classes would never be called. For the Calc
  evaluator below the result is the same either way (9), with 27 nodes instead of 40.
* `result.token()` may be `null` (an empty input, if your grammar accepts it); check it before building.

## 4. A visitor that returns a value: the evaluator

Subclass `AstVisitor<R>` and override the visit method of every rule you care about. Its parameter has the typed
class of the rule; `accept(this)` on a child calls the right method for that child and gives you its result.

```java
static final class Evaluator extends AstVisitor<Integer> {
    @Override Integer visit_Ast_AddExp_AddExp_Plus_MultExp(Ast_AddExp_AddExp_Plus_MultExp n) {
        return n.children().get(0).accept(this) + n.children().get(2).accept(this);
    }
    @Override Integer visit_Ast_AddExp_AddExp_Minus_MultExp(Ast_AddExp_AddExp_Minus_MultExp n) {
        return n.children().get(0).accept(this) - n.children().get(2).accept(this);
    }
    @Override Integer visit_Ast_MultExp_MultExp_Times_NegateExp(Ast_MultExp_MultExp_Times_NegateExp n) {
        return n.children().get(0).accept(this) * n.children().get(2).accept(this);
    }
    @Override Integer visit_Ast_MultExp_MultExp_Div_NegateExp(Ast_MultExp_MultExp_Div_NegateExp n) {
        int divisor = n.children().get(2).accept(this);
        if (divisor == 0) {
            // the node knows where it is in the source
            AstNode operator = n.children().get(1);
            throw new ArithmeticException("division by zero at line " + operator.token().line()
                    + ", column " + operator.token().column());
        }
        return n.children().get(0).accept(this) / divisor;
    }
    @Override Integer visit_Ast_NegateExp_Minus_Value(Ast_NegateExp_Minus_Value n) {
        return -n.children().get(1).accept(this);
    }
    @Override Integer visit_Ast_Value_Number(Ast_Value_Number n) {
        return Integer.parseInt(n.children().get(0).text());
    }
    // the rules that only pass a value on:
    @Override Integer visit_Ast_AddExp_MultExp(Ast_AddExp_MultExp n) { return n.children().get(0).accept(this); }
    @Override Integer visit_Ast_MultExp_NegateExp(Ast_MultExp_NegateExp n) { return n.children().get(0).accept(this); }
    @Override Integer visit_Ast_NegateExp_Value(Ast_NegateExp_Value n) { return n.children().get(0).accept(this); }
    @Override Integer visit_Ast_Value_Lparen_AddExp_Rparen(Ast_Value_Lparen_AddExp_Rparen n) { return n.children().get(1).accept(this); }
}

AstNode ast = parse(grammar, "10 / 2 + 1 * (3 - 4) - -5");
System.out.println("value: " + ast.accept(new Evaluator()));
System.out.println("root: " + ast.name() + ", text without blanks: " + ast.text());
```

```
value: 9
root: Ast_AddExp_AddExp_Minus_MultExp, text without blanks: 10/2+1*(3-4)--5
```

**Reading the children.** The template gives a rule only the *indexes* of its symbols, so a node's children are all
`AstNode`, in the order of the right-hand side: read them **by position**. In `<Add Exp> ::= <Add Exp> + <Mult Exp>`
child 0 is the left operand, 1 the `+` terminal, 2 the right operand; in `<Value> ::= ( <Add Exp> )` the expression is
child 1. The comment above each generated class shows the rule, and you can keep it open next to your visitor. A
small helper per language construct (`left(n)`, `right(n)`) makes visitors easier to read.

The terminals of a rule are `AstTerminal` nodes: `child.text()` is their text, `child.token()` their position.

## 5. A visitor that overrides only what it needs

Every visit method of `AstVisitor` defaults to `visitDefault(node)`, which visits all children and returns `null`.
So a visitor that only cares about a few rules overrides those and, if it wants to count or collect everything,
`visitDefault` itself.

```java
static final class Statistics extends AstVisitor<Void> {
    int nodes, products, deepest;
    private int depth;

    @Override Void visitDefault(AstNode node) {        // called for every node without its own visit method
        nodes++;
        depth++;
        deepest = Math.max(deepest, depth);
        super.visitDefault(node);                      // visit the children
        depth--;
        return null;
    }

    @Override Void visit_Ast_MultExp_MultExp_Times_NegateExp(Ast_MultExp_MultExp_Times_NegateExp n) {
        products++;
        return visitDefault(n);                        // one rule gets extra work, then it goes on as usual
    }
}

Statistics statistics = new Statistics();
ast.accept(statistics);
System.out.println("nodes: " + statistics.nodes + ", products: " + statistics.products + ", depth: " + statistics.deepest);
```

```
nodes: 40, products: 1, depth: 11
```

Use `AstVisitor<Void>` and `return null` for visitors that only gather things. A visitor can keep state in its fields,
as `Statistics` does, and a new visitor object makes a new run.

## 6. Collecting information with positions

A node is attached to its engine token, so line and column are always at hand.

```java
static final class NumberCollector extends AstVisitor<Void> {
    final List<String> found = new ArrayList<>();

    @Override Void visit_Ast_Value_Number(Ast_Value_Number n) {
        AstNode number = n.children().get(0);
        found.add(number.text() + " at " + number.token().line() + ":" + number.token().column());
        return null;
    }
}

NumberCollector numbers = new NumberCollector();
parse(grammar, "1 + 22 * (333 - 4)").accept(numbers);
// [1 at 1:1, 22 at 1:5, 333 at 1:11, 4 at 1:17]
```

A rule is overridden, so its children are **not** visited unless the method visits them. Here `Number` has only a
terminal child, so nothing is lost; in a rule with sub-expressions call `visitDefault(n)` or `child.accept(this)`
yourself.

## 7. Without a visitor: `rule()`, `RULE`, `instanceof`

Every class has a `RULE` constant (and `HEAD`, the nonterminal), and every node answers `rule()`, `head()` and
`name()`. That is enough for quick checks:

```java
static String describe(AstNode node) {
    if (node.rule() == Ast_Value_Number.RULE) {
        return "a number: " + node.text();
    }
    if (node instanceof Ast_AddExp_AddExp_Plus_MultExp plus) {          // the typed class itself
        return "a sum of " + plus.children().get(0).text() + " and " + plus.children().get(2).text();
    }
    return node.name() + " (rule " + node.rule() + ", nonterminal " + node.head() + ")";
}
```

Applied to every node of `1 + 2` by a `visitDefault`/`visitTerminal` visitor (the `Descriptions` class of the sample):

```
a sum of 1 and 2
Ast_AddExp_MultExp (rule 2, nonterminal 10)
Ast_MultExp_NegateExp (rule 5, nonterminal 11)
Ast_NegateExp_Value (rule 7, nonterminal 12)
a number: 1
the terminal '1' at 1:1
the terminal '+' at 1:3
Ast_AddExp_MultExp (rule 2, nonterminal 10)
Ast_MultExp_NegateExp (rule 5, nonterminal 11)
Ast_NegateExp_Value (rule 7, nonterminal 12)
a number: 2
the terminal '2' at 1:5
```

Terminals have their own method, `visitTerminal(AstTerminal)`, which defaults to `visitDefault`.

## 8. Errors, limits and what to adapt

* **Syntax errors** are handled before the AST exists: check `result.isAccepted()` and report with
  `Diagnostics.formatError(grammar, result, text, name)` ([DIAGNOSTICS.md](DIAGNOSTICS.md)). Semantic errors (division by zero above) are yours to
  throw from the visitor; use `node.token().line()/column()` for the message.
* **Error recovery.** After recovered errors the tree is `result.tree()` (not `result.token()`); it can be given to
  `AstBuilder.build`, but it lacks the skipped input ([USING_RECOVERY.md](USING_RECOVERY.md)): use it for tooling, never to run or compile.
* **Children are untyped.** There are no `left()` / `right()` fields; the template language has no way to name the
  symbols of a rule. Read children by position or check `child.token().symbol()`.
* **Default package, package-private classes.** To use the AST from a named package, edit the template (or the
  generated file): add a `package` line and make the classes and their methods `public`. `javac` warns about using
  "auxiliary classes" from other files in the default package; compile with `-Xlint:all,-auxiliaryclass` or put your
  visitors in the generated file's package.
* **Recursion.** `AstBuilder.build` is iterative, but `AstNode.text()` and the visitors recurse; for trees thousands of
  levels deep (very long `a + a + a ...` chains) walk the parse tree with `Tree.visit` instead.
* **The template** was verified with `tools/pgt/pgt_expand.py`, a re-implementation of the GOLD template language;
  GOLD Parser Builder itself was never run on it.

## 9. Where to look next

| | |
|---|---|
| `java/docs-samples/AstDemo.java` | all the code above, runnable |
| `java/templates/AstTest.java` | the test the repository runs (evaluator, counter, tree utilities) |
| `java/templates/Java - Kessels - Engine ast.java.pgt` | the template, with its notes |
| [TREE.md](TREE.md) | the same AST template and tree utilities in the other ten languages |
