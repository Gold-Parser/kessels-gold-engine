// Lexer-only and chunked access to the tokenizer (comments and white space handled).
// Added on top of the Kessels engine port; the layout is identical in every language port.
// The parser itself reads its tokens through this type, so both always agree.

package goldengine

import (
	"errors"
	"fmt"
)

// LexStatus is the outcome of the last Lexer.Next call.
type LexStatus int

// Lex statuses.
const (
	// LexOK means a terminal, or the EOF token once the input is complete.
	LexOK LexStatus = iota
	// LexNeedMore means chunked input: call Feed or Finish, then Next again.
	LexNeedMore
	// LexLexicalError means the token is the unrecognised character.
	LexLexicalError
	// LexTokenError means the tables produced a non-terminal (corrupt grammar).
	LexTokenError
	// LexCommentError means end of input inside a block comment; the token is the innermost comment start.
	LexCommentError
)

// String returns the CamelCase status name.
func (s LexStatus) String() string {
	names := [...]string{"Ok", "NeedMore", "LexicalError", "TokenError", "CommentError"}
	if int(s) < len(names) {
		return names[s]
	}
	return "Unknown"
}

// Lexer yields the significant terminals of an input: no tree, no LALR machine.
//
// White space and comments (nested block comments and line comments) are skipped exactly like the parser does.
// Tokens are zero-copy views of the text. After EOF the EOF token is returned again on every call. A lexical error
// does not stop the lexer; it continues behind the character.
//
// A lexer made by NewStreamLexer receives its input in pieces (Feed, then Finish). A token is only returned when it
// is certain that more input cannot change it, so the token stream (symbols, text, line, column, offsets) is
// identical for every way of cutting the input. Feed copies the unconsumed tail into a fresh buffer, so tokens
// returned earlier stay valid (the Go port never reuses memory; other ports invalidate them at the next Feed).
type Lexer struct {
	tables    *FlatTables
	trace     ParseTrace
	tk        *DfaTokenizer
	streaming bool
	comments  []*Token
	skipping  bool
	status    LexStatus
	errToken  *Token
}

// NewLexer creates a lexer over a complete text.
func NewLexer(tables *FlatTables, text *Utf16Text, trace ParseTrace) *Lexer {
	return &Lexer{tables: tables, trace: trace, tk: NewDfaTokenizer(tables, text)}
}

// NewStreamLexer creates a lexer that receives its input through Feed and Finish.
func NewStreamLexer(tables *FlatTables, trace ParseTrace) *Lexer {
	return &Lexer{
		tables: tables, trace: trace, streaming: true,
		tk: ResumeDfaTokenizer(tables, NewUtf16TextFromUnits(nil), 1, 1, 0, false),
	}
}

// Feed appends input (stream lexers only). Chunks may split tokens, surrogate pairs and CR LF.
func (l *Lexer) Feed(chunk string) error { return l.FeedUnits(utf16Encode(chunk)) }

// FeedUnits appends UTF-16 code units (stream lexers only).
func (l *Lexer) FeedUnits(chunk []uint16) error {
	if !l.streaming {
		return errors.New("Feed needs a lexer created with NewStreamLexer")
	}
	old := l.tk
	if old.IsComplete() {
		return errors.New("Feed after Finish")
	}
	rest := old.Remaining()
	joined := make([]uint16, 0, len(rest)+len(chunk))
	joined = append(append(joined, rest...), chunk...)
	l.tk = ResumeDfaTokenizer(l.tables, NewUtf16TextFromUnits(joined), old.Line, old.Column, old.Offset(), false)
	return nil
}

// Finish declares the input complete (stream lexers only).
func (l *Lexer) Finish() {
	if l.streaming {
		l.tk.SetComplete()
	}
}

// Status is the outcome of the last Next.
func (l *Lexer) Status() LexStatus { return l.status }

// ErrorToken is the token of the last error status, otherwise nil.
func (l *Lexer) ErrorToken() *Token { return l.errToken }

// Line is the line of the next unit to read.
func (l *Lexer) Line() int { return l.tk.Line }

// Column is the column of the next unit to read.
func (l *Lexer) Column() int { return l.tk.Column }

// Offset is the absolute index (UTF-16 units) of the next unit to read.
func (l *Lexer) Offset() int { return l.tk.Offset() }

// Next returns the next significant token, or nil when the status is LexNeedMore.
func (l *Lexer) Next() *Token {
	g := l.tables.grammar
	for {
		if l.skipping {
			if !l.tk.SkipLineComment() {
				l.status = LexNeedMore
				return nil
			}
			l.skipping = false
		}
		scanned, ok := l.tk.NextToken()
		if !ok {
			l.status = LexNeedMore
			return nil
		}
		tok := &scanned
		kind := g.Symbols[tok.Symbol].Kind

		if len(l.comments) > 0 {
			switch kind {
			case SymbolCommentStart:
				l.comments = append(l.comments, tok)
			case SymbolCommentEnd:
				l.comments = l.comments[:len(l.comments)-1]
			case SymbolEOF:
				start := l.comments[len(l.comments)-1]
				l.comments = l.comments[:0]
				return l.fail(LexCommentError, start)
			}
			continue
		}

		switch kind {
		case SymbolCommentStart:
			l.write("Parse: skipping comment.")
			l.comments = append(l.comments, tok)
		case SymbolCommentLine:
			l.skipping = true
		case SymbolError:
			return l.fail(LexLexicalError, tok)
		case SymbolWhiteSpace:
		case SymbolNonTerminal:
			l.write(fmt.Sprintf("Error: tokenizer returned SYMBOLNONTERMINAL '%s'.", tok.DataText()))
			return l.fail(LexTokenError, tok)
		default:
			l.status = LexOK
			return tok
		}
	}
}

// Each calls yield for every terminal until EOF (not yielded), an error or, when streaming, the end of the fed
// input, or until yield returns false. Status tells which of those happened; calling Each again continues.
func (l *Lexer) Each(yield func(*Token) bool) {
	g := l.tables.grammar
	for {
		tok := l.Next()
		if tok == nil || l.status != LexOK || g.Symbols[tok.Symbol].Kind == SymbolEOF || !yield(tok) {
			return
		}
	}
}

func (l *Lexer) fail(status LexStatus, tok *Token) *Token {
	l.status = status
	l.errToken = tok
	return tok
}

func (l *Lexer) write(line string) {
	if l.trace != nil {
		l.trace.Write(line)
	}
}
