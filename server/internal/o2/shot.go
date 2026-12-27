package o2

import (
	"fmt"
	"image"
	_ "image/png"
	"os"
	"regexp"
	"sort"
	"strconv"
)

// What the rigs hold to the model: MAME's own picture of the console.
const (
	shotW = 360 // half dots, the first the chip's column 0's
	shotH = 243
)

// ReadShot reads a shot: MAME's 360 by 243, two pixels a dot, the first dot
// shown the chip's column 0.
func ReadShot(file string) ([]uint8, error) {
	fh, err := os.Open(file)
	if err != nil {
		return nil, err
	}
	defer fh.Close()
	img, _, err := image.Decode(fh)
	if err != nil {
		return nil, err
	}
	size := img.Bounds()
	if size.Dx() != shotW || size.Dy() != shotH {
		return nil, fmt.Errorf("%s is %v", file, size)
	}
	pix := make([]uint8, shotW*shotH)
	for row := 0; row < shotH; row++ {
		for col := 0; col < shotW; col++ {
			red, green, blue, _ := img.At(size.Min.X+col, size.Min.Y+row).RGBA()
			rgb, ink := red>>8<<16|green>>8<<8|blue>>8, uint8(255)
			for num, have := range Palette {
				if have == rgb {
					ink = uint8(num)
				}
			}
			pix[row*shotW+col] = ink
		}
	}
	return pix, nil
}

// Wrong counts a shot's half dots that are not the model's, and says where
// they begin.
func (scr *Screen) Wrong(have []uint8) (count int, where string) {
	spill := *scr
	spill.Spill = true
	return wrong(scr.Pixels(), spill.Pixels(), have)
}

// wrong: want and also differ on the line under the field alone, where either
// will do.
func wrong(want, also, have []uint8) (count int, where string) {
	const left = 13 - SeenLeft // the model's column 0
	lines := map[int]int{}
	for row := 0; row < SeenH; row++ {
		line := row + PicLine - SeenTop
		for col := 0; col < SeenW; col++ {
			for half := 0; half < 2; half++ {
				spot := 2*(col+left) + half
				if spot < shotW && line < shotH && have[line*shotW+spot] != want[row*SeenW+col] && have[line*shotW+spot] != also[row*SeenW+col] {
					count++
					lines[line]++
				}
			}
		}
	}
	var rows []int
	for line := range lines {
		rows = append(rows, line)
	}
	sort.Ints(rows)
	for num, line := range rows {
		if num < 6 {
			where += fmt.Sprintf(" %d:%d", line, lines[line])
		}
	}
	return
}

// Symbols reads the names and values out of a Macroassembler AS listing.
func Symbols(file string) (map[string]int, error) {
	data, err := os.ReadFile(file)
	if err != nil {
		return nil, err
	}
	syms := map[string]int{}
	for _, hit := range regexp.MustCompile(`\b([A-Za-z_][A-Za-z_0-9]*)\s*:\s+([0-9A-F]+) [A-Z-] `).FindAllStringSubmatch(string(data), -1) {
		val, _ := strconv.ParseInt(hit[2], 16, 32)
		if _, have := syms[hit[1]]; !have {
			syms[hit[1]] = int(val)
		}
	}
	return syms, nil
}

// Off counts a shot's half dots that are not want's (Pixels').
func Off(want, have []uint8) (int, string) { return wrong(want, want, have) }
