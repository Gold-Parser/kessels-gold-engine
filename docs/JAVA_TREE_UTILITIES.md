# Java: `Tree.walk`, `Tree.visit` and `Tree.toSexp`

`com.kessels.gold.engine.Tree` is a set of static helpers for the parse tree that `Parser` returns. It is an add-on:
nothing in the engine core uses it. Every method is **iterative**, so a very deep tree (a long `1 + 1 + 1 + ...`)
cannot overflow the stack. (In the C++ spelling of the question these are `Tree::walk`, `Tree::visit` and
`Tree::toSexp`; in Java they are `Tree.walk(...)` and so on.)

| Method | Use it to |
|---|---|
| `Tree.walk(root)` | loop over every token, parents first |
| `Tree.visit(root, enter, leave)` | run code on the way down *and* on the way up, and skip subtrees |
| `Tree.toSexp(grammar, root[, pretty])` | print a tree as an S-expression (debugging, golden tests) |

All the code of this document is in [`java/docs-samples/TreeDemo.java`](../java/docs-samples/TreeDemo.java). It is
compiled and run by `java/templates/run_test.sh`, and every output shown here is the real output of that program.
How to build and run it: [`java/docs-samples/README.md`](../java/docs-samples/README.md).

## 1. Setup

The samples use the Calc grammar (numbers, `+ - * /`, unary `-`, parentheses). A parse tree is made of `Token`s:

| `Token` method | Meaning |
|---|---|
| `isReduction()` | `true` for a rule (nonterminal), `false` for a terminal |
| `children()` | the children (empty for a terminal), unmodifiable |
| `reductionRule()` | index of the rule, `-1` for a terminal |
| `symbol()` | index of the symbol; `Tree.symbolName(grammar, token)` turns it into its name |
| `dataText()` | the text of a terminal (`null` for a reduction); `data()` is the same as a `CharSequence` |
| `line()`, `column()` | 1-based start position; `endLine()`, `endColumn()` the position just after the token |

```java
Grammar grammar = CalcGrammar.create();          // made by the grammar template

static Token parse(Grammar grammar, String source, boolean trim) {
    ParseResult result = new Parser(grammar)
            .parse(Utf16Text.fromString(source), ParserOptions.defaults().withTrimReductions(trim));
    if (!result.isAccepted()) {
        throw new IllegalArgumentException("cannot parse '" + source + "': " + result.status());
    }
    return result.token();                       // the root of the parse tree
}

Token root = parse(grammar, "1 + 2 * 3", false);
```

**`trimReductions`.** With `false` the tree has one node for every rule that was applied, including the chains such
as `Add Exp -> Mult Exp -> Negate Exp -> Value -> Number`. With `true` the parser drops every reduction of the form
`<A> ::= <B>` (a single nonterminal) and the surviving token gets the name `A`: the tree is much smaller, but
`Tree.symbolName` then returns the name of the *outer* rule. The samples use `false` where the shape matters and
`true` where a small tree reads better.

## 2. `Tree.walk`: every token, parents before children

```java
public static Iterable<Token> walk(Token root)
```

The order is pre-order: a reduction comes before its children, and the children come in source order. The result is an
`Iterable`, so use it in a `for` loop. It is lazy: tokens are produced as you ask for them, so `break` is cheap.

```java
int count = 0;
for (Token token : Tree.walk(root)) {
    count++;
    String name = Tree.symbolName(grammar, token);
    System.out.println(token.isReduction() ? "reduction " + name + " (rule " + token.reductionRule() + ")"
                                           : "terminal  " + name + " '" + token.dataText() + "'");
}
System.out.println("tokens: " + count);
```

Output for `1 + 2 * 3` (untrimmed):

```
reduction Add Exp (rule 0)
reduction Add Exp (rule 2)
reduction Mult Exp (rule 5)
reduction Negate Exp (rule 7)
reduction Value (rule 8)
terminal  Number '1'
terminal  + '+'
reduction Mult Exp (rule 3)
reduction Mult Exp (rule 5)
reduction Negate Exp (rule 7)
reduction Value (rule 8)
terminal  Number '2'
terminal  * '*'
reduction Negate Exp (rule 7)
reduction Value (rule 8)
terminal  Number '3'
tokens: 16
```

