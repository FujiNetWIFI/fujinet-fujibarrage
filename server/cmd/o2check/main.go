// o2check stands between an Odyssey 2 and the server and keeps what is sent
// (-proxy), then holds the console's memory, as tools/o2sim's "shot" and
// "record" print it, to what the stream so far makes of it (-check).
//
//	o2check -proxy :9914 -to 127.0.0.1:9913 -tap FILE
//	o2check -check -tap FILE -sim LOG -lst LISTING
package main

import (
	"bufio"
	"encoding/hex"
	"flag"
	"fmt"
	"io"
	"log"
	"net"
	"os"
	"strings"
	"sync"

	"fujibarrage/internal/o2"
	"fujibarrage/internal/o2term"
	"fujibarrage/internal/proto"
)

func main() {
	log.SetFlags(0)
	proxy := flag.String("proxy", "", "listen here")
	to := flag.String("to", "127.0.0.1:9913", "the server")
	tap := flag.String("tap", "o2.tap", "the frames sent, hex, a line each")
	check := flag.Bool("check", false, "")
	sim := flag.String("sim", "", "o2sim's output")
	lst := flag.String("lst", "", "page 0's listing")
	verbose := flag.Bool("v", false, "")
	pics := flag.String("pics", "", "the pictures' folder: they are held to the memory")
	pal := flag.Bool("pal", false, "a PAL console's")
	flag.Parse()
	if *check {
		if !compare(*tap, *sim, *lst, *verbose, *pics, *pal) {
			os.Exit(1)
		}
		return
	}
	ln, err := net.Listen("tcp", *proxy)
	must(err)
	out, err := os.Create(*tap)
	must(err)
	var lock sync.Mutex
	for {
		from, err := ln.Accept()
		must(err)
		up, err := net.Dial("tcp", *to)
		if err != nil {
			from.Close()
			continue
		}
		go func() { io.Copy(up, from); up.Close() }()
		go func() {
			lock.Lock()
			fmt.Fprintln(out, "connect")
			lock.Unlock()
			br := bufio.NewReader(io.TeeReader(up, from))
			for {
				raw, err := br.ReadBytes(0)
				if err != nil {
					break
				}
				if body, ok := proto.COBSDecode(raw[:len(raw)-1]); ok {
					lock.Lock()
					fmt.Fprintf(out, "%x\n", body)
					lock.Unlock()
				}
			}
			from.Close()
		}()
	}
}

func must(err error) {
	if err != nil {
		log.Fatal(err)
	}
}

// epoch is one stream, whole.
type epoch struct {
	num  byte
	data []byte
}

func streams(path string) (out []*epoch) {
	text, err := os.ReadFile(path)
	must(err)
	var now *epoch
	for _, line := range strings.Fields(string(text)) {
		if line == "connect" {
			now = nil
			continue
		}
		raw, err := hex.DecodeString(line)
		must(err)
		typ, p, ok := proto.Unframe(raw)
		if !ok || typ != o2term.CSStream || len(p) < 3 {
			continue
		}
		if now == nil || now.num != p[0] {
			now = &epoch{num: p[0]}
			out = append(out, now)
		}
		ahead := int(int8(p[1] - byte(len(now.data))))
		if ahead > 0 {
			log.Fatalf("a gap in the tap: %d", ahead)
		}
		if at := -ahead; at < len(p)-2 {
			now.data = append(now.data, p[2+at:]...)
		}
	}
	return
}

type player struct {
	con  *o2term.Console
	from *epoch
	fed  int
}

// step feeds and plays one more op or wait.
func (pl *player) used() int { return pl.fed - int(pl.con.Have-pl.con.Used) }

func (pl *player) step() bool {
	for pl.con.Have-pl.con.Used < o2term.Window && pl.fed < len(pl.from.data) {
		pl.con.Frame(o2term.CSStream, []byte{pl.from.num, byte(pl.fed), pl.from.data[pl.fed]})
		pl.fed++
	}
	was := pl.used()
	must(pl.con.One())
	return pl.used() > was
}

// again: the next stream has the same number (a RESET may well draw it).
func again(all []*epoch, at int, num byte) bool { return at+1 < len(all) && all[at+1].num == num }

// reaches: an op of the stream still to come, or the last, ends at used.
func (pl *player) reaches(used byte) bool {
	try := pl.clone()
	for try.con.Used != used {
		if !try.step() {
			return false
		}
	}
	return true
}

func (pl *player) clone() *player {
	con := *pl.con
	return &player{con: &con, from: pl.from, fed: pl.fed}
}

