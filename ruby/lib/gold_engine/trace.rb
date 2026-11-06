# frozen_string_literal: true

# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
module GoldEngine
  # Optional trace sink. Any object responding to #write(line) can be used;
  # it receives one finished line (without newline) per call.
  class ConsoleTrace
    def initialize(io = $stdout)
      @io = io
    end

    def write(line)
      @io.write("#{line}\n")
    end
  end
end
