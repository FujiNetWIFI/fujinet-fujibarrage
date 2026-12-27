package o2

import (
	"archive/zip"
	"bytes"
	"fmt"
	"io"
	"os"
	"path/filepath"
)

// Glyph numbers used by name (the 8244's own order).
const (
	GBlank  = 12
	GDot    = 39
	GDash   = 40
	GBlock  = 47
	GDisc   = 49
	GTree   = 55
	GRise   = 56 // a slope filled below, up to the right
	GFall   = 57 // ...down to the right
	GPeak   = 62 // a low hill with a peak: a tank
	GBank   = 63 // a low bank
	NGlyphs = 64
)

// shapes is the font's characters that are areas and no letters. They are
// plain geometry, so they are made here and the chip's ROM stays out of the
// repository; a test holds them to it where there is one.
var shapes = map[uint8][8]uint8{
	GBlank: {},
	GDot:   {0, 0, 0, 0, 0, 0x38, 0x38, 0},
	GDash:  {0, 0, 0, 0x7E, 0, 0, 0, 0},
	GBlock: {0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0},
	GDisc:  {0, 0, 0x3C, 0x7E, 0x7E, 0x7E, 0x3C, 0},
	GTree:  {0x18, 0x3C, 0x7E, 0xFF, 0xFF, 0x18, 0x18, 0},
	GRise:  slope(func(row int) uint8 { return 0xFF >> (6 - row) }),
	GFall:  slope(func(row int) uint8 { return 0xFF << (6 - row) }),
	GPeak:  {0, 0, 0, 0x10, 0x38, 0xFF, 0x7E, 0},
	GBank:  {0, 0, 0, 0x06, 0x6E, 0xFF, 0x7E, 0},
}

func slope(bits func(row int) uint8) (out [8]uint8) {
	for row := 0; row < 7; row++ {
		out[row] = bits(row)
	}
	return
}

// font is the whole ROM where one was found (Charset), for the pictures of
// screens with words on them.
var font *[NGlyphs * 8]uint8

// Glyph is a glyph's rows, the left dot the high bit: from the ROM when it
// is loaded, else the plain shapes (a letter is then a hollow box).
func Glyph(num uint8) (out [8]uint8) {
	num &= NGlyphs - 1
	if font != nil {
		copy(out[:], font[int(num)*8:])
		return
	}
	if bits, ok := shapes[num]; ok {
		return bits
	}
	return [8]uint8{0x7E, 0x42, 0x42, 0x42, 0x42, 0x42, 0x7E, 0}
}

// Charset loads the chip's character ROM, whose letters the words are: the
// file O2_CHARSET names, or i8244.zip of the MAME tree. It is never copied
// into anything that is written but a picture.
func Charset() error {
	if font != nil {
		return nil
	}
	name := os.Getenv("O2_CHARSET")
	if name == "" {
		home, err := os.UserHomeDir()
		if err != nil {
			return err
		}
		name = filepath.Join(home, "Workspace", "mame", "roms", "i8244.zip")
	}
	raw, err := os.ReadFile(name)
	if err != nil {
		return fmt.Errorf("the 8244's character ROM (O2_CHARSET names it): %w", err)
	}
	if arc, err := zip.NewReader(bytes.NewReader(raw), int64(len(raw))); err == nil {
		for _, member := range arc.File {
			if member.UncompressedSize64 != NGlyphs*8 {
				continue
			}
			src, err := member.Open()
			if err != nil {
				return err
			}
			raw, err = io.ReadAll(src)
			src.Close()
			if err != nil {
				return err
			}
			break
		}
	}
	if len(raw) != NGlyphs*8 {
		return fmt.Errorf("%s: %d bytes is no 8244 character ROM", name, len(raw))
	}
	font = new([NGlyphs * 8]uint8)
	copy(font[:], raw)
	return nil
}
