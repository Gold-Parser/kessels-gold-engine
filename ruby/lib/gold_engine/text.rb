# frozen_string_literal: true

# Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
module GoldEngine
  # Zero-copy view of a range of UTF-16 code units of a Utf16Text.
  # Ruby has no native slice type, so this tiny object plays that role.
  class Utf16Slice
    include Comparable
    include Enumerable

    attr_reader :text, :offset, :length

    def initialize(text, offset, length)
      @text = text
      @offset = offset
      @length = length
    end

    def [](index)
      @text.at(@offset + index)
    end

    # Yields every UTF-16 code unit of the view without copying (Enumerable).
    # Added for the GOLD templates (readable_string walks the code units of a token).
    def each
      return enum_for(:each) { @length } unless block_given?

      @length.times { |index| yield self[index] }
      self
    end

    # Materialises the slice as a UTF-8 String (allocates).
    def to_s
      units = @text.units[@offset, @length]
      units.pack('v*').force_encoding(Encoding::UTF_16LE)
           .encode(Encoding::UTF_8, invalid: :replace)
    end

    def <=>(other)
      other.is_a?(Utf16Slice) ? to_s <=> other.to_s : nil
    end

    def inspect
      "#<GoldEngine::Utf16Slice #{to_s.inspect}>"
    end
  end

  # Immutable array of UTF-16 code units, readable from strings and files.
  class Utf16Text
    attr_reader :units

    def self.from_string(string)
      new(string.encode(Encoding::UTF_16LE).unpack('v*'))
    end

    # BOM sniffing: UTF-8 / UTF-16LE / UTF-16BE, default UTF-8.
    def self.from_file(path)
      data = File.binread(path)
      if data.start_with?("\xEF\xBB\xBF".b)
        from_string(data.byteslice(3..).force_encoding(Encoding::UTF_8))
      elsif data.start_with?("\xFF\xFE".b)
        new(data.byteslice(2..).unpack('v*'))
      elsif data.start_with?("\xFE\xFF".b)
        new(data.byteslice(2..).unpack('n*'))
      else
        from_string(data.force_encoding(Encoding::UTF_8))
      end
    end

    def initialize(units)
      @units = units.freeze
    end

    def length
      @units.size
    end

    def at(index)
      @units[index]
    end

    # Zero-copy slice.
    def slice(start, length)
      Utf16Slice.new(self, start, length)
    end
  end
end
