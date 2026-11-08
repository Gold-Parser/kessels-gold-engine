//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
//! Sample: parses the cases of docs/DESIGN.md section 9 and prints the results.
//! Run with `cargo run --example sample`.

mod sum_grammar;

use std::fs;
use std::process;

use gold_engine::tree;
use gold_engine::{
    ConsoleTrace, FlatTables, Grammar, LexStatus, Lexer, ParseOptions, ParseResult, ParseStatus, Parser,
    StreamLexer, SymbolKind, Token, Utf16Text,
};

fn main() -> std::io::Result<()> {
    let grammar = sum_grammar::sum_grammar();
    let parser = Parser::new(&grammar);
    let trim = |on: bool| ParseOptions::default().with_trim_reductions(on);

    let block = "1 + 2 /* block */ + 3 // trailing\n";
    run_string(&parser, "A: string, trim=off", block, trim(false));
    run_string(&parser, "B: string, trim=on", block, trim(true));
    run_file(
        &parser,
        "C: file with CRLF, trim=on",
        "40 +\r\n  2\r\n",
        trim(true),
    )?;
    run_string(&parser, "D: syntax error", "1 + + 2", trim(false));
    run_string(&parser, "E: lexical error", "1 $ 2", trim(false));
    run_string(
        &parser,
        "F: unterminated comment",
        "1 + /* never closed",
        trim(false),
    );
    run_string(&parser, "G: empty input", "", trim(false));
    run_string(
        &parser,
        "H: unicode whitespace",
        "1\u{00A0}+\u{3000}2",
        trim(false),
    );

    let mut console = ConsoleTrace;
    let traced = trim(true).with_trace(&mut console);
    run_string(&parser, "I: trace, trim=on", "1 + 2", traced);

    run_string(
        &parser,
        "J: syntax error at first token",
        "+ 1",
        trim(false),
    );
    run_string(
        &parser,
        "K: nested comments",
        "1 /* a /* b */ c */ + 2",
        trim(true),
    );
    run_string(
        &parser,
        "L: line comment at EOF",
        "1 + 2 // no newline",
        trim(true),
    );
    run_string(
        &parser,
        "M: lone CR and CRLF line breaks",
        "1\r+\r\n2",
        trim(true),
    );
    lexer_cases(&grammar, &parser, trim(true));
    Ok(())
}

fn lexer_cases(grammar: &Grammar, parser: &Parser, trim: ParseOptions) {
    let tables = FlatTables::new(grammar);
    let mixed = "40 +\r\n 22 /* a\n b */ + 3 // x\r+ 4";
    println!("== N: lexer-only token list with positions ==");
    println!("{}\n", lex_whole(grammar, &tables, mixed).join("\n"));

    println!("== O: chunked lexing equals whole-text lexing ==");
    let sources = [mixed, "1 $ 2", "1 + /* never closed", "7 // tail\r\n+ 8"];
    for (index, source) in sources.iter().enumerate() {
        let whole = lex_whole(grammar, &tables, source);
        let units: Vec<u16> = source.encode_utf16().collect();
        let same = (1..=units.len()).all(|size| lex_chunked(grammar, &tables, &units, size) == whole);
        println!(
            "input {}: {} tokens, chunk sizes 1..{} {}",
            index + 1,
            whole.len(),
            units.len(),
            if same { "identical" } else { "DIFFER" }
        );
        for line in whole.iter().filter(|line| !line.starts_with("Ok ")) {
            println!("  problem: {line}");
        }
    }
    println!();

    println!("== P: parse tree spans ==");
    let text = Utf16Text::from_str("1 +\n 22 + 3");
    let result = parser.parse(&text, trim);
    dump_spans(grammar, result.token.as_ref().expect("accepted"), 0);
    println!();

    tree_cases(grammar, parser);
}

fn tree_cases(grammar: &Grammar, parser: &Parser) {
    let trim = || ParseOptions::default().with_trim_reductions(true);
    let text = Utf16Text::from_str("1 +\n 22 + 3");
    let result = parser.parse(&text, trim());
    let root = result.token.as_ref().expect("accepted");
    let name = |t: &Token| tree::symbol_name(grammar, t).to_string();
    let texts = |tokens: Vec<&Token>| {
        tokens.iter().map(|t| t.data_text().unwrap_or_default()).collect::<Vec<_>>()
    };
    println!("== Q: tree utilities ==");
    println!("sexp: {}", tree::to_sexp(grammar, root, false));
    println!("pretty:\n{}", tree::to_sexp(grammar, root, true));
    println!("text: {}", tree::text(root));
    println!("terminals: {}", texts(tree::terminals(root).collect()).join(" | "));
    println!("walk: {}", tree::walk(root).map(|t| name(t)).collect::<Vec<_>>().join(" "));
    println!("find_all Number: {}", texts(tree::find_all(root, |t| name(t) == "Number")).join(" "));
    println!("find_first +: {}", span(tree::find_first(root, |t| name(t) == "+").expect("plus")));
    println!(
        "find_first Nope: {}",
        if tree::find_first(root, |t| name(t) == "Nope").is_none() { "(none)" } else { "found" }
    );
    println!("child_named Expr: {}", tree::to_sexp(grammar, tree::child_named(grammar, root, "Expr").expect("expr"), false));
    println!("children_named +: {}", tree::children_named(grammar, root, "+").len());
    println!(
        "child_named Nope: {}",
        if tree::child_named(grammar, root, "Nope").is_none() { "(none)" } else { "found" }
    );
    let events = std::cell::RefCell::new(Vec::<String>::new());
    tree::visit(
        root,
        |t| {
            events.borrow_mut().push(format!(">{}", name(t)));
            name(t) != "Expr"
        },
        |t| events.borrow_mut().push(format!("<{}", name(t))),
    );
    println!("visit (skip Expr children): {}", events.borrow().join(" "));
    println!(
        "quoting: {} {} {} {}",
        tree::atom("a \"b\"\\"),
        tree::atom(""),
        tree::atom("x;y"),
        tree::atom("tab\there")
    );
    let big = format!("1{}", " + 1".repeat(20000));
    let big_text = Utf16Text::from_str(&big);
    let big_result = parser.parse(&big_text, trim());
    let deep = big_result.token.as_ref().expect("accepted");
    println!(
        "deep: {} tokens, {} terminals, sexp {} chars, text {} chars\n",
        tree::walk(deep).count(),
        tree::terminals(deep).count(),
        tree::to_sexp(grammar, deep, false).chars().count(),
        tree::text(deep).chars().count()
    );
}