Typical uses:

```java
// collect something, with its position
List<String> numbers = new ArrayList<>();
for (Token token : Tree.walk(root)) {
    if (!token.isReduction() && Tree.symbolName(grammar, token).equals("Number")) {
        numbers.add(token.dataText() + "@" + token.line() + ":" + token.column());
    }
}
// -> [1@1:1, 2@1:5, 3@1:9]

// stop at the first match (Tree.findFirst does exactly this)
Token star = Tree.findFirst(root, t -> !t.isReduction() && "*".equals(t.dataText()));
// star.column() == 7

// a stream
long reductions = StreamSupport.stream(Tree.walk(root).spliterator(), false).filter(Token::isReduction).count();
// reductions: 11, terminals: 5
```

`walk` does not tell you the depth of a token. If you need the depth, or code that runs after the children, use
`visit`.

## 3. `Tree.visit`: enter, leave, and skipping

```java
public static void visit(Token root, Predicate<Token> enter, Consumer<Token> leave)
```

* `enter` runs **before** a token's children. Return `true` to visit the children, `false` to skip them.
* `leave` runs **after** the children, also for a token whose children were skipped, and for terminals.
* Either callback may be `null`.

Lambdas can only capture effectively final variables, so counters live in a one-element array (or an
`AtomicInteger`).

**Depth: enter goes down, leave goes up.**

```java
int[] depth = {0};
Tree.visit(root,
        token -> {                                   // before the children
            System.out.println("  ".repeat(depth[0]) + "enter " + Tree.symbolName(grammar, token));
            depth[0]++;
            return true;                             // true = visit the children
        },
        token -> depth[0]--);                        // after the children
```

```
enter Add Exp
  enter Add Exp
    enter Mult Exp
      enter Negate Exp
        enter Value
          enter Number
  enter +
  enter Mult Exp
    enter Mult Exp
      enter Negate Exp
        enter Value
          enter Number
    enter *
    enter Negate Exp
      enter Value
        enter Number
```

**Skipping a subtree.** Returning `false` from `enter` does not visit the children, but `leave` still runs, so
enter/leave stay paired.

```java
int[] entered = {0};
int[] left = {0};
Tree.visit(root, token -> {
    entered[0]++;
    return !Tree.symbolName(grammar, token).equals("Mult Exp");     // do not look inside a product
}, token -> left[0]++);
// entered 5 tokens, left 5
```

**Post-order work.** `leave` sees every child before its parent, which is the order an evaluator needs: the operands
are on the stack when the operator is left.

```java
static int evaluate(Grammar grammar, Token root) {
    Deque<Integer> stack = new ArrayDeque<>();
    Tree.visit(root, null, token -> {
        List<Token> children = token.children();
        if (!token.isReduction()) {
            if (Tree.symbolName(grammar, token).equals("Number")) {
                stack.push(Integer.parseInt(token.dataText()));
            }
        } else if (children.size() == 3 && !children.get(1).isReduction()) {          // a op b
            int right = stack.pop();
            int left = stack.pop();
            stack.push(switch (children.get(1).dataText()) {
                case "+" -> left + right;
                case "-" -> left - right;
                case "*" -> left * right;
                default -> left / right;
            });
        } else if (children.size() == 2 && "-".equals(children.get(0).dataText())) {   // - a
            stack.push(-stack.pop());
        }
        // every other rule (one child, or '(' expression ')') leaves its value as it is
    });
    return stack.pop();
}
```

```
1 + 2 * 3 = 7
(1 + 2) * 3 = 9
10 / 2 + 1 * (3 - 4) - -5 = 9
```

The rules are recognised by their **shape** (how many children, whether the middle one is a terminal), not by
name, so the same code works with `trimReductions` on or off. For anything bigger than a calculator, the
[typed AST](JAVA_AST_USAGE.md) is the better tool.

## 4. `Tree.toSexp`: a tree as text

```java
public static String toSexp(Grammar grammar, Token root)                   // one line
public static String toSexp(Grammar grammar, Token root, boolean pretty)   // pretty: one child per line
```