func compare(tap, sim, lst string, verbose bool, pics string, pal bool) bool {
	all := streams(tap)
	syms, err := o2.Symbols(lst)
	must(err)
	text, err := os.ReadFile(sim)
	must(err)
	at := 0
	var pl *player
	must(o2.Charset())
	eye := &watcher{dir: pics, pal: pal, verbose: verbose, syms: syms}
	seen, wrong, skipped, caught, held := 0, 0, 0, 0, ""
	last, run := 0, 0
	for _, line := range strings.Split(string(text), "\n") {
		part := strings.Fields(line)
		if len(part) != 6 || part[0] != "RAM" {
			continue
		}
		ext, _ := hex.DecodeString(part[3])
		fix, _ := hex.DecodeString(part[4])
		in, _ := hex.DecodeString(part[5])
		num, used := in[syms["EPOCH"]], in[syms["USED"]]
		if ext[syms["NLINK"]]&2 == 0 || ext[syms["PEND"]] != 0 {
			skipped++
			continue
		}
		if pl == nil || pl.from.num != num || again(all, at, num) && !pl.reaches(used) {
			next := -1
			for idx := at; idx < len(all); idx++ {
				if all[idx].num == num && (pl == nil || idx > at) {
					next = idx
					break
				}
			}
			if next < 0 {
				skipped++
				continue
			}
			at, pl = next, &player{con: o2term.NewConsole(num), from: all[next]}
		}
		// the console tells its place mod 256, and a dump may catch it in the
		// middle of an op: the first place from here on that fits is right; a
		// frame that fits none is only wrong if the next one is too
		frame := 0
		fmt.Sscan(part[2], &frame)
		if frame != last+1 {
			held, run = "", 0
		}
		last = frame
		best, from := "", pl
		found := false
		for turn := 0; turn < 12 && !found; turn++ {
			try := from.clone()
			moved := turn == 0 && try.con.Used == used
			for !moved && try.step() {
				moved = try.con.Used == used
			}
			if !moved {
				break
			}
			from = try
			diff := ""
			if ext[syms["PLATE"]] == 0 {
				diff = differ(try.con, fix, ext, syms)
			}
			if diff == "" {
				pl, found = try, true
			} else if best == "" {
				best = diff
			}
		}
		seen++
		if pics != "" {
			one := &dump{name: part[1], frame: frame, ext: ext, fix: fix}
			for num := range one.shapes {
				one.shapes[num] = pl.con.Sprites[num][3]
			}
			if pl.con.Turned || ext[syms["AIMD"]] != 0 {
				one.shapes[0] = (int(ext[syms["ANGLE"]]) + 5) / 10
			}
			eye.see(one)
		}
		if found {
			held, run = "", 0
			continue
		}
		if best == "" {
			best = "no op ends there"
		}
		caught++
		run++
		if held != "" && run > 2 { // (a row of letters takes the client two)
			wrong++
			if wrong < 12 || verbose {
				fmt.Printf("%s (used %d of epoch %d): %s\n", part[1], used, num, best)
			}
		}
		held = best
	}
	if run > 2 {
		wrong++
		fmt.Println("the last frame:", held)
	}
	fmt.Printf("%d frames held to the stream, %d wrong, %d caught in the middle of an op, %d skipped; %d streams\n", seen, wrong, caught-wrong, skipped, len(all))
	if pics != "" {
		fmt.Printf("%d pictures held to the memory, %d wrong, %d in the middle of a change\n", eye.seen, eye.wrong, eye.unsettled)
	}
	return wrong == 0 && seen > 0 && eye.wrong == 0
}

// differ is what the console's tables have that the stream does not say.
func differ(con *o2term.Console, fix, ext []byte, syms map[string]int) string {
	mem := func(name string, off int) int { return int(fix[syms[name]-0x400+off]) }
	aiming := con.Aim != nil
	if (ext[syms["TXTM"]] == 1) != (con.Mode == o2term.ModeText) {
		return "the other display"
	}
	letter := func(row, col int, want o2.Letter, base int, half int) string {
		low, ctl := int(fix[base-0x400]), int(fix[base-0x400+1])
		glyph := ((ctl&1<<8 | low) + half) & 511 >> 3
		if glyph != int(want.Glyph) || glyph != o2.GBlank && ctl>>1&7 != int(want.Ink&7) {
			return fmt.Sprintf("row %d column %d: glyph %d ink %d, should be %d, %d", row, col, glyph, ctl>>1&7, want.Glyph, want.Ink&7)
		}
		return ""
	}
	if con.Mode == o2term.ModeText {
		for row := range con.Text {
			for col := range con.Text[row] {
				slot := col&8 | col&1<<2 | col>>1&3
				if bad := letter(row, col, con.Text[row][col], 0x500+32*(row+1)+2*slot, 16*(row+1)-4); bad != "" {
					return bad
				}
			}
		}
		return ""
	}
	if con.Mode != o2term.ModeField {
		return ""
	}
	for row := range con.Words {
		for col := range con.Words[row] {
			if row == 0 && (aiming || ext[syms["AIMD"]] != 0 || con.Aimed) && (col >= 1 && col < 4 || col >= 6 && col < 10) {
				continue
			}
			quad, idx := col>>3*2+col&1, col>>1&3
			if bad := letter(row, col, con.Words[row][col], syms["WORDS1"]+40*row+10*quad+2+2*idx, (188+30*row)/2); bad != "" {
				return "words: " + bad
			}
		}
	}
	for at, want := range con.Space {
		if want < 0 {
			continue
		}
		have := 0
		switch {
		case at < o2term.AtSingles:
			have = mem("BANDS", at)
		case at < o2term.AtFirst:
			have = mem("SINGLES", at-o2term.AtSingles)
		case at < o2term.AtBegin:
			have = mem("BAND0", at-o2term.AtFirst)
		case at == o2term.AtBegin:
			have = mem("VB_CTL", 1)
		default:
			have = mem("VB_BANDS", 1)
		}
		if have != want {
			return fmt.Sprintf("table byte %d is %d, should be %d", at, have, want)
		}
	}
	for num := range con.Sprites {
		if num == 1 || num == 2 || num == 0 && con.Turned || con.Sprites[num][1] < 0 && con.Sprites[num][0] != 0xF8 {
			continue
		}
		have := [2]int{mem("SPRTAB", 3*num), mem("SPRTAB", 3*num+1)}
		if have[0] != con.Sprites[num][0] || have[0] != 0xF8 && have[1] != con.Sprites[num][1] {
			return fmt.Sprintf("sprite %d at %v, should be %v", num, have, con.Sprites[num])
		}
	}
	return ""
}
