package o2

// Screen is all the client has the chip show on the field.
type Screen struct {
	Pic             Picture
	Sky, Dirt, Deep uint8 // the background; the ground and its characters; below Pic's hollows
	Sprites         [NSprites]Sprite
	Words           [WordRows][WordCols]Letter
	Over            bool // the ground's characters over the tanks (one that falls may pass behind them)
	Spill           bool // the sprites' one line past the field (the foreground goes off in the middle of it)
}

// The sprites, the front one first.
const (
	SpBarrel = iota
	SpShell
	SpShell2
	SpBoom
	NSprites
)

// The words are two rows of sixteen letters under the field: the four quads
// again.
const (
	WordCols = 16
	WordRows = 2
	WordLeft = 16 // the field's column of the first letter
)

// WordTop is the field's row of each.
var WordTop = [WordRows]int{164, 194}

// Letter is a glyph and its colour.
type Letter struct{ Glyph, Ink uint8 }

// NewScreen is one with no words.
func NewScreen() *Screen {
	scr := &Screen{Dirt: Green}
	for row := range scr.Words {
		for col := range scr.Words[row] {
			scr.Words[row][col] = Letter{GBlank, White}
		}
	}
	return scr
}

// Text writes str from a column on, cut at the row's end.
func (scr *Screen) Text(row, col int, ink uint8, str string) {
	for num := 0; num < len(str) && col+num < WordCols; num++ {
		scr.Words[row][col+num] = Letter{Code(str[num]), ink}
	}
}

// Sprite is eight rows of eight dots, a dot a pixel by two lines, or with Big
// twice that each way.
type Sprite struct {
	On   bool
	X, Y int
	Big  bool
	Ink  uint8
	Bits [8]uint8 // a row's dots, the left one the low bit
}

func (thing Sprite) draw(pix []uint8, end int) {
	if !thing.On {
		return
	}
	step := 1
	if thing.Big {
		step = 2
	}
	for line := 0; line < 16*step; line++ {
		for col := 0; col < 8*step; col++ {
			x, y := thing.X+col+SeenLeft, thing.Y+line+SeenTop
			if thing.Bits[line/(2*step)]>>(col/step)&1 != 0 && x >= 0 && x < SeenW && y >= 0 && y < SeenTop+end {
				pix[y*SeenW+x] = thing.Ink // (from the field's end on the foreground is off)
			}
		}
	}
}

// DeepRow is where the ground turns to its deep colour: under every hollow
// and every character, far enough from a load; PicH if there is no such row.
func (pic *Picture) DeepRow() int {
	ground := pic.Ground()
	row := PicH
	for row > 0 {
		for col := 0; col < Cols; col++ {
			if ground[(row-1)*PicW+col*ColW] == 0 {
				goto found
			}
		}
		row--
	}
found:
	row += 2
	for _, ch := range pic.fills() {
		row = max(row, ch.Y+ch.Lines())
	}
	row = max(row, pic.Loads[len(pic.Loads)-1].Row+AfterLoad, 4)
	if row > PicH-AfterInk {
		return PicH
	}
	return row
}

func (pic *Picture) fills() []Char {
	out := append([]Char(nil), pic.Singles...)
	for _, qd := range pic.Quads {
		for _, ch := range qd.At {
			if ch.Glyph != GBlank {
				out = append(out, ch)
			}
		}
	}
	return out
}

// What of the screen a television shows, of the field's columns and rows.
const (
	SeenLeft = 12
	SeenW    = PicW + 2*SeenLeft
	SeenTop  = 12
	SeenH    = 230
)

// Pixels is the whole screen, SeenW by SeenH, a palette index a pixel.
func (scr *Screen) Pixels() []uint8 {
	out := make([]uint8, SeenW*SeenH)
	for at := range out {
		out[at] = scr.Sky
	}
	ground, deep := scr.Pic.Ground(), scr.Pic.DeepRow()
	inner := make([]uint8, PicW*PicH)
	for at, lit := range ground {
		inner[at] = scr.Sky
		if lit != 0 {
			inner[at] = scr.Dirt
			if at/PicW >= deep {
				inner[at] = scr.Deep
			}
		}
	}
	for turn := range 2 {
		if (turn == 0) != scr.Over {
			for _, ch := range scr.Pic.fills() {
				ch.Draw(inner, scr.Dirt)
			}
			continue
		}
		for _, ch := range scr.Pic.Tanks {
			ch.Draw(inner, ch.Ink)
		}
	}
	for row := 0; row < PicH; row++ {
		copy(out[(row+SeenTop)*SeenW+SeenLeft:], inner[row*PicW:(row+1)*PicW])
	}
	for row := PicH; row < PicH+BaseH; row++ {
		for col := 0; col < PicW; col++ {
			out[(row+SeenTop)*SeenW+SeenLeft+col] = scr.Deep
		}
	}
	end := PicH
	if scr.Spill {
		end++
	}
	for num := NSprites - 1; num >= 0; num-- {
		scr.Sprites[num].draw(out, end)
	}
	for row, letters := range scr.Words {
		for col, letter := range letters {
			bits := Glyph(letter.Glyph)
			for line := 0; line < 14; line++ {
				for dot := 0; dot < 8; dot++ {
					if bits[line/2]>>(7-dot)&1 != 0 {
						out[(WordTop[row]+line+SeenTop)*SeenW+SeenLeft+WordLeft+8*col+dot] = letter.Ink
					}
				}
			}
		}
	}
	return out
}
