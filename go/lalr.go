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
	tables  *FlatTables
	trim    bool
	trace   ParseTrace
	State   int
	stack   []stackEntry

	// Journal for exact error reporting: while one token is fed, every pop below the stack height that
	// existed when Feed started is remembered (low = lowest height reached).
	startState int
	low        int
	journal    []int
}

// NewLalrMachine creates a machine in the initial state.
func NewLalrMachine(tables *FlatTables, trim bool, trace ParseTrace) *LalrMachine {
	g := tables.grammar
	return &LalrMachine{grammar: g, tables: tables, trim: trim, trace: trace, State: g.InitialLalrState, startState: g.InitialLalrState}
}

// ErrorStack returns the LALR state stack (bottom to top, ending with the current state) as it was when the
// last Feed started, i.e. before that token triggered any reductions.
func (m *LalrMachine) ErrorStack() []int {
	states := make([]int, 0, m.low+len(m.journal)+1)
	for i := 0; i < m.low; i++ {
		states = append(states, m.stack[i].state)
	}
	for i := len(m.journal) - 1; i >= 0; i-- {
		states = append(states, m.journal[i])
	}
	return append(states, m.startState)
}

// Accepts is a dry run: would the terminal symbol be accepted from this state stack? It works on a copy of
// states (bottom to top); only states are needed, no tokens.
func Accepts(g *Grammar, states []int, symbol int) bool {
	find := func(state, symbol int) (LalrAction, bool) {
		for _, a := range g.LalrStates[state].Actions {
			if a.Entry == symbol {
				return a, true
			}
		}
		return LalrAction{}, false
	}
	stack := append([]int(nil), states...)
	for guard := 0; guard < 10000; guard++ { // guards against cyclic (malformed) tables
		action, ok := find(stack[len(stack)-1], symbol)
		if !ok {
			return false
		}
		if action.Kind != ActionReduce {
			return true // shift or accept
		}
		if action.Target < 0 || action.Target >= len(g.Rules) {
			return false
		}
		rule := &g.Rules[action.Target]
		if len(stack) <= len(rule.Symbols) {
			return false
		}
		stack = stack[:len(stack)-len(rule.Symbols)]
		goTo, ok := find(stack[len(stack)-1], rule.Head)
		if !ok || (goTo.Kind != ActionShift && goTo.Kind != ActionGoto) {
			return false
		}
		stack = append(stack, goTo.Target)
	}
	return false
}

// Top returns the token on top of the stack, or nil.
func (m *LalrMachine) Top() *Token {
	if len(m.stack) == 0 {
		return nil
	}
	return m.stack[len(m.stack)-1].token
}

// Height returns the number of entries on the parse stack.
func (m *LalrMachine) Height() int { return len(m.stack) }

// AcceptsAt is a dry run: would the terminal symbol be accepted if the stack were cut to height entries?
// Reductions are followed on a virtual stack; nothing is changed.
func (m *LalrMachine) AcceptsAt(height, symbol int) bool {
	now := len(m.stack)
	stateAt := func(i int) int {
		if i < now {
			return m.stack[i].state
		}
		return m.State
	}
	base := height
	var extra []int
	for guard := 0; guard < 10_000; guard++ { // guards against cyclic (malformed) tables
		top := 0
		if len(extra) > 0 {
			top = extra[len(extra)-1]
		} else {
			top = stateAt(base)
		}
		action, ok := m.tables.lalrAction(top, symbol)
		if !ok {
			return false
		}
		if action.Kind != ActionReduce {
			return true // shift or accept
		}
		rule := &m.grammar.Rules[action.Target]
		pops := len(rule.Symbols)
		for pops > 0 && len(extra) > 0 {
			extra = extra[:len(extra)-1]
			pops--
		}
		if pops > base {
			return false
		}
		base -= pops
		below := 0
		if len(extra) > 0 {
			below = extra[len(extra)-1]
		} else {
			below = stateAt(base)
		}
		goTo, ok := m.tables.lalrAction(below, rule.Head)
		if !ok || (goTo.Kind != ActionShift && goTo.Kind != ActionGoto) {
			return false
		}
		extra = append(extra, goTo.Target)
	}
	return false
}

// Truncate pops the parse stack down to height entries (the discarded tokens are dropped).
func (m *LalrMachine) Truncate(height int) {
	if height < len(m.stack) {
		m.State = m.stack[height].state
		m.stack = m.stack[:height]
	}
}

func (m *LalrMachine) tracef(format string, args ...any) {
	if m.trace != nil {
		m.trace.Write(fmt.Sprintf(format, args...))
	}
}