fn span(token: &Token) -> String {
    format!(
        "{}:{}-{}:{} @{}..{}",
        token.line, token.column, token.end_line, token.end_column, token.offset, token.end_offset
    )
}

fn lex_line(grammar: &Grammar, status: LexStatus, token: &Token) -> String {
    let text = token.data_text().map_or(String::new(), |t| format!(" '{t}'"));
    format!("{} {}{} {}", status.display_name(), grammar.symbol_name(token.symbol), text, span(token))
}

fn is_eof(grammar: &Grammar, status: LexStatus, token: &Token) -> bool {
    status == LexStatus::Ok && grammar.symbols[token.symbol].kind == SymbolKind::Eof
}

fn lex_whole(grammar: &Grammar, tables: &FlatTables, source: &str) -> Vec<String> {
    let text = Utf16Text::from_str(source);
    let mut lexer = Lexer::new(tables, &text);
    let mut lines = Vec::new();
    loop {
        let token = lexer.next_token();
        lines.push(lex_line(grammar, lexer.status(), &token));
        if is_eof(grammar, lexer.status(), &token) {
            return lines;
        }
    }
}

fn lex_chunked(grammar: &Grammar, tables: &FlatTables, units: &[u16], size: usize) -> Vec<String> {
    let mut lexer = StreamLexer::new(tables);
    let mut lines = Vec::new();
    for chunk in units.chunks(size) {
        lexer.feed_units(chunk);
        drain(grammar, &mut lexer, &mut lines);
    }
    lexer.finish();
    drain(grammar, &mut lexer, &mut lines);
    lines
}

fn drain(grammar: &Grammar, lexer: &mut StreamLexer, lines: &mut Vec<String>) {
    loop {
        let Some((status, token)) = lexer.next_token() else { return };
        lines.push(lex_line(grammar, status, &token));
        if is_eof(grammar, status, &token) {
            return;
        }
    }
}

fn dump_spans(grammar: &Grammar, token: &Token, depth: usize) {
    let indent = "  ".repeat(depth);
    let name = grammar.symbol_name(token.symbol);
    if token.is_reduction() {
        println!("{indent}{name} {}", span(token));
    } else {
        println!("{indent}{name} '{}' {}", token.data_text().unwrap_or_default(), span(token));
    }
    for child in &token.children {
        dump_spans(grammar, child, depth + 1);
    }
}

/// Parses an in-memory string: the text must outlive the tokens that borrow it.
fn run_string(parser: &Parser, title: &str, input: &str, options: ParseOptions) {
    println!("== {title} ==");
    let text = Utf16Text::from_str(input);
    print_result(parser.grammar(), &parser.parse(&text, options));
}

/// Writes `content` to a temporary file, parses it with `parse_file_with`, deletes it.
fn run_file(
    parser: &Parser,
    title: &str,
    content: &str,
    options: ParseOptions,
) -> std::io::Result<()> {
    println!("== {title} ==");
    let path = std::env::temp_dir().join(format!("gold_sample_{}.txt", process::id()));
    fs::write(&path, content)?;
    let outcome = parser.parse_file_with(&path, options, |result| {
        print_result(parser.grammar(), &result);
    });
    fs::remove_file(&path)?;
    outcome
}

fn print_result(grammar: &Grammar, result: &ParseResult) {
    println!("status: {:?}", result.status);
    if result.status == ParseStatus::SyntaxError {
        println!("lalr state: {}", result.lalr_state.map_or(-1, |s| s as i64));
    }
    match (&result.token, result.is_accepted()) {
        (Some(token), true) => dump(grammar, token, 0),
        (None, true) => println!("(no tokens)"),
        (Some(token), false) => println!(
            "token: '{}' @{}:{}",
            token.data_text().unwrap_or_default(),
            token.line,
            token.column
        ),
        (None, false) => {}
    }
    println!();
}

fn dump(grammar: &Grammar, token: &Token, depth: usize) {
    let indent = "  ".repeat(depth);
    let name = grammar.symbol_name(token.symbol);
    match token.reduction_rule {
        Some(rule) => {
            println!(
                "{indent}{name} [rule {rule}: {}] @{}:{}",
                grammar.rules[rule].description, token.line, token.column
            );
            for child in &token.children {
                dump(grammar, child, depth + 1);
            }
        }
        None => println!(
            "{indent}{name} '{}' @{}:{}",
            token.data_text().unwrap_or_default(),
            token.line,
            token.column
        ),
    }
}
