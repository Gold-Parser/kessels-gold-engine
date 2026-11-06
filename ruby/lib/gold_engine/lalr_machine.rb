# frozen_string_literal: true

# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
module GoldEngine
  # LALR state machine (ParseToken of the C engine, made iterative).
  # #feed returns :shift, :goto, :accept or :syntax_error.
  class LalrMachine
    attr_reader :state

    def initialize(grammar, trim_reductions: false, trace: nil)
      @grammar = grammar
      @trim = trim_reductions
      @trace = trace
      @state = grammar.initial_lalr_state
      @stack = [] # pairs [token, state before shift]
    end

    def top_token
      @stack.last&.first
    end

    def feed(token)
      loop do
        action = find_action(token.symbol)
        if action.nil?
          @trace&.write("LALR Syntax error: symbol #{token.symbol} not found in LALR table #{@state}.")
          return :syntax_error
        end
        case action.kind
        when ActionKind::ACCEPT
          @trace&.write("LALR Accept: Target=#{action.target}")
          return :accept
        when ActionKind::SHIFT, ActionKind::GOTO
          advance(token, action)
          return action.kind == ActionKind::SHIFT ? :shift : :goto
        else
          return :syntax_error unless reduce(action.target, token)
        end
      end
    end

    private

    def find_action(symbol)
      @grammar.lalr_states[@state].actions.each { |a| return a if a.entry == symbol }
      nil
    end

    def advance(token, action)
      previous = @state
      @state = action.target
      @trace&.write("LALR #{action.kind == ActionKind::SHIFT ? 'Shift' : 'Goto'}: Lalr=#{@state}")
      @stack << [token, previous]
    end

    def step_non_terminal(token)
      action = find_action(token.symbol)
      return false unless action && [ActionKind::SHIFT, ActionKind::GOTO].include?(action.kind)

      advance(token, action)
      true
    end

    def label(symbol)
      "#{@grammar.symbols[symbol].name}[#{symbol}]"
    end

    def reduce(rule_index, lookahead)
      rule = @grammar.rules[rule_index]
      @trace&.write("LALR Reduce: Lalr=#{@state} TargetRule=#{label(rule.head)} ==> #{rule.description}")

      count = rule.symbols.size
      if @trim && count == 1 && @grammar.symbols[rule.symbols[0]].kind == SymbolKind::NON_TERMINAL
        @trace&.write('LALR TrimReduction.')
        return false if @stack.empty?

        top, top_state = @stack.pop
        @state = top_state
        top.symbol = rule.head
        return step_non_terminal(top)
      end

      return false if @stack.size < count

      reduction = Token.new(reduction_rule: rule_index, symbol: rule.head, data: nil,
                            line: lookahead.line, column: lookahead.column,
                            children: Array.new(count))
      count.downto(1) do |i|
        popped, popped_state = @stack.pop
        trace_pop(popped, rule.symbols[i - 1], popped_state) if @trace
        reduction.children[i - 1] = popped
        @state = popped_state
        reduction.line = popped.line
        reduction.column = popped.column
      end

      @trace&.write("Calling Lalr 1: Lalr=#{@state} Symbol=#{label(rule.head)}")
      return false unless step_non_terminal(reduction)

      @trace&.write("Calling Lalr 2: Lalr=#{@state} Symbol=#{label(lookahead.symbol)}")
      true
    end

    def trace_pop(popped, rule_symbol, popped_state)
      value = popped.data ? " Value='#{popped.data_text}'" : ''
      @trace.write("  + Symbol=#{label(popped.symbol)} RuleSymbol=#{label(rule_symbol)}#{value} Lalr=#{popped_state}")
    end
  end
end
