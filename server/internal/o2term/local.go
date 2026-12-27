package o2term

import (
	"fmt"
	"io"

	"fujibarrage/internal/o2"
	"fujibarrage/internal/proto"
	"fujibarrage/internal/world"
)

// What the client has in its ROM: the constants, the shapes, HELLO, the rows
// of words with nothing in them, and the screens it shows before there is a
// link, as ops like the server's.

// Local screens.
var locals = []struct {
	name string
	make func(t *ops)
}{
	{"TITLE", title},
	{"DIAL", say("", "CONNECTING..", "")},
	{"NOANS", say("NO ANSWER FROM", "THE SERVER", "PRESS THE BUTTON")},
	{"LOST", say("", "CONNECTION LOST", "")},
}

func say(lines ...string) func(t *ops) {
	return func(t *ops) {
		var page text
		page.head("FUJIBARRAGE")
		for num, line := range lines {
			page.put(2+num+num/2, (Cols-len(line))/2, o2.White, line)
		}
		t.setMode(ModeText)
		for row := range page {
			t.row(row, &t.text[row], page[row], 0)
		}
	}
}

// title is a field at dusk, two sides facing each other: the first of a few
// like it that the chip draws with one load, as its tune needs (tuned).
func title(t *ops) {
	caps := Shape(60)
	cache := &fits{}
	var pic *picture
	for try := 0; ; try++ {
		if try == 200 {
			panic("no title picture has one load")
		}
		one := scene{ground: world.New()}
		left, top, low := 96+try%5*3, 50+try/5%5*4, 104+try/25*3
		side := 24 + try%3*8
		height := func(x int) int { // the field's row of the ground at a column
			switch {
			case x < 48:
				return left
			case x < 48+side:
				return left - (x-48)*(left-top)/side
			case x < 96:
				return top
			case x < 96+side:
				return top + (x-96)*(low-top)/side
			}
			return low
		}
		row := func(x int) int { return height(x) * world.H / o2.PicH }
		for x := 0; x < world.W; x++ {
			col := one.ground.Col(x)
			for y := row(x * o2.PicW / world.W); y < world.H; y++ {
				col[y] = 1
			}
		}
		for seat, x := range []int{12, 34, 84, 124, 146} {
			one.tanks[seat] = stand{on: true, x: (float64(x) + 0.5) * world.W / o2.PicW, y: float64(row(x))}
		}
		pic = cache.fit(caps, &one)
		if len(pic.Loads) <= 2 && pic.DeepRow() <= tuneLines[2]-o2.PicLine {
			break
		}
	}
	look := lookOf(proto.SkySunset, 2, 0)
	t.setMode(ModeField)
	t.picture(tuned(look.screen(pic)))
	row := empty()
	letters(&row, 2, o2.White, "FUJIBARRAGE")
	t.row(0, &t.words[0], row, 0)
	row = empty()
	letters(&row, 0, o2.Tan, "PRESS THE BUTTON")
	t.row(1, &t.words[1], row, 0)
	for seat, angle := range map[int]int{0: 60, 3: 130} {
		shape, x, y := Barrel(pic.Tanks[pic.seats[seat]], angle)
		t.show(seat&1, x, y, false, look.seats[seat], shape)
	}
}

// tuneAt is where TT_BUF is in the ring's page (src/o2/ttune.a48; build.sh
// compares), tuneLines the screen's lines where its bytes are written.
const tuneAt = 0xB4

var tuneLines = [3]int{26, 98, 154}

