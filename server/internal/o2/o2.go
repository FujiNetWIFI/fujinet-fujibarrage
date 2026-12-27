// Package o2 is the Magnavox Odyssey 2's screen (the Philips Videopac's) as
// FujiBarrage's client makes it. The console's video chip, the Intel 8244,
// has no bitmap and no characters of the program's own. What it has:
//
//   - a background, one of eight dim colours, and a grid in one of sixteen;
//   - the grid, ten columns by eight rows: filled, a cell is 16 pixels by 24
//     lines. It can be loaded again on the way down the screen, but a load
//     leaves four lines with no grid in them;
//   - twelve characters and four rows of four (quads) out of a font in ROM,
//     each eight pixels wide in one of eight bright colours; two may not
//     overlap;
//   - four sprites of 8 by 8 (the client's own shapes): what moves.
//
// The field is the grid with characters filling what its cells miss; the
// tanks are characters too (glyph 62 is one, as good as drawn).
package o2

const (
	PicW  = 160
	PicH  = 144
	Par   = 109
	Cols  = 10
	ColW  = 16
	GridH = 24 // lines a row of the grid
	Rows  = PicH / GridH

	MaxSingles = 12
	MaxQuads   = 4
	MaxLoads   = 4  // loads of the grid, the first (row 0) among them
	Seam       = 4  // lines a load shows no grid in
	BaseH      = 18 // lines of solid ground under the picture: the grid's next row
	AfterLoad  = 8  // lines from a load to the next change, or the picture's end
)

// Palette indices, the 8244's order as MAME has it: the background is 0-7;
// the characters and the sprites 8-15; the grid either.
const (
	Black = iota
	DimRed
	DimGreen
	Khaki
	DimBlue
	DimViolet
	DimCyan
	Silver
	Grey
	Red
	Green
	Tan
	Blue
	Violet
	Cyan
	White
)

// Palette is the colours as MAME has them, calibrated to a real Videopac.
var Palette = [16]uint32{
	0x000000, 0x790000, 0x006D07, 0x77670B, 0x1A37BE, 0x94309F, 0x2AAABE, 0xCECECE,
	0x676767, 0xC75151, 0x56C469, 0xC6B86A, 0x5C80F6, 0xDC84E8, 0x77E6EB, 0xFFFFFF,
}

// Load is the grid's ten columns from a line of the picture down: a bit a
// grid row, the top one's lowest.
type Load struct {
	Row  int
	Cols [Cols]uint8
}

// Char is a character: its glyph from row From down (a glyph's row is two
// lines).
type Char struct {
	X, Y        int
	Glyph, From uint8
	Ink         uint8
}

func (ch Char) Lines() int { return 2 * (7 - int(ch.From)) }

// Quad is four characters on one line, 16 pixels apart, all from one From.
type Quad struct{ At [4]Char }

// Picture is a field as the chip shows it. The dirt's characters are Quads
// and Singles; Tanks are more singles.
type Picture struct {
	Loads   []Load
	Quads   []Quad
	Singles []Char
	Tanks   []Char
}

// Ground says where the grid is lit, a byte a pixel.
func (pic *Picture) Ground() []uint8 {
	out := make([]uint8, PicW*PicH)
	for num, load := range pic.Loads {
		end, top := PicH, load.Row
		if num+1 < len(pic.Loads) {
			end = pic.Loads[num+1].Row
		}
		if num > 0 {
			top += Seam
		}
		for row := top; row < end; row++ {
			for col := 0; col < PicW; col++ {
				out[row*PicW+col] = load.Cols[col/ColW] >> (row / GridH) & 1
			}
		}
	}
	return out
}

// Draw puts a character's dots on a picture as ink.
func (ch Char) Draw(pix []uint8, ink uint8) {
	bits := Glyph(ch.Glyph)
	for line := 0; line < ch.Lines(); line++ {
		row := ch.Y + line
		if row < 0 || row >= PicH {
			continue
		}
		for col := 0; col < 8; col++ {
			if x := ch.X + col; bits[int(ch.From)+line/2]>>(7-col)&1 != 0 && x >= 0 && x < PicW {
				pix[row*PicW+x] = ink
			}
		}
	}
}

// Dirt says where the picture shows dirt, a byte a pixel.
func (pic *Picture) Dirt() []uint8 {
	out := pic.Ground()
	for _, qd := range pic.Quads {
		for _, ch := range qd.At {
			ch.Draw(out, 1)
		}
	}
	for _, ch := range pic.Singles {
		ch.Draw(out, 1)
	}
	return out
}
