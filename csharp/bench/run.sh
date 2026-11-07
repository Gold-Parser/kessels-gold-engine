#!/usr/bin/env bash
# Tokenizer-only and full-parse throughput on a generated Calc input. Usage: csharp/bench/run.sh [megabytes] [rounds]
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; root="$(cd "$here/../.." && pwd)"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$work/app" "$work/empty"
python3 "$root/tools/pgt/pgt_expand.py" "$root/csharp/templates/C# - Kessels - Engine grammar.cs.pgt" "$root/tools/pgt/calc_grammar.json" "$work/app/CalcGrammar.cs"
sed "s/TOKENIZER_ARG/${BENCH_TOKENIZER_ARG:-new FlatTables(grammar)}/" "$here/Program.cs" > "$work/app/Program.cs"
cat > "$work/app/Bench.csproj" <<XML
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup><OutputType>Exe</OutputType><TargetFramework>net8.0</TargetFramework><Nullable>enable</Nullable><ImplicitUsings>enable</ImplicitUsings><Optimize>true</Optimize></PropertyGroup>
  <ItemGroup><ProjectReference Include="$root/csharp/GoldEngine/GoldEngine.csproj" /></ItemGroup>
</Project>
XML
python3 "$root/tools/bench/gen_calc_input.py" "$work/input" "${1:-6}"
(cd "$work/app" && dotnet build -c Release -o "$work/bin" -v q -p:RestoreSources="$work/empty" >"$work/build.log" 2>&1) || { tail -20 "$work/build.log"; exit 1; }
rm -rf "$root"/csharp/GoldEngine/obj "$root"/csharp/GoldEngine/bin
dotnet "$work/bin/Bench.dll" "$work/input" "${2:-5}"
