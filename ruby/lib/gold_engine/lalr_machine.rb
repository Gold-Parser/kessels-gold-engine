# frozen_string_literal: true

# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
module GoldEngine
  # LALR state machine (ParseToken of the C engine, made iterative).
  # #feed returns :shift, :goto, :accept or :syntax_error.
  class LalrMachine
    attr_reader :state

    def initialize(tables, trim_reductions: false, trace: nil)
      tables = FlatTables.new(tables) unless tables.is_a?(FlatTables)
      @tables = tables
      @grammar = grammar = tables.grammar
      @trim = trim_reductions
      @trace = trace
      @state = grammar.initial_lalr_state
      @stack = [] # pairs [token, state before shift]
      # Journal for exact error reporting: while one token is fed, every pop below the stack height that
      # existed when #feed started is remembered (@low = lowest height reached).
      @start_state = @state
      @low = 0
      @journal = []
    end

    # LALR state stack (bottom to top, ending with the current state) as it was when the last #feed started,
    # i.e. before that token triggered any reductions.
    def error_stack
      (@stack.first(@low).map(&:last) + @journal.reverse + [@start_state]).freeze
    end

    # Dry run: would terminal +symbol+ be accepted from this state stack? Works on a copy of +states+
    # (bottom to top); only states are needed, no tokens.
    def self.accepts?(grammar, states, symbol)
      stack = states.dup
      10_000.times do
        action = find_action(grammar, stack.last, symbol)
        return false if action.nil?
        return true unless action.kind == ActionKind::REDUCE

        rule = grammar.rules[action.target]
        count = rule.symbols.size
        return false if stack.size <= count

        stack.pop(count)
        goto = find_action(grammar, stack.last, rule.head)
        return false if goto.nil? || ![ActionKind::SHIFT, ActionKind::GOTO].include?(goto.kind)

        stack << goto.target
      end
      false
    end

    def self.find_action(grammar, state, symbol)
      grammar.lalr_states[state].actions.find { |a| a.entry == symbol }
    end

    # Number of entries on the parse stack.
    def height
      @stack.size
    end

    # Dry run: would terminal +symbol+ be accepted if the stack were cut to +height+ entries? (Reductions are
    # followed on a virtual stack; nothing is changed.)
    def accepts_at?(height, symbol)
      stack = @stack
      count_now = stack.size
      rules = @grammar.rules
      base = height
      extra = []
      10_000.times do
        top = extra.empty? ? (base < count_now ? stack[base][1] : @state) : extra.last
        cell = @tables.lalr_cell(top, symbol)
        return false if cell.zero?
        return true if (cell & 7) != ActionKind::REDUCE # shift or accept

        rule = rules[cell >> 3]
        pops = rule.symbols.size
        while pops.positive? && !extra.empty?
          extra.pop
          pops -= 1
        end
        return false if pops > base

        base -= pops
        top = extra.empty? ? (base < count_now ? stack[base][1] : @state) : extra.last
        goto = @tables.lalr_cell(top, rule.head)
        return false if goto.zero? || ![ActionKind::SHIFT, ActionKind::GOTO].include?(goto & 7)

        extra << (goto >> 3)
      end
      false
    end

    # Pops the parse stack down to +height+ entries (the discarded tokens are dropped).
    def truncate(height)
      return unless height < @stack.size

      @state = @stack[height][1]
      @stack.slice!(height..)
    end

    def top_token
      @stack.last&.first
    end

    def feed(token)
      @start_state = @state
      @low = @stack.size
      @journal.clear unless @journal.empty?
      loop do
        cell = @tables.lalr_cell(@state, token.symbol)
        if cell.zero?
          @trace&.write("LALR Syntax error: symbol #{token.symbol} not found in LALR table #{@state}.")
          return :syntax_error
        end
        kind = cell & 7
        target = cell >> 3
        case kind
        when ActionKind::ACCEPT
          @trace&.write("LALR Accept: Target=#{target}")
          return :accept
        when ActionKind::SHIFT, ActionKind::GOTO
          advance(token, target, kind == ActionKind::SHIFT)
          return kind == ActionKind::SHIFT ? :shift : :goto
        else
          return :syntax_error unless reduce(target, token)
        end
      end
    end

    private

    def advance(token, target, shift)
      previous = @state
      @state = target
      @trace&.write("LALR #{shift ? 'Shift' : 'Goto'}: Lalr=#{@state}") if @trace
      @stack << [token, previous]
    end

    def step_non_terminal(token)
      cell = @tables.lalr_cell(@state, token.symbol)
      kind = cell & 7
      return false unless kind == ActionKind::SHIFT || kind == ActionKind::GOTO

      advance(token, cell >> 3, kind == ActionKind::SHIFT)
      true
    end

    # Remembers the state of the entry about to be popped when it lies below the lowest height reached so far.
    def journal_pop
      return if @stack.size > @low

      @low = @stack.size - 1
      @journal << @stack.last[1]
    end

    def label(symbol)
      "#{@grammar.symbols[symbol].name}[#{symbol}]"
    end

    def reduce(rule_index, lookahead)
      rule = @grammar.rules[rule_index]
      @trace&.write("LALR Reduce: Lalr=#{@state} TargetRule=#{label(rule.head)} ==> #{rule.description}") if @trace

      count = rule.symbols.size
      if @trim && count == 1 && @grammar.symbols[rule.symbols[0]].kind == SymbolKind::NON_TERMINAL
        @trace&.write('LALR TrimReduction.')
        return false if @stack.empty?

        journal_pop
        top, top_state = @stack.pop
        @state = top_state
        top.symbol = rule.head
        return step_non_terminal(top)
      end

      return false if @stack.size < count

      reduction = Token.new(reduction_rule: rule_index, symbol: rule.head, data: nil,
                            line: lookahead.line, column: lookahead.column,
                            children: Array.new(count), offset: lookahead.offset, end_line: lookahead.line,
                            end_column: lookahead.column, end_offset: lookahead.offset)
      count.downto(1) do |i|
        journal_pop
        popped, popped_state = @stack.pop
        trace_pop(popped, rule.symbols[i - 1], popped_state) if @trace
        reduction.children[i - 1] = popped
        @state = popped_state
        if i == count
          reduction.end_line = popped.end_line
          reduction.end_column = popped.end_column
          reduction.end_offset = popped.end_offset
        end
        reduction.line = popped.line
        reduction.column = popped.column
        reduction.offset = popped.offset
      end

      @trace&.write("Calling Lalr 1: Lalr=#{@state} Symbol=#{label(rule.head)}") if @trace
      return false unless step_non_terminal(reduction)

      @trace&.write("Calling Lalr 2: Lalr=#{@state} Symbol=#{label(lookahead.symbol)}") if @trace
      true
    end

    def trace_pop(popped, rule_symbol, popped_state)
      value = popped.data ? " Value='#{popped.data_text}'" : ''
      @trace.write("  + Symbol=#{label(popped.symbol)} RuleSymbol=#{label(rule_symbol)}#{value} Lalr=#{popped_state}")
    end
  end
end
