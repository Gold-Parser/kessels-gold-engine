// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#pragma once

#include <string>
#include <string_view>

#include "kessels/gold/parse_trace.hpp"

namespace kessels::gold::detail {

/// Tiny UTF-16 line formatter for trace messages.
class LineBuilder {
public:
    LineBuilder& operator<<(std::u16string_view text) {
        line_.append(text);
        return *this;
    }
    LineBuilder& operator<<(const char16_t* text) { return *this << std::u16string_view(text); }
    LineBuilder& operator<<(long value) {
        const std::string digits = std::to_string(value);
        line_.append(digits.begin(), digits.end());
        return *this;
    }
    LineBuilder& operator<<(int value) { return *this << static_cast<long>(value); }
    [[nodiscard]] std::u16string_view view() const noexcept { return line_; }

private:
    std::u16string line_;
};

/// Formats and emits one trace line; does nothing when `trace` is null.
template <class... Parts>
void trace_line(ParseTrace* trace, const Parts&... parts) {
    if (trace == nullptr) return;
    LineBuilder builder;
    (builder << ... << parts);
    trace->write(builder.view());
}

}  // namespace kessels::gold::detail
