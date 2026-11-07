// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

package goldengine

import "fmt"

// ParseResult is the outcome of a parse.
type ParseResult struct {
	Status    ParseStatus
	Token     *Token // root on accept, offending/innermost token on error; may be nil
	LalrState int    // meaningful for ParseSyntaxError, else -1
	// LalrStack is the LALR state stack (bottom to top) before the failing token caused any reduction;
	// set for ParseSyntaxError only (see ExactExpectedSymbols).
	LalrStack []int
}

// IsAccepted reports whether parsing succeeded.
func (r ParseResult) IsAccepted() bool { return r.Status == ParseAccept }

// ParserOptions configures a parse.
type ParserOptions struct {
	TrimReductions bool
	Trace          ParseTrace
}

// Parser drives tokenizer and LALR machine. It is stateless between calls.
type Parser struct {
	grammar *Grammar
	tables  *FlatTables
}

// NewParser creates a parser for the grammar.
// The lookup tables are compiled once here; reuse one Parser for many texts.
func NewParser(g *Grammar) *Parser { return &Parser{grammar: g, tables: NewFlatTables(g)} }

// ParseString parses a Go string.
func (p *Parser) ParseString(s string, opt ParserOptions) ParseResult {
	return p.Parse(NewUtf16TextFromString(s), opt)
}

// ParseFile parses the contents of a file.
func (p *Parser) ParseFile(path string, opt ParserOptions) (ParseResult, error) {
	text, err := NewUtf16TextFromFile(path)
	if err != nil {
		return ParseResult{}, err
	}
	return p.Parse(text, opt), nil
}

// Parse parses text.
func (p *Parser) Parse(text *Utf16Text, opt ParserOptions) ParseResult {
	if text.Len() == 0 {
		return ParseResult{Status: ParseAccept, LalrState: -1}
	}
	g := p.grammar
	tk := NewDfaTokenizer(p.tables, text)
	m := NewLalrMachine(p.tables, opt.TrimReductions, opt.Trace)
	var comments []*Token
	for {
		line, col := tk.Line, tk.Column
		sym, data, has := tk.NextToken()
		tok := &Token{ReductionRule: -1, Symbol: sym, Data: data, HasData: has, Line: line, Column: col}
		kind := g.Symbols[sym].Kind
		if len(comments) > 0 {
			switch kind {
			case SymbolCommentStart:
				comments = append(comments, tok)
			case SymbolCommentEnd:
				comments = comments[:len(comments)-1]
			case SymbolEOF:
				return ParseResult{Status: ParseCommentError, Token: comments[len(comments)-1], LalrState: -1}
			}
			continue
		}
		switch kind {
		case SymbolCommentStart:
			p.trace(opt, "Parse: skipping comment.")
			comments = append(comments, tok)
			continue
		case SymbolCommentLine:
			tk.SkipLineComment()
			continue
		case SymbolError:
			return ParseResult{Status: ParseLexicalError, Token: tok, LalrState: -1}
		case SymbolWhiteSpace:
			continue
		case SymbolNonTerminal:
			p.trace(opt, fmt.Sprintf("Error: tokenizer returned SYMBOLNONTERMINAL '%s'.", tok.DataText()))
			return ParseResult{Status: ParseTokenError, Token: tok, LalrState: -1}
		}
		if opt.Trace != nil {
			value := "(null)"
			if has {
				value = tok.DataText()
			}
			p.trace(opt, fmt.Sprintf("Token Read: Lalr=%d Symbol=%s[%d] Value='%s'", m.State, g.Symbols[sym].Name, sym, value))
		}
		switch m.Feed(tok) {
		case LalrSyntaxError:
			return ParseResult{Status: ParseSyntaxError, Token: tok, LalrState: m.State, LalrStack: m.ErrorStack()}
		case LalrAccept:
			return ParseResult{Status: ParseAccept, Token: m.Top(), LalrState: -1}
		}
	}
}

func (p *Parser) trace(opt ParserOptions, line string) {
	if opt.Trace != nil {
		opt.Trace.Write(line)
	}
}
