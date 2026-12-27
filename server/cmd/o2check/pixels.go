package main

import (
	"fmt"
	"path/filepath"

	"fujibarrage/internal/o2"
	"fujibarrage/internal/o2term"
)

// dump is a frame's memory, and which sprites the stream had then.
type dump struct {
	name     string
	frame    int
	ext, fix []byte
	shapes   [o2.NSprites]int
}

// watcher holds the pictures to the memory: what is in the tables is on the
// screen a frame later, the singles (a group a frame) two.
type watcher struct {
	dir                    string
	pal, verbose           bool
	syms                   map[string]int
	old                    []*dump // the frames just before, the last one last
	seen, wrong, unsettled int
}

func (w *watcher) see(now *dump) {
	if len(w.old) > 0 && w.old[len(w.old)-1].frame != now.frame-1 {
		w.old = nil
	}
	w.old = append(w.old, now)
	if len(w.old) > 4 {
		w.old = w.old[1:]
	}
	pix, err := o2.ReadShot(filepath.Join(w.dir, now.name+".png"))
	if err != nil {
		return
	}
	w.seen++
	best, where := 1<<30, ""
	try := func(off int, at string) bool {
		if off < best {
			best, where = off, at
		}
		return best == 0
	}
	back := func(num int) *dump { return w.old[max(0, len(w.old)-1-num)] }
	if now.ext[w.syms["TXTM"]] == 1 {
		if try(o2.Off(w.text(now), pix)) || try(o2.Off(w.text(back(1)), pix)) {
			return
		}
	} else {
		deep := min(len(w.old), 4)
		for all := 0; all < deep; all++ {
			if w.tryScreen(try, pix, back(all), back(all), back(all), back(all)) {
				return
			}
		}
		for num := 0; num < 3*3*2*2; num++ {
			if w.tryScreen(try, pix, back(num%3), back(num/3%3+num%3), back(num/9%2), back(num/18%2)) {
				return
			}
		}
	}
	still := len(w.old) > 3
	for _, one := range w.old {
		still = still && string(one.fix) == string(now.fix) && one.ext[w.syms["TXTM"]] == now.ext[w.syms["TXTM"]]
	}
	if still {
		w.wrong++
	} else {
		w.unsettled++
	}
	if w.wrong < 12 && still || w.verbose {
		fmt.Printf("%s: %d half dots are not the memory's (%s): lines%s\n", now.name, best, map[bool]string{true: "still", false: "changing"}[still], where)
	}
}

func (w *watcher) at(one *dump, name string, off, size int) []byte {
	from := w.syms[name] - 0x400 + off
	return one.fix[from : from+size]
}

// tryScreen: the bands, the objects, the sprites and the words of these.
func (w *watcher) tryScreen(try func(int, string) bool, pix []uint8, bands, ones, moving, words *dump) bool {
	mem := &o2.Memory{
		Bands: w.at(bands, "BANDS", 0, 4*(o2.NPic+3)), Loads: w.at(bands, "LOADS", 0, 30),
		First: w.at(bands, "BAND0", 0, 12), LoadsAt: w.syms["LOADS"] & 255,
		Begin:   int(w.at(bands, "VB_BANDS", 1, 1)[0]) - w.syms["BANDS"]&255,
		Shown:   w.at(bands, "VB_CTL", 1, 1)[0] != w.off(),
		Singles: w.at(ones, "SINGLES", 0, 4*o2.MaxSingles), Quads: w.at(bands, "QUADS", 0, 40),
		Words: w.at(words, "WORDS1", 0, 80), Sprites: w.at(moving, "SPRTAB", 0, 12), PAL: w.pal,
	}
	if mem.Begin < 0 || mem.Begin > 16 {
		return false
	}
	for num, shape := range moving.shapes {
		if shape >= 0 {
			mem.Shapes[num] = o2term.Shapes[shape]
		}
	}
	scr := mem.Screen()
	if try(scr.Wrong(pix)) {
		return true
	}
	scr.Over = true
	return try(scr.Wrong(pix))
}

func (w *watcher) off() byte { return byte(w.syms["CTL_OFF"]) }

func (w *watcher) text(one *dump) []uint8 {
	var rows [o2term.Rows][o2.WordCols]o2.Letter
	for row := range rows {
		for col := range rows[row] {
			slot := col&8 | col&1<<2 | col>>1&3
			raw := one.fix[0x100+32*(row+1)+2*slot:]
			glyph := ((int(raw[1])&1<<8 | int(raw[0])) + 16*(row+1) - 4) & 511 >> 3
			rows[row][col] = o2.Letter{Glyph: uint8(glyph), Ink: 8 | raw[1]>>1&7}
		}
	}
	return o2.TextPixels(rows[:])
}
