//! Error-recovery test: parses fixed inputs with the Stmts grammar and prints what was found (run by run_test.sh).
//! The output is compared with tools/pgt/recover_expected.txt, which every language reproduces.
#![allow(non_snake_case)]

use gold_engine::{
    diagnose, diagnose_all, format_errors, render_json, render_json_list, render_lsp, render_lsp_list, render_text, tree,
    ParseOptions, Parser, Utf16Text,
};

mod Kw_grammar;
mod Stmts_grammar;

fn main() {
    let grammar = Stmts_grammar::create();
    let parser = Parser::new(&grammar);
    let sync: &[&str] = &[";", "}"];
    let cases: [(&str, &[&str], usize); 12] = [
        ("1 + 2; 3 * 4;", sync, 100),
        ("1 + ; 2 * 3;", sync, 100),
        ("1 2; 3 + ; 4 * ; 5;", sync, 100),
        ("{ 1 + ; 2; } 3;", sync, 100),
        ("1 + 2; $ 3; 4 @ 5;", sync, 100),
        ("(1 +; 2; 3;", sync, 100),
        ("4; (1 + ; 5;", sync, 100),
        ("1 + 2", sync, 100),
        ("1; 2 + 3", sync, 100),
        ("1 +\n;\n2 * ;\n3;", sync, 100),
        ("1 2; 3 + ; 4 * ; 5;", sync, 2),
        ("1 + ; 2;", &[], 100),
    ];
    for (index, (source, sync_tokens, limit)) in cases.iter().enumerate() {
        let text = Utf16Text::from_str(source);
        let options = ParseOptions::default().with_trim_reductions(true).with_sync_tokens(sync_tokens).with_max_errors(*limit);
        let result = parser.parse(&text, options);
        let label = if *limit != 100 {
            "max_errors=2"
        } else if sync_tokens.is_empty() {
            "no recovery"
        } else {
            "sync ; }"
        };
        println!("== {}: {}  [{}] ==", index + 1, source.replace('\n', "\\n"), label);
        println!("status: {:?}", result.status);
        println!("errors: {}", result.errors.len());
        println!("truncated: {}", if result.truncated { "true" } else { "false" });
        match &result.tree {
            Some(root) => println!("tree: {}", tree::to_sexp(&grammar, root, false)),
            None => println!("tree: (none)"),
        }
        if let Some(message) = format_errors(&grammar, &result, &text, "input.txt") {
            println!("diagnostics:");
            println!("{message}");
            let errors = diagnose_all(&grammar, &result, "input.txt");
            println!("json:\n{}", render_json_list(&errors, false));
            println!("lsp:\n{}", render_lsp_list(&errors, false, "kessels-gold"));
        }
        println!();
    }
    if parser.check_sync_tokens(&["nope"]).is_err() {
        println!("unknown sync token: rejected");
    } else {
        println!("unknown sync token: accepted (wrong)");
    }

    // "did you mean": the Kw grammar has keywords next to an identifier class (see tools/pgt/make_kw_grammar.py)
    let kw_grammar = Kw_grammar::create();
    let kw_parser = Parser::new(&kw_grammar);
    let hint_cases = [
        "if x thne y = 1;",
        "while x dp y = 1;",
        "if x THEN y = 1;",
        "if x thn y = 1;",
        "if x thenn y = 1;",
        "if x qqqq y = 1;",
        "if x then;",
        "print 1",
        "while x d y = 1;",
        "pritn 1;",
        "print if;",
        "if x then y = 1; while (x dooo",
    ];
    for (index, source) in hint_cases.iter().enumerate() {
        let text = Utf16Text::from_str(source);
        let result = kw_parser.parse(&text, ParseOptions::default().with_trim_reductions(true));
        let diagnostic = diagnose(&kw_grammar, &result, "input.txt").expect("a syntax error");
        println!("== hint {}: {} ==", index + 1, source);
        println!("{}", render_text(&diagnostic, &text));
        println!("json:\n{}", render_json(&diagnostic, false));
        println!("lsp:\n{}", render_lsp(&diagnostic, false, "kessels-gold"));
        println!();
    }
}
