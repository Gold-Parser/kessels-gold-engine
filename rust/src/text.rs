//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

use std::io;
use std::path::Path;

/// Immutable UTF-16 input text. Tokens borrow slices of it (zero-copy).
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Utf16Text {
    units: Vec<u16>,
}

impl Utf16Text {
    /// Wraps already encoded UTF-16 code units.
    pub fn from_units(units: Vec<u16>) -> Self {
        Self { units }
    }

    /// Encodes a Rust string as UTF-16.
    #[allow(clippy::should_implement_trait)]
    pub fn from_str(text: &str) -> Self {
        Self::from_units(text.encode_utf16().collect())
    }

    /// Decodes raw file bytes: `EF BB BF` UTF-8, `FF FE` UTF-16LE, `FE FF`
    /// UTF-16BE; without a BOM the bytes are read as UTF-8.
    pub fn from_bytes(bytes: &[u8]) -> io::Result<Self> {
        match bytes {
            [0xEF, 0xBB, 0xBF, rest @ ..] => Self::from_utf8(rest),
            [0xFF, 0xFE, rest @ ..] => Self::from_utf16_bytes(rest, u16::from_le_bytes),
            [0xFE, 0xFF, rest @ ..] => Self::from_utf16_bytes(rest, u16::from_be_bytes),
            _ => Self::from_utf8(bytes),
        }
    }

    /// Reads a whole file (see [`Utf16Text::from_bytes`] for the encodings).
    pub fn from_file(path: impl AsRef<Path>) -> io::Result<Self> {
        Self::from_bytes(&std::fs::read(path)?)
    }

    fn from_utf8(bytes: &[u8]) -> io::Result<Self> {
        let text = std::str::from_utf8(bytes)
            .map_err(|e| io::Error::new(io::ErrorKind::InvalidData, e))?;
        Ok(Self::from_str(text))
    }

    fn from_utf16_bytes(bytes: &[u8], decode: fn([u8; 2]) -> u16) -> io::Result<Self> {
        if bytes.len() % 2 != 0 {
            return Err(io::Error::new(
                io::ErrorKind::InvalidData,
                "odd number of bytes in UTF-16 data",
            ));
        }
        let units = bytes
            .chunks_exact(2)
            .map(|c| decode([c[0], c[1]]))
            .collect();
        Ok(Self::from_units(units))
    }

    /// Number of UTF-16 code units.
    pub fn len(&self) -> usize {
        self.units.len()
    }

    pub fn is_empty(&self) -> bool {
        self.units.is_empty()
    }

    /// The code unit at `index`, if any.
    pub fn at(&self, index: usize) -> Option<u16> {
        self.units.get(index).copied()
    }

    /// Zero-copy view of `length` code units starting at `start`.
    pub fn slice(&self, start: usize, length: usize) -> &[u16] {
        &self.units[start..start + length]
    }

    /// All code units.
    pub fn units(&self) -> &[u16] {
        &self.units
    }
}