```java
Token trimmed = parse(grammar, "(1 + 2) * 3", true);
System.out.println(Tree.toSexp(grammar, trimmed));
System.out.println(Tree.toSexp(grammar, trimmed, true));
```

```
(Add_Exp (Mult_Exp "(" (Add_Exp (Add_Exp 1) + (Mult_Exp 2)) ")") * (Negate_Exp 3))
(Add_Exp
  (Mult_Exp
    "("
    (Add_Exp
      (Add_Exp 1)
      +
      (Mult_Exp 2))
    ")")
  *
  (Negate_Exp 3))
```

(This tree was parsed with trimming on; read `(Add_Exp 1)` as "a rule whose only content is the number 1": the trimmed
chain took the name of its outermost rule.)

The format:

* A reduction is `(Name child ...)`. Spaces in the nonterminal's name become `_` (`Add Exp` -> `Add_Exp`).
* A terminal is its text. It is written bare when it is not empty and made only of the characters `!` to `~` except
  `(`, `)`, `"`, `;` and `\`. Otherwise it is in double quotes, with `\\`, `\"`, `\n`, `\r` and `\t` escapes. That is
  why the parentheses of the input are written as `"("` and `")"`.
* `pretty` puts every child of a reduction on its own line, indented two spaces per level, but only for a reduction
  that has a reduction among its children. A reduction whose children are all terminals stays on one line.

`toSexp` works on **any** token, not only the root, so you can print a part of the tree:

```java
Token sum = Tree.findFirst(trimmed, t -> Tree.symbolName(grammar, t).equals("Add Exp") && t.children().size() == 3);
System.out.println("any subtree: " + Tree.toSexp(grammar, sum));
```

The output is plain text with no positions, so it is stable and diff-friendly. The repository's own tests use it as a
golden file (`tools/pgt/ast_expected.txt`); for your grammar a unit test can be as short as
`assertEquals("(Add_Exp ...)", Tree.toSexp(grammar, parse(...)))`.

## 5. Related helpers

| Method | Returns |
|---|---|
| `Tree.terminals(root)` | the terminals in source order (`List<Token>`) |
| `Tree.text(root)` | the texts of all terminals concatenated, no separators |
| `Tree.symbolName(grammar, token)` | the name of the token's symbol |
| `Tree.findAll(root, predicate)` / `Tree.findFirst(root, predicate)` | matching tokens, pre-order / the first or `null` |
| `Tree.childrenNamed(grammar, token, name)` / `Tree.childNamed(grammar, token, name)` | direct children with that symbol name / the first or `null` |

## 6. Very deep trees

`walk`, `visit` and `toSexp` use an explicit stack, not recursion. The sample parses `1 + 1 + ... + 1` with 20 001
terms (a left-recursive chain 20 000 levels deep) and handles it:

```
deep tree: 80002 tokens walked, toSexp length 500011
```

Recursive code of your own over `Token.children()` would not be safe on such a tree. The generated typed AST builds
its nodes iteratively (`AstBuilder.build`), but its visitors and `AstNode.text()` recurse, so for inputs this deep
(machine-generated code, long concatenations) prefer `Tree.visit` / `Tree.walk`.

## 7. Pitfalls

* **Names after trimming.** With `trimReductions(true)` a token's symbol name is the outer rule's name (section 1).
  If you search by name, search with the tree you will really get, or use `false`.
* **`dataText()` is `null` for a reduction.** Check `isReduction()` first, or use `Tree.text(token)`.
* **Callbacks and captured variables.** Use an array or `AtomicInteger`, as the samples do.
* **Do not modify the tree.** `children()` is unmodifiable. Build a new structure, or use the typed AST.
* **After error recovery.** With sync tokens the tree is `result.tree()`; it lacks the skipped input
  ([USING_RECOVERY.md](USING_RECOVERY.md)); `walk`/`visit`/`toSexp` work on it as on any tree, but it is not a
  faithful picture of the file.
* **A null root** is not accepted. Check `result.isAccepted()` (and `result.token() != null`) first, as `parse` does.

See also [TREE.md](TREE.md) for the same tools in the other ten languages.
