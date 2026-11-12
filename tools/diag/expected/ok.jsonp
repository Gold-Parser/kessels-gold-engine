
Starting to interpret:
<Add Exp> ::= <Add Exp> + <Mult Exp>
<Value> ::= Number
  1
+
<Mult Exp> ::= <Mult Exp> / <Negate Exp>
  <Mult Exp> ::= <Mult Exp> * <Negate Exp>
    <Value> ::= Number
      2
    *
    <Value> ::= ( <Add Exp> )
      (
      <Add Exp> ::= <Add Exp> - <Mult Exp>
        <Value> ::= Number
          3
        -
        <Value> ::= Number
          4
      )
  /
  <Negate Exp> ::= - <Value>
    -
    <Value> ::= Number
      5