// tuned is a picture with the tune's three bands among its own: it has room
// for one of a load; the change to the deep ground's colour is at the last
// one's line.
func tuned(scr *o2.Screen) [PicSpace]byte {
	out := space(scr, false)
	first := int(out[AtBegin+1]) - (BandEndAt - 16)
	type band struct {
		line  int
		bytes [3]byte
	}
	var bands []band
	line := 257 - int(out[AtFirst]) // the first one's
	for at := first; at < 16; at += 4 {
		bands = append(bands, band{line, [3]byte{out[at+1], out[at+2], out[at+3]}})
		line += 256 - int(out[at])
	}
	end := line
	colour, deep := out[AtFirst+1], out[AtFirst+1]
	if last := len(bands) - 1; last >= 0 && bands[last].bytes[1] == 0 && bands[last].line <= tuneLines[2] {
		deep, bands = bands[last].bytes[0], bands[:last]
	}
	for num, at := range tuneLines {
		spot := -1
		for idx := range bands {
			if bands[idx].line == at {
				spot = idx
			}
		}
		if spot < 0 {
			spot = len(bands)
			for spot > 0 && bands[spot-1].line > at {
				spot--
			}
			ink := colour
			if spot > 0 {
				ink = bands[spot-1].bytes[0]
				if bands[spot-1].bytes[1] != 0 && bands[spot-1].bytes[2] != 0 {
					ink = bands[spot-1].bytes[1] // (a load's own colours)
				}
			}
			if num == 2 {
				ink = deep
			}
			bands = append(bands[:spot], append([]band{{at, [3]byte{ink, 0, 0}}}, bands[spot:]...)...)
		}
		bands[spot].bytes[1] = byte(tuneAt + 4*num)
	}
	if len(bands) > 4 {
		panic(fmt.Sprintf("the title has %d bands", len(bands)))
	}
	out[AtFirst] = byte(257 - bands[0].line)
	at := 16 - 4*len(bands)
	out[AtBegin+1] = byte(BandEndAt - 4*len(bands))
	for num, one := range bands {
		next := end
		if num+1 < len(bands) {
			next = bands[num+1].line
		}
		out[at] = byte(one.line - next)
		copy(out[at+1:], one.bytes[:])
		at += 4
	}
	return out
}

// LocalScreens writes them: chunks of whole ops, each after its length, 0 the
// end, 255 where the next one is on the next page. Three pages (text.inc).
func LocalScreens(out io.Writer) error {
	const room = 256 - 3
	var pages [3][]byte
	page := 0
	for _, one := range locals {
		t := &ops{}
		t.forget()
		one.make(t)
		if len(pages[page]) > room-140 && page < 2 {
			page++
		}
		fmt.Fprintf(out, "L_%s equ %d\n", one.name, page<<8|len(pages[page])+3)
		for left := t.out; len(left) > 0; {
			size := 0
			for size < len(left) {
				next := 1
				if left[size] < OpWait {
					next = 2 + int(left[size+1])
				}
				if size+next > Window {
					break
				}
				size += next
			}
			if len(pages[page])+size+2 > room {
				pages[page] = append(pages[page], 255)
				page++
				if page == len(pages) {
					return fmt.Errorf("no room for the %s screen", one.name)
				}
			}
			pages[page] = append(append(pages[page], byte(size)), left[:size]...)
			left = left[size:]
		}
		pages[page] = append(pages[page], 0)
	}
	for num, data := range pages {
		fmt.Fprintf(out, "    org 0%X00h\nLG%d:\n    movp a,@a\n    ret\n    nop\n", 12+num, num)
		if len(data) > 0 {
			dbs(out, fmt.Sprintf("LD%d", num), data)
		}
	}
	return nil
}

func dbs(out io.Writer, name string, bytes []byte) {
	fmt.Fprintf(out, "%s:\n", name)
	for len(bytes) > 0 {
		size := min(16, len(bytes))
		fmt.Fprint(out, "    db ")
		for num, val := range bytes[:size] {
			if num > 0 {
				fmt.Fprint(out, ",")
			}
			fmt.Fprint(out, val)
		}
		fmt.Fprintln(out)
		bytes = bytes[size:]
	}
}

// BlankWords writes the rows of words' table (objs.inc WORDS1, WORDS2).
func BlankWords(out io.Writer) {
	scr := o2.NewScreen()
	scr.Pic.Loads = make([]o2.Load, 1)
	for row := range scr.Words {
		scr.Words[row] = empty()
	}
	all := scr.Tables(LoadsAt, false).Words
	dbs(out, "WORDS1", all[:len(all)/2])
	dbs(out, "WORDS2", all[len(all)/2:])
}

// HelloBytes writes HELLO, the room, the name and the epoch still to come.
func HelloBytes(out io.Writer) {
	caps := Shape(60)
	p := make([]byte, 1+proto.HelloLen)
	p[0] = proto.SCHello
	b := p[1:]
	b[0] = proto.Version
	b[proto.HFieldW], b[proto.HFieldH], b[proto.HPar], b[proto.HHz] = byte(caps.FieldW), byte(caps.FieldH), byte(caps.Par), 60
	b[proto.HTankW], b[proto.HTankH], b[proto.HBuf], b[proto.HPlat] = byte(caps.TankW), byte(caps.TankH), Ring, proto.PlatOdyssey2
	fmt.Fprintf(out, "HB_ROOM equ %d\nHB_NAME equ %d\nHB_HZ equ %d\nHB_NONCE equ %d\nHB_LEN equ %d\n",
		1+proto.HRoom, 1+proto.HName, 1+proto.HHz, 1+proto.HBands, len(p))
	dbs(out, "HELLOB", p)
}
