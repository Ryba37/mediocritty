#[cfg(target_os = "macos")]
mod coretext;
#[cfg(target_os = "macos")]
pub use coretext::Font;

mod atlas;
mod boxdraw;
mod cache;

pub use atlas::Atlas;
pub use cache::{FontCache, Glyph};

pub type GlyphId = u16;

#[derive(Clone, Copy)]
pub struct Metrics {
    pub cell_width: u32,
    pub cell_height: u32,
    pub ascent: f32,
    // whole pixels. every underline style hangs off the bottom of the cell,
    // so the font's own underline position isn't needed
    pub underline_thickness: f32,
    // distance from the base line up to center of strikeout line
    pub strikeout_position: f32,
}

pub struct Bitmap {
    pub data: Vec<u8>,
    pub width: usize,
    pub height: usize,
    pub stride: usize,
    pub bpp: usize,
}
