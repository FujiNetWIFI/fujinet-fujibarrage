package o2

// Tables is what the client keeps of a screen (src/o2, the cartridge's fixed
// half): bytes its interrupts write into the chip as they are.
type Tables struct {
	First   []uint8 // BAND0, GRID0: the counter's first load, row 0's colours and columns
	Bands   []uint8 // BANDS: 4 bytes a change on the way down (band.inc)
	Used    int     // ...of the field's, how many
	Loads   []uint8
	Singles []uint8
	Quads   []uint8
	Words   []uint8
	Sprites []uint8 // SPRTAB
	Shapes  []uint8
}

const (
	PicLine  = 24 // the screen's line of the field's row 0
	PicX     = 8  // the X register of an object at column 0
	NPic     = 4  // the field's changes: three loads, the depth
	AfterInk = 4  // lines from a change of colours to the next change
	endLine  = PicLine + PicH
	baseLine = endLine + BaseH
	rowLine  = PicLine + 164 + 14
	sprOff   = 0xF8
)

// ColorReg is the colour register: it has the three guns the other way round.
func ColorReg(back, grid uint8) uint8 {
	flip := func(ink uint8) uint8 { return ink&1<<2 | ink&2 | ink>>2&1 }
	return flip(back)<<3 | flip(grid) | grid>>3<<6
}

// Regs is a character's Y, X, pointer and control byte. The chip adds half of
// Y to the pointer.
func (ch Char) Regs() [4]uint8 {
	line := ch.Y + PicLine
	point := int(ch.Glyph)*8 + int(ch.From) - line/2
	return [4]uint8{uint8(line), uint8(ch.X + PicX), uint8(point), uint8(point>>8&1) | ch.Ink&7<<1}
}

func quadRegs(at [4]Char) (out []uint8) {
	out = append(out, uint8(at[0].Y+PicLine), uint8(at[0].X+PicX))
	for _, ch := range at {
		ch.Y = at[0].Y
		regs := ch.Regs()
		out = append(out, regs[2], regs[3])
	}
	return
}

// Regs is a sprite's Y, X and attribute.
func (thing Sprite) Regs() [3]uint8 {
	if !thing.On {
		return [3]uint8{sprOff, 0, 0}
	}
	attr := thing.Ink & 7 << 3
	if thing.Big {
		attr |= 4
	}
	return [3]uint8{uint8(thing.Y + PicLine), uint8(thing.X + PicX), attr}
}

// Tables is the screen as the client keeps it; loads is the low byte of
// LOADS; pal: a PAL console's counter is a line ahead.
func (scr *Screen) Tables(loads int, pal bool) *Tables {
	tab := &Tables{}
	dirt, deep, hide := ColorReg(scr.Sky, scr.Dirt), ColorReg(scr.Sky, scr.Deep), ColorReg(scr.Sky, scr.Sky)
	lines := []int{}
	for _, load := range scr.Pic.Loads[1:] {
		lines = append(lines, PicLine+load.Row)
	}
	if row := scr.Pic.DeepRow(); row < PicH {
		lines = append(lines, PicLine+row)
	}
	lines = append(lines, endLine)
	first := 1 - lines[0]
	if pal {
		first--
	}
	cols := func(load Load) (out []uint8) {
		for _, bits := range load.Cols {
			out = append(out, bits|1<<Rows) // (and the solid ground's row)
		}
		return
	}
	tab.Used = len(lines) - 1
	tab.First = append([]uint8{uint8(first), dirt}, cols(scr.Pic.Loads[0])...)
	tab.Bands = make([]uint8, 4*(NPic-tab.Used))
	for num := 0; num < tab.Used; num++ {
		arm := uint8(lines[num] - lines[num+1])
		if num+1 < len(scr.Pic.Loads) {
			tab.Bands = append(tab.Bands, arm, hide, dirt, uint8(loads+len(tab.Loads)))
			tab.Loads = append(tab.Loads, cols(scr.Pic.Loads[num+1])...)
		} else {
			tab.Bands = append(tab.Bands, arm, deep, 0, 0)
		}
	}
	tab.Loads = append(tab.Loads, make([]uint8, Cols*(MaxLoads-1)-len(tab.Loads))...)
	under := endLine - baseLine
	row := baseLine - rowLine
	tab.Bands = append(tab.Bands, uint8(under), deep, 1, 0, uint8(row), hide, 0, 0, 0, hide, 2, 0)

	ones := append([]Char(nil), scr.Pic.Tanks...)
	for _, ch := range scr.Pic.Singles {
		ch.Ink = scr.Dirt
		ones = append(ones, ch)
	}
	for len(ones) < MaxSingles {
		ones = append(ones, Char{Glyph: GBlank})
	}
	for _, ch := range ones {
		regs := ch.Regs()
		tab.Singles = append(tab.Singles, regs[:]...)
	}
	for num := 0; num < MaxQuads; num++ {
		at := [4]Char{{Glyph: GBlank}, {Glyph: GBlank}, {Glyph: GBlank}, {Glyph: GBlank}}
		if num < len(scr.Pic.Quads) {
			at = scr.Pic.Quads[num].At
			for idx := range at {
				at[idx].Ink = scr.Dirt
			}
		}
		tab.Quads = append(tab.Quads, quadRegs(at)...)
	}
	for row := range scr.Words {
		for _, col := range [4]int{0, 1, 8, 9} {
			var at [4]Char
			for num := range at {
				letter := scr.Words[row][col+2*num]
				at[num] = Char{X: WordLeft + 8*col, Y: WordTop[row], Glyph: letter.Glyph, Ink: letter.Ink}
			}
			tab.Words = append(tab.Words, quadRegs(at)...)
		}
	}
	for _, thing := range scr.Sprites {
		regs := thing.Regs()
		tab.Sprites = append(tab.Sprites, regs[:]...)
		tab.Shapes = append(tab.Shapes, thing.Bits[:]...)
	}
	return tab
}
