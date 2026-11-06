// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#include "kessels/gold/grammar.hpp"

#include <algorithm>

namespace kessels::gold {

namespace {
constexpr std::size_t linear_scan_limit = 11;
}

CharSet::CharSet(std::u16string chars) : chars_(std::move(chars)) {
    std::sort(chars_.begin(), chars_.end());  // GOLD emits sorted sets; make it an invariant.
}

bool CharSet::contains(char16_t ch) const noexcept {
    if (chars_.size() < linear_scan_limit) {
        return chars_.find(ch) != std::u16string::npos;
    }
    return std::binary_search(chars_.begin(), chars_.end(), ch);
}

}  // namespace kessels::gold
