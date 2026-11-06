// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

package goldengine

import "fmt"

// LalrOutcome is the result of feeding a token to the machine.
type LalrOutcome int

// Outcomes.
const (
	LalrSyntaxError LalrOutcome = iota
	LalrAccept
	LalrShift
	LalrGoto
)

type stackEntry struct {
	token *Token
	state int
}

// LalrMachine walks the LALR table and keeps the parse stack.
type LalrMachine struct {
	grammar *Grammar
	trim    bool
	trace   ParseTrace
	State   int
	stack   []stackEntry
}

// NewLalrMachine creates a machine in the initial state.
func NewLalrMachine(g *Grammar, trim bool, trace ParseTrace) *LalrMachine {
	return &LalrMachine{grammar: g, trim: trim, trace: trace, State: g.InitialLalrState}
}

// Top returns the token on top of the stack, or nil.
func (m *LalrMachine) Top() *Token {
	if len(m.stack) == 0 {
		return nil
	}
	return m.stack[len(m.stack)-1].token
}

func (m *LalrMachine) tracef(format string, args ...any) {
	if m.trace != nil {
		m.trace.Write(fmt.Sprintf(format, args...))
	}
}

func (m *LalrMachine) name(sym int) string { return m.grammar.Symbols[sym].Name }

func (m *LalrMachine) find(sym int) *LalrAction {
	acts := m.grammar.LalrStates[m.State].Actions
	for i := range acts {
		if acts[i].Entry == sym {
			return &acts[i]
		}
	}
	return nil
}

func (m *LalrMachine) pop() (stackEntry, bool) {
	if len(m.stack) == 0 {
		return stackEntry{}, false
	}
	e := m.stack[len(m.stack)-1]
	m.stack = m.stack[:len(m.stack)-1]
	return e, true
}

// stepNonTerminal performs the goto for a reduced token and pushes it.
func (m *LalrMachine) stepNonTerminal(tok *Token) bool {
	a := m.find(tok.Symbol)
	if a == nil || (a.Kind != ActionGoto && a.Kind != ActionShift) {
		return false
	}
	prev := m.State
	m.State = a.Target
	if a.Kind == ActionGoto {
		m.tracef("LALR Goto: Lalr=%d", m.State)
	} else {
		m.tracef("LALR Shift: Lalr=%d", m.State)
	}
	m.stack = append(m.stack, stackEntry{tok, prev})
	return true
}

// Feed processes one terminal token.
func (m *LalrMachine) Feed(input *Token) LalrOutcome {
	g := m.grammar
	for {
		a := m.find(input.Symbol)
		if a == nil {
			m.tracef("LALR Syntax error: symbol %d not found in LALR table %d.", input.Symbol, m.State)
			return LalrSyntaxError
		}
		switch a.Kind {
		case ActionAccept:
			m.tracef("LALR Accept: Target=%d", a.Target)
			return LalrAccept
		case ActionShift, ActionGoto:
			prev := m.State
			m.State = a.Target
			if a.Kind == ActionShift {
				m.tracef("LALR Shift: Lalr=%d", m.State)
			} else {
				m.tracef("LALR Goto: Lalr=%d", m.State)
			}
			m.stack = append(m.stack, stackEntry{input, prev})
			if a.Kind == ActionShift {
				return LalrShift
			}
			return LalrGoto
		case ActionReduce:
			if a.Target < 0 || a.Target >= len(g.Rules) {
				return LalrSyntaxError
			}
			rule := &g.Rules[a.Target]
			m.tracef("LALR Reduce: Lalr=%d TargetRule=%s[%d] ==> %s", m.State, m.name(rule.Head), rule.Head, rule.Description)
			if m.trim && len(rule.Symbols) == 1 && g.Symbols[rule.Symbols[0]].Kind == SymbolNonTerminal {
				m.tracef("LALR TrimReduction.")
				top, ok := m.pop()
				if !ok {
					return LalrSyntaxError
				}
				m.State = top.state
				top.token.Symbol = rule.Head
				if !m.stepNonTerminal(top.token) {
					return LalrSyntaxError
				}
				continue
			}
			n := len(rule.Symbols)
			red := &Token{ReductionRule: a.Target, Symbol: rule.Head, Children: make([]*Token, n), Line: input.Line, Column: input.Column}
			for i := n; i > 0; i-- {
				e, ok := m.pop()
				if !ok {
					return LalrSyntaxError
				}
				rs := rule.Symbols[i-1]
				if e.token.HasData {
					m.tracef("  + Symbol=%s[%d] RuleSymbol=%s[%d] Value='%s' Lalr=%d", m.name(e.token.Symbol), e.token.Symbol, m.name(rs), rs, e.token.DataText(), e.state)
				} else {
					m.tracef("  + Symbol=%s[%d] RuleSymbol=%s[%d] Lalr=%d", m.name(e.token.Symbol), e.token.Symbol, m.name(rs), rs, e.state)
				}
				red.Children[i-1] = e.token
				m.State = e.state
				red.Line, red.Column = e.token.Line, e.token.Column
			}
			m.tracef("Calling Lalr 1: Lalr=%d Symbol=%s[%d]", m.State, m.name(rule.Head), rule.Head)
			if !m.stepNonTerminal(red) {
				return LalrSyntaxError
			}
			m.tracef("Calling Lalr 2: Lalr=%d Symbol=%s[%d]", m.State, m.name(input.Symbol), input.Symbol)
		default:
			return LalrSyntaxError
		}
	}
}
