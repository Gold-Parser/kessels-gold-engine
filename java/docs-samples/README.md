# Java samples of the documentation

| File | Document |
|---|---|
| `TreeDemo.java` | [docs/JAVA_TREE_UTILITIES.md](../../docs/JAVA_TREE_UTILITIES.md): `Tree.walk`, `Tree.visit`, `Tree.toSexp` |
| `AstDemo.java` | [docs/JAVA_AST_USAGE.md](../../docs/JAVA_AST_USAGE.md): the typed AST of `Java - Kessels - Engine ast.java` |
| `*.expected.txt` | the output of the samples; `templates/run_test.sh` compares it |

Both use the Calc grammar. They are in the default package, because the generated `CalcAst.java` is (its classes are
package-private). From the repository root:

    P=tools/pgt
    mkdir -p /tmp/w/classes
    python3 $P/pgt_expand.py "java/templates/Java - Kessels - Engine grammar.java.pgt" $P/calc_grammar.json /tmp/w/CalcGrammar.java
    python3 $P/pgt_expand.py "java/templates/Java - Kessels - Engine ast.java.pgt"     $P/calc_grammar.json /tmp/w/CalcAst.java
    javac -Xlint:all,-auxiliaryclass -d /tmp/w/classes $(find java/src/main/java -name '*.java') \
          /tmp/w/CalcGrammar.java /tmp/w/CalcAst.java java/docs-samples/*.java
    java -cp /tmp/w/classes TreeDemo
    java -cp /tmp/w/classes AstDemo

(`pgt_expand.py` stands in for GOLD Parser Builder here; with the real tool, create `CalcGrammar.java` and
`CalcAst.java` from your grammar with the two templates.)