func (m *LalrMachine) name(sym int) string { return m.grammar.Symbols[sym].Name }

func (m *LalrMachine) find(sym int) (LalrAction, bool) { return m.tables.lalrAction(m.State, sym) }

func (m *LalrMachine) pop() (stackEntry, bool) {
	if len(m.stack) == 0 {
		return stackEntry{}, false
	}
	if len(m.stack) <= m.low {
		m.low = len(m.stack) - 1
		m.journal = append(m.journal, m.stack[len(m.stack)-1].state)
	}
	e := m.stack[len(m.stack)-1]
	m.stack = m.stack[:len(m.stack)-1]
	return e, true
}

// stepNonTerminal performs the goto for a reduced token and pushes it.
func (m *LalrMachine) stepNonTerminal(tok *Token) bool {
	a, ok := m.find(tok.Symbol)
	if !ok || (a.Kind != ActionGoto && a.Kind != ActionShift) {
		return false
	}
	prev := m.State
	m.State = a.Target
	if a.Kind == ActionGoto {
		if m.trace != nil {
			m.tracef("LALR Goto: Lalr=%d", m.State)
		}
	} else {
		if m.trace != nil {
			m.tracef("LALR Shift: Lalr=%d", m.State)
		}
	}
	m.stack = append(m.stack, stackEntry{tok, prev})
	return true
}

// Feed processes one terminal token.
func (m *LalrMachine) Feed(input *Token) LalrOutcome {
	g := m.grammar
	m.startState = m.State
	m.low = len(m.stack)
	m.journal = m.journal[:0]
	for {
		a, ok := m.find(input.Symbol)
		if !ok {
			if m.trace != nil {
				m.tracef("LALR Syntax error: symbol %d not found in LALR table %d.", input.Symbol, m.State)
			}
			return LalrSyntaxError
		}
		switch a.Kind {
		case ActionAccept:
			if m.trace != nil {
				m.tracef("LALR Accept: Target=%d", a.Target)
			}
			return LalrAccept
		case ActionShift, ActionGoto:
			prev := m.State
			m.State = a.Target
			if a.Kind == ActionShift {
				if m.trace != nil {
					m.tracef("LALR Shift: Lalr=%d", m.State)
				}
			} else {
				if m.trace != nil {
					m.tracef("LALR Goto: Lalr=%d", m.State)
				}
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
			if m.trace != nil {
				m.tracef("LALR Reduce: Lalr=%d TargetRule=%s[%d] ==> %s", m.State, m.name(rule.Head), rule.Head, rule.Description)
			}
			if m.trim && len(rule.Symbols) == 1 && g.Symbols[rule.Symbols[0]].Kind == SymbolNonTerminal {
				if m.trace != nil {
					m.tracef("LALR TrimReduction.")
				}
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
			red := &Token{ReductionRule: a.Target, Symbol: rule.Head, Children: make([]*Token, n), Line: input.Line, Column: input.Column,
				Offset: input.Offset, EndLine: input.Line, EndColumn: input.Column, EndOffset: input.Offset}
			for i := n; i > 0; i-- {
				e, ok := m.pop()
				if !ok {
					return LalrSyntaxError
				}
				rs := rule.Symbols[i-1]
				if e.token.HasData {
					if m.trace != nil {
						m.tracef("  + Symbol=%s[%d] RuleSymbol=%s[%d] Value='%s' Lalr=%d", m.name(e.token.Symbol), e.token.Symbol, m.name(rs), rs, e.token.DataText(), e.state)
					}
				} else {
					if m.trace != nil {
						m.tracef("  + Symbol=%s[%d] RuleSymbol=%s[%d] Lalr=%d", m.name(e.token.Symbol), e.token.Symbol, m.name(rs), rs, e.state)
					}
				}
				red.Children[i-1] = e.token
				m.State = e.state
				if i == n {
					red.EndLine, red.EndColumn, red.EndOffset = e.token.EndLine, e.token.EndColumn, e.token.EndOffset
				}
				red.Line, red.Column, red.Offset = e.token.Line, e.token.Column, e.token.Offset
			}
			if m.trace != nil {
				m.tracef("Calling Lalr 1: Lalr=%d Symbol=%s[%d]", m.State, m.name(rule.Head), rule.Head)
			}
			if !m.stepNonTerminal(red) {
				return LalrSyntaxError
			}
			if m.trace != nil {
				m.tracef("Calling Lalr 2: Lalr=%d Symbol=%s[%d]", m.State, m.name(input.Symbol), input.Symbol)
			}
		default:
			return LalrSyntaxError
		}
	}
}
