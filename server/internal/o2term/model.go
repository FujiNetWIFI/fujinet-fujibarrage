package o2term

import (
	"fujibarrage/internal/o2"
)

// Where the client keeps the grid's loads and the fixed bands (src/o2/band.inc
// says so too): the bands point at their loads.
const (
	LoadsAt   = 0xBC
	BandEndAt = 0xB0
	ctlPic    = 0xA8 // the grid filled, the characters, the grid
)

const (
	unknown = -1
	picMost = 124 // bytes of an op's runs: with its head it fits the ring
	Rows    = 7   // a text screen's
	Cols    = 16
)

// Modes.
const (
	modeNone  = -1
	ModeText  = 0
	ModeField = 1
)

// model is what the client has on its screen once it has played the stream.
type model struct {
	mode    int
	text    [Rows][Cols]o2.Letter
	words   [o2.WordRows][Cols]o2.Letter
	space   [PicSpace]int
	sprites [o2.NSprites][4]int // y, x, attribute, shape
	aim     []byte              // the last OpAim's (nil: not aiming)
}

func (m *model) forget() { m.mode, m.aim = modeNone, nil }

// ops being written.
type ops struct {
	model
	out []byte
}

func (t *ops) op(code byte, body ...byte) {
	t.out = append(append(t.out, code, byte(len(body))), body...)
}

func (t *ops) wait(frames int) {
	for ; frames > 0; frames -= 128 {
		t.out = append(t.out, OpWait+byte(min(frames, 128)-1))
	}
}

var blank = o2.Letter{Glyph: o2.GBlank, Ink: o2.White}

func (t *ops) setMode(mode int) {
	if t.mode == mode {
		return
	}
	t.mode, t.aim = mode, nil
	t.op(OpMode, byte(mode))
	for at := range t.space {
		t.space[at] = unknown
	}
	for row := range t.text {
		for col := range t.text[row] {
			t.text[row][col] = blank
		}
	}
	for row := range t.words {
		for col := range t.words[row] {
			t.words[row][col] = blank
		}
	}
	for num := range t.sprites {
		t.sprites[num] = [4]int{0xF8, unknown, unknown, unknown}
	}
}

func same(a, b o2.Letter) bool {
	return a.Glyph == b.Glyph && (a.Ink == b.Ink || a.Glyph == o2.GBlank)
}

// row brings a row of letters to want; keep: columns that are the client's.
func (t *ops) row(num int, have *[Cols]o2.Letter, want [Cols]o2.Letter, keep uint16) {
	skip := func(col int) bool { return keep>>col&1 != 0 || same(have[col], want[col]) }
	for col := 0; col < Cols; {
		if skip(col) {
			col++
			continue
		}
		ink := want[col].Ink
		first, last := col, col
		for next := col; next < Cols && keep>>next&1 == 0 && next-last <= 3 && (want[next].Ink == ink || want[next].Glyph == o2.GBlank); next++ {
			if !skip(next) {
				last = next
			}
		}
		body := []byte{byte(num), byte(first), ink & 7 << 1}
		for at := first; at <= last; at++ {
			body = append(body, want[at].Glyph)
			have[at] = o2.Letter{Glyph: want[at].Glyph, Ink: ink}
		}
		t.op(OpRow, body...)
		col = last + 1
	}
}

// space is a screen's tables in OpPic's places.
func space(scr *o2.Screen, pal bool) (out [PicSpace]byte) {
	tab := scr.Tables(LoadsAt, pal)
	copy(out[AtBands:], tab.Bands)
	copy(out[AtLoads:], tab.Loads)
	copy(out[AtSingles:], tab.Singles)
	copy(out[AtQuads:], tab.Quads)
	copy(out[AtFirst:], tab.First)
	out[AtBegin] = ctlPic
	out[AtBegin+1] = byte(BandEndAt - 4*tab.Used)
	return
}

// Used says which of the places mean anything.
func inUse(at int) bool {
	return at < AtLoads+30 || at >= AtSingles && at < AtQuads+40 || at >= AtFirst
}

type run struct{ from, to int }

