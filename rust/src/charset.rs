//! Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.

/// Sorted set of UTF-16 code units (the C `FindChar()` helper).
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct CharSet {
    units: Vec<u16>,
}

/// Sets shorter than this are scanned linearly, larger ones binary searched.
const LINEAR_SCAN_LIMIT: usize = 11;

impl CharSet {
    /// Builds a set from arbitrary code units (sorted and de-duplicated).
    pub fn from_units(mut units: Vec<u16>) -> Self {
        units.sort_unstable();
        units.dedup();
        Self { units }
    }

    /// Builds a set from the UTF-16 code units of `chars`.
    pub fn of(chars: &str) -> Self {
        Self::from_units(chars.encode_utf16().collect())
    }

    pub fn len(&self) -> usize {
        self.units.len()
    }

    pub fn is_empty(&self) -> bool {
        self.units.is_empty()
    }

    /// Returns `true` when `unit` is a member of the set.
    #[inline]
    pub fn contains(&self, unit: u16) -> bool {
        if self.units.len() < LINEAR_SCAN_LIMIT {
            self.units.contains(&unit)
        } else {
            self.units.binary_search(&unit).is_ok()
        }
    }
}
