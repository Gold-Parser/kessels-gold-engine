// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#pragma once

#include <string_view>

namespace kessels::gold {

/// Sink for the debug messages of the engine (replaces the Debug flag + fprintf).
class ParseTrace {
public:
    virtual ~ParseTrace() = default;
    /// Receives one finished line, without the trailing newline.
    virtual void write(std::u16string_view line) = 0;
};

/// Writes every line as UTF-8 to stdout.
class ConsoleTrace final : public ParseTrace {
public:
    void write(std::u16string_view line) override;
};

}  // namespace kessels::gold
