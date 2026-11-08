// Benchmark: tokenizer-only and full parse of a large Calc input. Usage: bench FILE [rounds]
use std::time::Instant;

use gold_engine::{DfaTokenizer, FlatTables, ParseOptions, ParseStatus, Parser, Utf16Text};

mod Calc_grammar;

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let rounds: usize = args.get(2).and_then(|r| r.parse().ok()).unwrap_or(5);
    let text = Utf16Text::from_file(&args[1]).expect("read input");
    let grammar = Calc_grammar::create();
    let mb = text.units().len() as f64 / 1e6;
    let (mut best_lex, mut best_parse, mut tokens) = (f64::MAX, f64::MAX, 0usize);
    let parser = Parser::new(&grammar);
    let tables = FlatTables::new(&grammar);
    for _ in 0..rounds {
        let start = Instant::now();
        let mut tokenizer = DfaTokenizer::new(&tables, &text);
        let mut count = 0;
        while tokenizer.next_token().expect("complete").symbol != 0 {
            count += 1;
        }
        tokens = count;
        best_lex = best_lex.min(start.elapsed().as_secs_f64());

        let start = Instant::now();
        let result = parser.parse(&text, ParseOptions::default().with_trim_reductions(true));
        assert!(result.status == ParseStatus::Accept, "parse failed");
        best_parse = best_parse.min(start.elapsed().as_secs_f64());
    }
    println!(
        "input {mb:.1} MB, {tokens} tokens | tokenize {best_lex:.3} s ({:.0} MB/s) | parse {best_parse:.3} s ({:.0} MB/s)",
        mb / best_lex,
        mb / best_parse
    );
}