// picture brings the tables to want. The client writes the runs of an op in
// one frame: those from AtSingles on while the field is being shown (nothing
// reads them until the vblank), then, once the field is done, the bands and
// the switch.
func (t *ops) picture(want [PicSpace]byte) {
	var runs []run
	for at := 0; at < PicSpace; at++ {
		if !inUse(at) || t.space[at] == int(want[at]) {
			continue
		}
		if have := len(runs) - 1; have >= 0 && at-runs[have].to <= gapMost(at) && zone(runs[have].from) == zone(at) {
			runs[have].to = at + 1
			continue
		}
		runs = append(runs, run{at, at + 1})
	}
	size := func(some []run) (sum int) {
		for _, one := range some {
			sum += 2 + one.to - one.from
		}
		return
	}
	emit := func(some []run) {
		var body []byte
		for pass := 0; pass < 2; pass++ {
			for _, one := range some {
				if late(one.from) != (pass == 1) {
					continue
				}
				body = append(body, byte(one.from), byte(one.to-one.from))
				for at := one.from; at < one.to; at++ {
					body = append(body, want[at])
					t.space[at] = int(want[at])
				}
			}
		}
		if len(body) > 0 {
			t.op(OpPic, body...)
		}
	}
	if size(runs) > picMost {
		// the singles come first, by themselves
		var ones, rest []run
		for _, one := range runs {
			if zone(one.from) == 1 {
				ones = append(ones, one)
			} else {
				rest = append(rest, one)
			}
		}
		emit(ones)
		runs = rest
		if size(runs) > picMost { // (many small holes: close them)
			var tight []run
			for _, one := range runs {
				if have := len(tight) - 1; have >= 0 && zone(tight[have].from) == zone(one.from) {
					tight[have].to = one.to
				} else {
					tight = append(tight, one)
				}
			}
			runs = tight
		}
	}
	emit(runs)
}

// gapMost is the most bytes between two runs that are sent along to make them
// one. A late run costs the client 70 cycles and 10 a byte, and there are some
// 940 between the field's end and the vertical blank: with every gap of up to
// 7 closed, the first table never takes more than one whole run's 650.
func gapMost(at int) int {
	if late(at) {
		return 7
	}
	return 2
}

// zone: runs stay within one table of the client's; late: ...and are written
// after the field.
func zone(at int) int {
	switch {
	case at < AtSingles:
		return 0
	case at < AtQuads:
		return 1
	case at < AtFirst:
		return 2
	case at < AtBegin:
		return 3
	}
	return 4
}

func late(at int) bool { return at < AtSingles || at >= AtBegin }

// show puts a sprite somewhere (the field's place of its corner).
func (t *ops) show(num, x, y int, big bool, ink uint8, shape int) {
	attr := int(ink&7) << 3
	if big {
		attr |= 4
	}
	want := [4]int{max(y+o2.PicLine, 0), max(x+o2.PicX, 0), attr, shape}
	if y >= o2.PicH {
		t.hide(num)
		return
	}
	if t.sprites[num] == want {
		return
	}
	t.sprites[num] = want
	t.op(OpShow, byte(num), byte(want[0]), byte(want[1]), byte(attr), byte(shape))
}

func (t *ops) hide(num int) {
	if t.sprites[num][0] == 0xF8 {
		return
	}
	t.sprites[num] = [4]int{0xF8, unknown, unknown, unknown}
	t.op(OpShow, byte(num), 0xF8, 0, 0, 0)
}

// letters is str as letters of one ink from a column on.
func letters(row *[Cols]o2.Letter, col int, ink uint8, str string) {
	for num := 0; num < len(str) && col+num < Cols; num++ {
		if col+num >= 0 {
			row[col+num] = o2.Letter{Glyph: glyph(str[num]), Ink: ink}
		}
	}
}

func glyph(letter byte) uint8 {
	switch letter {
	case '!':
		letter = '.'
	case ',':
		letter = '.'
	case ';':
		letter = ':'
	case '\'', '"':
		letter = ' '
	}
	return o2.Code(letter)
}

func empty() (row [Cols]o2.Letter) {
	for col := range row {
		row[col] = blank
	}
	return
}
