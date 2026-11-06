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
rm -rf "$root"/csharp/GoldEngine/obj "$root"/csharp/GoldEngine/bin
"$pgt/check_cases.sh" -- dotnet "$work/bin/Calc.dll" && "$root/tools/diag/check.sh" -- dotnet "$work/bin/Calc.dll" && echo "PASS csharp templates" || { echo "FAIL csharp templates"; exit 1; }
