// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
module gold.engine.parser;

import std.format : format;

import gold.engine.enums;
import gold.engine.flat;
import gold.engine.grammar;
import gold.engine.lalr;
import gold.engine.lexer;
import gold.engine.result;
import gold.engine.text;
import gold.engine.token;

/// Parser driver (C: Parse). Stateless between calls, so one instance can be reused.
final class Parser
{
    private Grammar _grammar;
    private FlatTables _tables;

    this(Grammar grammar)
    {
        _grammar = grammar;
        _tables = new FlatTables(grammar);
    }

    ParseResult parseString(string text, ParserOptions options = ParserOptions.init)
    {
        return parse(Utf16Text.fromString(text), options);
    }

    ParseResult parseFile(string path, ParserOptions options = ParserOptions.init)
    {
        return parse(Utf16Text.fromFile(path), options);
    }

    ParseResult parse(Utf16Text text, ParserOptions options = ParserOptions.init)
    {
        if (text.length == 0)
        {
            return ParseResult(ParseStatus.accept, null);
        }

        auto trace = options.trace;
        bool[] sync = resolveSyncTokens(options);
        bool recover = sync !is null;
        int maxErrors = options.maxErrors;
        auto lexer = new Lexer(_tables, text, trace);
        auto machine = new LalrMachine(_tables, _grammar, options.trimReductions, trace);
        ParseResult[] errors;

        ParseResult finish(Token tree, bool truncated = false)
        {
            ParseResult result = errors[0];
            result.errors = errors;
            result.tree = tree;
            result.truncated = truncated;
            return result;
        }

        // Cuts the stack at the deepest entry that accepts `symbol`; false if no entry does.
        bool resync(int symbol)
        {
            long height = cast(long) machine.height;
            while (height >= 0 && !machine.acceptsAt(cast(size_t) height, symbol))
            {
                height--;
            }
            if (height < 0)
            {
                return false;
            }
            machine.truncate(cast(size_t) height);
            return true;
        }

        bool skipping = false; // after a syntax error: dropping tokens until a synchronizing token
        Token token = null;
        while (true)
        {
            if (token is null)
            {
                token = lexer.next();
                if (lexer.status != LexStatus.ok)
                {
                    ParseStatus failStatus;
                    final switch (lexer.status)
                    {
                        case LexStatus.lexicalError: failStatus = ParseStatus.lexicalError; break;
                        case LexStatus.tokenError: failStatus = ParseStatus.tokenError; break;
                        case LexStatus.commentError: failStatus = ParseStatus.commentError; break;
                        case LexStatus.ok:
                        case LexStatus.needMore: failStatus = ParseStatus.commentError; break;
                    }
                    auto failure = ParseResult(failStatus, token);
                    bool broken = lexer.status == LexStatus.tokenError;
                    token = null;
                    if (!recover || broken)
                    {
                        if (errors.length > 0)
                        {
                            errors ~= failure;
                            return finish(null);
                        }
                        return failure;
                    }
                    errors ~= failure; // lexical and comment errors: report, drop the token, go on
                    if (errors.length >= maxErrors)
                    {
                        return finish(null, true);
                    }
                    continue;
                }
            }
            int symbol = token.symbol;
            bool atEnd = _grammar.kindOf(symbol) == SymbolKind.eof;

            if (skipping)
            {
                // Panic mode: drop tokens up to a synchronizing token (or the end) that some stack entry accepts.
                if ((!sync[symbol] && !atEnd) || !resync(symbol))
                {
                    if (atEnd)
                    {
                        return finish(null);
                    }
                    token = null;
                    continue;
                }
                skipping = false;
            }

            if (trace !is null)
            {
                trace.write(format("Token Read: Lalr=%d Symbol=%s[%d] Value='%s'", machine.state, _grammar.nameOf(symbol),
                    symbol, token.hasData ? token.dataText : "(null)"));
            }
            auto step = machine.feed(token);
            if (step == LalrStep.syntaxError)
            {
                auto failure = ParseResult(ParseStatus.syntaxError, token, machine.state, machine.errorStack());
                if (!recover)
                {
                    return failure;
                }
                errors ~= failure;
                if (errors.length >= maxErrors)
                {
                    return finish(null, true);
                }
                skipping = true; // the offending token is looked at again: it may be the synchronizing token
                continue;
            }
            token = null;
            if (step == LalrStep.accept)
            {
                auto root = machine.top;
                if (errors.length > 0)
                {
                    return finish(root);
                }
                auto result = ParseResult(ParseStatus.accept, root);
                result.tree = recover ? root : null;
                return result;
            }
        }
    }

    /// Flags of the synchronizing terminals, or null when recovery is off. Unknown names throw.
    private bool[] resolveSyncTokens(const ParserOptions options)
    {
        if (options.syncTokens.length == 0)
        {
            return null;
        }
        auto flags = new bool[_grammar.symbols.length];
        foreach (name; options.syncTokens)
        {
            int index = -1;
            foreach (i; 0 .. _grammar.symbols.length)
            {
                if (_grammar.kindOf(cast(int) i) == SymbolKind.terminal && _grammar.nameOf(cast(int) i) == name)
                {
                    index = cast(int) i;
                    break;
                }
            }
            if (index < 0)
            {
                throw new ArgumentException("unknown synchronizing token: " ~ name);
            }
            flags[index] = true;
        }
        return flags;
    }
}
