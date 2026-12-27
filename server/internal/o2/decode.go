package o2

// Memory is the client's tables as its memory has them, each from its first
// byte on: the inverse of Tables, for the rigs.
type Memory struct {
	Bands   []uint8 // the field's NPic changes, then the three that are always there
	Loads   []uint8
	Begin   int     // the first change's place in Bands
	First   []uint8 // the counter's first load, row 0's colours and columns
	Singles []uint8
	Quads   []uint8
	Words   []uint8
	Sprites []uint8
	Shapes  [NSprites][8]uint8
	LoadsAt int  // the low byte of Loads
	Shown   bool // the display is on: there is a picture
	PAL     bool
}

func colors(reg uint8) (back, grid uint8) {
	flip := func(ink uint8) uint8 { return ink&1<<2 | ink&2 | ink>>2&1 }
	return flip(reg >> 3 & 7), flip(reg&7) | reg>>6&1<<3
}

func charAt(y, x, point, ctl uint8) Char {
	place := (int(ctl&1)<<8 | int(point)) + int(y)/2&511
	return Char{X: int(x) - PicX, Y: int(y) - PicLine, Glyph: uint8(place >> 3 & 63), From: uint8(place & 7), Ink: 8 | ctl>>1&7}
}

func quadAt(raw []uint8) (at [4]Char) {
	for num := range at {
		at[num] = charAt(raw[0], raw[1]+uint8(16*num), raw[2+2*num], raw[3+2*num])
	}
	return
}

// Screen is what the chip makes of the tables.
func (mem *Memory) Screen() *Screen {
	scr := NewScreen()
	columns := func(raw []uint8) (load Load) {
		for num := range load.Cols {
			load.Cols[num] = raw[num] & (1<<Rows - 1)
		}
		return
	}
	scr.Sky, scr.Dirt = colors(mem.First[1])
	_, scr.Deep = colors(mem.Bands[4*NPic+1])
	if !mem.Shown {
		scr.Pic.Loads = []Load{{}}
		scr.Deep = scr.Sky
	} else {
		scr.Pic.Loads = []Load{columns(mem.First[2:])}
		line := 257 - int(mem.First[0])
		if mem.PAL {
			line--
		}
		for at := mem.Begin; at < 4*NPic; at += 4 {
			if band := mem.Bands[at : at+4]; band[2] != 0 && band[3] != 0 {
				load := columns(mem.Loads[int(band[3])-mem.LoadsAt:])
				load.Row = line - PicLine
				scr.Pic.Loads = append(scr.Pic.Loads, load)
			}
			line += 256 - int(mem.Bands[at])
		}
	}
	if !mem.Shown { // (the words' interrupts turn it on for themselves)
		mem.Singles, mem.Quads = nil, nil
		mem.Sprites = []uint8{sprOff, 0, 0, sprOff, 0, 0, sprOff, 0, 0, sprOff, 0, 0}
	}
	dirt := func(ch Char) bool {
		return ch.Ink == scr.Dirt && (ch.Glyph == GBlock || ch.Glyph == GRise || ch.Glyph == GFall)
	}
	for at := 0; at+4 <= len(mem.Singles); at += 4 {
		ch := charAt(mem.Singles[at], mem.Singles[at+1], mem.Singles[at+2], mem.Singles[at+3])
		if ch.Glyph == GBlank {
			continue
		}
		if dirt(ch) {
			scr.Pic.Singles = append(scr.Pic.Singles, ch)
		} else {
			scr.Pic.Tanks = append(scr.Pic.Tanks, ch)
		}
	}
	for at := 0; at+10 <= len(mem.Quads); at += 10 {
		scr.Pic.Quads = append(scr.Pic.Quads, Quad{At: quadAt(mem.Quads[at:])})
	}
	for num := 0; num < 8; num++ {
		row, col := num/4, [4]int{0, 1, 8, 9}[num%4]
		for idx, ch := range quadAt(mem.Words[10*num:]) {
			scr.Words[row][col+2*idx] = Letter{ch.Glyph, ch.Ink}
		}
	}
	for num := range scr.Sprites {
		raw := mem.Sprites[3*num : 3*num+3]
		scr.Sprites[num] = Sprite{On: raw[0] != sprOff, X: int(raw[1]) - PicX, Y: int(raw[0]) - PicLine,
			Big: raw[2]&4 != 0, Ink: 8 | raw[2]>>3&7, Bits: mem.Shapes[num]}
	}
	return scr
}

// TextPixels is a text screen as Pixels has them: rows of 16 letters, the
// first at line 24 of the television's, 32 lines apart.
func TextPixels(rows [][WordCols]Letter) []uint8 {
	out := make([]uint8, SeenW*SeenH)
	for row, letters := range rows {
		for col, letter := range letters {
			bits := Glyph(letter.Glyph)
			for line := 0; line < 14; line++ {
				for dot := 0; dot < 8; dot++ {
					if at := 32*(row+1) - 8 - PicLine + line + SeenTop; bits[line/2]>>(7-dot)&1 != 0 && at < SeenH {
						out[at*SeenW+SeenLeft+WordLeft+8*col+dot] = letter.Ink
					}
				}
			}
		}
	}
	return out
}
