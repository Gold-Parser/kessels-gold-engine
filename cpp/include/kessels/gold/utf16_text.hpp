// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
#pragma once

#include <cstddef>
#include <filesystem>
#include <memory>
#include <string>
#include <string_view>

namespace kessels::gold {

/// Immutable text made of UTF-16 code units. slice() is zero-copy.
class Utf16Text {
public:
    explicit Utf16Text(std::u16string units) : units_(std::move(units)) {}

    [[nodiscard]] static std::shared_ptr<const Utf16Text> from_string(std::u16string text);
    [[nodiscard]] static std::shared_ptr<const Utf16Text> from_utf8(std::string_view text);
    /// Reads a file; BOM sniffing: EF BB BF UTF-8, FF FE UTF-16LE, FE FF UTF-16BE, else UTF-8.
    /// @throws std::runtime_error when the file cannot be read.
    [[nodiscard]] static std::shared_ptr<const Utf16Text> from_file(const std::filesystem::path& path);
    [[nodiscard]] static std::shared_ptr<const Utf16Text> from_bytes(std::string_view bytes);

    [[nodiscard]] std::size_t length() const noexcept { return units_.size(); }
    [[nodiscard]] char16_t at(std::size_t index) const noexcept { return units_[index]; }
    [[nodiscard]] std::u16string_view view() const noexcept { return units_; }
    [[nodiscard]] std::u16string_view slice(std::size_t start, std::size_t count) const noexcept {
        return view().substr(start, count);
    }

private:
    std::u16string units_;
};

using TextPtr = std::shared_ptr<const Utf16Text>;

/// Transcoding helpers (no deprecated <codecvt>). Invalid input becomes U+FFFD.
[[nodiscard]] std::u16string utf8_to_utf16(std::string_view utf8);
[[nodiscard]] std::string utf16_to_utf8(std::u16string_view utf16);

}  // namespace kessels::gold
