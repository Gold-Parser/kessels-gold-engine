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
	// Errors, with error recovery (ParserOptions.SyncTokens): every error found, in input order, each a ParseResult
	// of its own (so FormatError works on it); Status/Token/LalrState/LalrStack then describe the first one.
	Errors []ParseResult
	// Tree is the parse tree when the input was parsed to the end (also after recovered errors; it lacks the
	// skipped input), otherwise nil; nil without recovery.
	Tree *Token
	// Truncated reports that parsing stopped because MaxErrors was reached.
	Truncated bool
}

// IsAccepted reports whether parsing succeeded.
func (r ParseResult) IsAccepted() bool { return r.Status == ParseAccept }

// ParserOptions configures a parse.
type ParserOptions struct {
	TrimReductions bool
	Trace          ParseTrace
	// SyncTokens are the names of terminals to resynchronize on after a syntax error (error recovery, e.g.
	// ";" and "}"); empty = stop at the first error. An unknown name (or a nonterminal) makes Parse panic;
	// check names first with CheckSyncTokens.
	SyncTokens []string
	// MaxErrors stops a recovering parse after that many errors (0 = 100).
	MaxErrors int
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

// CheckSyncTokens reports an error when a name is not a terminal of the grammar (usable in ParserOptions.SyncTokens).
func (p *Parser) CheckSyncTokens(names []string) error {
	_, err := p.syncFlags(names)
	return err
}

// syncFlags returns one flag per symbol: true for the synchronizing terminals.
func (p *Parser) syncFlags(names []string) ([]bool, error) {
	flags := make([]bool, len(p.grammar.Symbols))
	for _, name := range names {
		found := false
		for i, sym := range p.grammar.Symbols {
			if sym.Kind == SymbolTerminal && sym.Name == name {
				flags[i], found = true, true
				break
			}
		}
		if !found {
			return nil, fmt.Errorf("unknown synchronizing token: %s", name)
		}
	}
	return flags, nil
}

// resync cuts the stack at the deepest entry that accepts symbol; false if no entry does.
func resync(m *LalrMachine, symbol int) bool {
	for height := m.Height(); height >= 0; height-- {
		if m.AcceptsAt(height, symbol) {
			m.Truncate(height)
			return true
		}
	}
	return false
}

// recovered builds the result of a recovering parse that found errors; the first error gives the status fields.
func recovered(errors []ParseResult, tree *Token, truncated bool) ParseResult {
	first := errors[0]
	first.Errors, first.Tree, first.Truncated = errors, tree, truncated
	return first
}

// Parse parses text. It panics when opt.SyncTokens names something that is not a terminal (see CheckSyncTokens).
func (p *Parser) Parse(text *Utf16Text, opt ParserOptions) ParseResult {
	if text.Len() == 0 {
		return ParseResult{Status: ParseAccept, LalrState: -1}
	}
	g := p.grammar
	recover := len(opt.SyncTokens) > 0
	var sync []bool
	if recover {
		var err error
		if sync, err = p.syncFlags(opt.SyncTokens); err != nil {
			panic(err.Error())
		}
	}
	maxErrors := opt.MaxErrors
	if maxErrors <= 0 {
		maxErrors = 100
	}
	lx := NewLexer(p.tables, text, opt.Trace)
	m := NewLalrMachine(p.tables, opt.TrimReductions, opt.Trace)
	var errors []ParseResult
	var pending *Token // the offending token, looked at again after a syntax error
	skipping := false  // after a syntax error: dropping tokens until a synchronizing token
	for {
		tok := pending
		pending = nil
		if tok == nil {
			tok = lx.Next()
			var failure ParseResult
			switch lx.Status() {
			case LexLexicalError:
				failure = ParseResult{Status: ParseLexicalError, Token: tok, LalrState: -1}
			case LexTokenError:
				failure = ParseResult{Status: ParseTokenError, Token: tok, LalrState: -1}
			case LexCommentError:
				failure = ParseResult{Status: ParseCommentError, Token: tok, LalrState: -1}
			}
			if failure.Token != nil {
				if !recover || failure.Status == ParseTokenError {
					if len(errors) > 0 {
						return recovered(append(errors, failure), nil, false)
					}
					return failure
				}
				errors = append(errors, failure) // lexical and comment errors: report, drop the token, go on
				if len(errors) >= maxErrors {
					return recovered(errors, nil, true)
				}
				continue
			}
		}
		sym, has := tok.Symbol, tok.HasData

		if skipping {
			// Panic mode: drop tokens up to a synchronizing token (or the end) that some stack entry accepts.
			atEnd := g.Symbols[sym].Kind == SymbolEOF
			if (!sync[sym] && !atEnd) || !resync(m, sym) {
				if atEnd {
					return recovered(errors, nil, false)
				}
				continue
			}
			skipping = false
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
			failure := ParseResult{Status: ParseSyntaxError, Token: tok, LalrState: m.State, LalrStack: m.ErrorStack()}
			if !recover {
				return failure
			}
			errors = append(errors, failure)
			if len(errors) >= maxErrors {
				return recovered(errors, nil, true)
			}
			skipping = true
			pending = tok // it may be the synchronizing token
		case LalrAccept:
			root := m.Top()
			if len(errors) > 0 {
				return recovered(errors, root, false)
			}
			result := ParseResult{Status: ParseAccept, Token: root, LalrState: -1}
			if recover {
				result.Tree = root
			}
			return result
		}
	}
}

func (p *Parser) trace(opt ParserOptions, line string) {
	if opt.Trace != nil {
		opt.Trace.Write(line)
	}
}
