#!/usr/bin/env bash
# Expands the C# templates for the Calc grammar, builds them with the engine project and checks the
# generated interpreter against the output of the original C templates (tools/pgt/expected).
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"; pgt="$root/tools/pgt"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$work/app" "$work/empty"
expand() { python3 "$pgt/pgt_expand.py" "$here/$1" "$pgt/calc_grammar.json" "$work/app/$2"; }
expand "C# - Kessels - Engine grammar.cs.pgt" CalcGrammar.cs && expand "C# - Kessels - Engine template.cs.pgt" Calc.cs || { echo "FAIL csharp templates (expand)"; exit 1; }
cat > "$work/app/Calc.csproj" <<XML
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup><OutputType>Exe</OutputType><TargetFramework>net8.0</TargetFramework><Nullable>enable</Nullable><ImplicitUsings>enable</ImplicitUsings><TreatWarningsAsErrors>true</TreatWarningsAsErrors></PropertyGroup>
  <ItemGroup><ProjectReference Include="$root/csharp/GoldEngine/GoldEngine.csproj" /></ItemGroup>
</Project>
XML
# NuGet is unreachable offline: restore from an empty local source (nothing needs downloading).
(cd "$work/app" && dotnet build -c Release -o "$work/bin" -v q -p:RestoreSources="$work/empty" >"$work/build.log" 2>&1) || { cat "$work/build.log" | tail -20; echo "FAIL csharp templates (build)"; exit 1; }
# typed AST + tree utilities: a second project (its own Main) with the grammar, the generated AST and the test
mkdir -p "$work/ast"
python3 "$pgt/pgt_expand.py" "$here/C# - Kessels - Engine grammar.cs.pgt" "$pgt/calc_grammar.json" "$work/ast/CalcGrammar.cs" \
  && python3 "$pgt/pgt_expand.py" "$here/C# - Kessels - Engine ast.cs.pgt" "$pgt/calc_grammar.json" "$work/ast/CalcAst.cs" || { echo "FAIL csharp templates (expand ast)"; exit 1; }
cp "$here/AstTest.cs" "$work/ast/"; cp "$work/app/Calc.csproj" "$work/ast/AstTest.csproj"
(cd "$work/ast" && dotnet build -c Release -o "$work/astbin" -v q -p:RestoreSources="$work/empty" >"$work/build.log" 2>&1) || { tail -20 "$work/build.log"; echo "FAIL csharp templates (build ast)"; exit 1; }
mkdir -p "$work/rec" && python3 "$pgt/pgt_expand.py" "$here/C# - Kessels - Engine grammar.cs.pgt" "$pgt/stmts_grammar.json" "$work/rec/StmtsGrammar.cs" \
  && python3 "$pgt/pgt_expand.py" "$here/C# - Kessels - Engine grammar.cs.pgt" "$pgt/kw_grammar.json" "$work/rec/KwGrammar.cs" \
  && cp "$here/RecoverTest.cs" "$work/rec/" && cp "$work/app/Calc.csproj" "$work/rec/RecoverTest.csproj" || { echo "FAIL csharp templates (expand stmts)"; exit 1; }
(cd "$work/rec" && dotnet build -c Release -o "$work/recbin" -v q -p:RestoreSources="$work/empty" >"$work/build.log" 2>&1) || { tail -20 "$work/build.log"; echo "FAIL csharp templates (build recover)"; exit 1; }
rm -rf "$root"/csharp/GoldEngine/obj "$root"/csharp/GoldEngine/bin
"$pgt/check_cases.sh" -- dotnet "$work/bin/Calc.dll" && "$root/tools/diag/check.sh" -- dotnet "$work/bin/Calc.dll" && { [ "$(dotnet "$work/astbin/AstTest.dll")" = "$(cat "$pgt/ast_expected.txt")" ] || { echo "FAIL csharp typed AST"; exit 1; }; echo "  ok    typed AST (evaluator + visitor)"; } && { [ "$(dotnet "$work/recbin/RecoverTest.dll")" = "$(cat "$pgt/recover_expected.txt")" ] || { echo "FAIL csharp error recovery"; exit 1; }; echo "  ok    error recovery (sync tokens)"; } && echo "PASS csharp templates" || { echo "FAIL csharp templates"; exit 1; }
