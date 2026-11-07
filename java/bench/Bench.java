// Benchmark: tokenizer-only and full parse of a large Calc input. Usage: Bench FILE [rounds]
import com.kessels.gold.engine.DfaTokenizer;
import com.kessels.gold.engine.Grammar;
import com.kessels.gold.engine.ParseResult;
import com.kessels.gold.engine.ParseStatus;
import com.kessels.gold.engine.Parser;
import com.kessels.gold.engine.ParserOptions;
import com.kessels.gold.engine.Utf16Text;
import java.nio.file.Path;

public final class Bench {
    public static void main(String[] args) throws Exception {
        int rounds = args.length > 1 ? Integer.parseInt(args[1]) : 5;
        Utf16Text text = Utf16Text.fromFile(Path.of(args[0]));
        Grammar grammar = CalcGrammar.create();
        double mb = text.length() / 1e6;
        Parser parser = new Parser(grammar);
        double bestLex = 1e9;
        double bestParse = 1e9;
        long tokens = 0;
        for (int r = 0; r < rounds; r++) {
            long start = System.nanoTime();
            DfaTokenizer tokenizer = new DfaTokenizer(new com.kessels.gold.engine.FlatTables(grammar), text);
            long count = 0;
            while (tokenizer.nextToken().symbol() != 0) {
                count++;
            }
            tokens = count;
            bestLex = Math.min(bestLex, (System.nanoTime() - start) / 1e9);

            start = System.nanoTime();
            ParseResult result = parser.parse(text, ParserOptions.defaults().withTrimReductions(true));
            if (result.status() != ParseStatus.ACCEPT) {
                throw new IllegalStateException("parse failed");
            }
            bestParse = Math.min(bestParse, (System.nanoTime() - start) / 1e9);
        }
        System.out.printf("input %.1f MB, %d tokens | tokenize %.3f s (%.0f MB/s) | parse %.3f s (%.0f MB/s)%n",
                mb, tokens, bestLex, mb / bestLex, bestParse, mb / bestParse);
    }
}
