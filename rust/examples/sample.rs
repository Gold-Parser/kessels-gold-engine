//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
//! Sample: parses the cases of docs/DESIGN.md section 9 and prints the results.
//! Run with `cargo run --example sample`.

mod sum_grammar;

use std::fs;
use std::process;

use gold_engine::{
    ConsoleTrace, Grammar, ParseOptions, ParseResult, ParseStatus, Parser, Token, Utf16Text,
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
    Ok(())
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
