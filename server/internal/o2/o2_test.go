package o2

import (
	"math/rand/v2"
	"testing"
)

// TestShapes: the plain shapes are the chip's own, where its ROM is to be had.
func TestShapes(t *testing.T) {
	if err := Charset(); err != nil {
		t.Skip(err)
	}
	defer func() { font = nil }()
	for num, bits := range shapes {
		if got := Glyph(num); got != bits {
			t.Errorf("glyph %d is % X, made % X", num, got, bits)
		}
	}
}

// TestFitLimits: a fit is always something the chip can show.
func TestFitLimits(t *testing.T) {
	rng := rand.New(rand.NewPCG(1, 2))
	for round := 0; round < 60; round++ {
		want := make([]uint8, PicW*PicH)
		top, slope := 20+rng.IntN(100), 0
		var tanks []Char
		for x := 0; x < PicW; x++ {
			slope = min(max(slope+rng.IntN(3)-1, -4), 4)
			top = min(max(top+slope, 10), PicH-1)
			for y := top; y < PicH; y++ {
				want[y*PicW+x] = 1
			}
			if x%16 == 8 && len(tanks) < round%11 {
				tanks = append(tanks, TankChar(x, top, White))
			}
		}
		pic := Fit(want, tanks)
		if len(pic.Loads) > MaxLoads || len(pic.Quads) > MaxQuads || len(pic.Singles)+len(pic.Tanks) > MaxSingles {
			t.Fatalf("round %d: %d loads, %d quads, %d singles", round, len(pic.Loads), len(pic.Quads), len(pic.Singles)+len(pic.Tanks))
		}
		for num, load := range pic.Loads {
			end := PicH
			if num+1 < len(pic.Loads) {
				end = pic.Loads[num+1].Row
			}
			if num > 0 && end-load.Row < AfterLoad {
				t.Fatalf("round %d: load %d has %d lines", round, num, end-load.Row)
			}
		}
		all := append(append([]Char(nil), pic.Singles...), pic.Tanks...)
		for _, qd := range pic.Quads {
			for num, ch := range qd.At {
				if ch.Y != qd.At[0].Y || ch.From != qd.At[0].From || ch.X != qd.At[0].X+16*num {
					t.Fatalf("round %d: a quad's characters are apart", round)
				}
			}
			all = append(all, qd.At[:]...)
		}
		var busy [PicW * PicH]bool
		for _, ch := range all {
			if ch.Y&1 != 0 || ch.X < 0 || ch.X > PicW-8 || ch.Y < 0 || ch.Y+ch.Lines() > PicH {
				t.Fatalf("round %d: a character at %d,%d", round, ch.X, ch.Y)
			}
			for y := ch.Y; y < ch.Y+ch.Lines(); y++ {
				for x := ch.X; x < ch.X+8; x++ {
					if busy[y*PicW+x] {
						t.Fatalf("round %d: characters overlap at %d,%d", round, x, y)
					}
					busy[y*PicW+x] = true
				}
			}
		}
	}
}
