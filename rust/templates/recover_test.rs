//! Error-recovery test: parses fixed inputs with the Stmts grammar and prints what was found (run by run_test.sh).
//! The output is compared with tools/pgt/recover_expected.txt, which every language reproduces.
#![allow(non_snake_case)]

use gold_engine::{diagnose_all, format_errors, render_json_list, render_lsp_list, tree, ParseOptions, Parser, Utf16Text};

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
}
