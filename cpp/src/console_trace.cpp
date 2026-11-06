// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#include <cstdio>

#include "kessels/gold/parse_trace.hpp"
#include "kessels/gold/utf16_text.hpp"

namespace kessels::gold {

void ConsoleTrace::write(std::u16string_view line) {
    const std::string utf8 = utf16_to_utf8(line);
    std::fwrite(utf8.data(), 1, utf8.size(), stdout);
    std::fputc('\n', stdout);
}

}  // namespace kessels::gold
