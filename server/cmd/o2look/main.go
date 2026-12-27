// o2look draws what FujiBarrage would look like on an Odyssey 2: for each
// scene the field as it is (left) and as the chip can show it (right).
package main

import (
	"flag"
	"fmt"
	"image"
	"image/color"
	"image/png"
	"log"
	"math"
	"os"
	"sync"
	"time"

	"fujibarrage/internal/o2"
	"fujibarrage/internal/o2scene"
	"fujibarrage/internal/sim"
	"fujibarrage/internal/world"
)

const (
	left, top    = 12, 12
	wide, high   = o2.PicW + 2*left, 230
	scaleX, scaY = 3, 2
)

func words(pix []uint8, row int, ink uint8, col int, text string) {
	for num, letter := range text {
		bits := o2.Glyph(o2.Code(byte(letter)))
		for line := 0; line < 14; line++ {
			for dot := 0; dot < 8; dot++ {
				if bits[line/2]>>(7-dot)&1 != 0 {
					pix[(top+[2]int{164, 194}[row]+line)*wide+left+16+8*(col+num)+dot] = ink
				}
			}
		}
	}
}

func main() {
	out := flag.String("out", "look.png", "")
	stat := flag.Int("stat", 0, "also fit this many random fields and say how far off they are")
	flag.Float64Var(&o2.Inside, "inside", o2.Inside, "")
	flag.Parse()
	if err := o2.Charset(); err != nil {
		log.Fatal(err)
	}
	hills := world.Params{Bumpiness: 20, Slope: 20}
	scenes := []o2scene.Scene{
		{Name: "hills, ten tanks", Seed: 1, Params: hills, Tanks: 10, Cuts: 0, Look: 0},
		{Name: "hills after 12 craters", Seed: 2, Params: hills, Tanks: 8, Cuts: 12, Look: 1},
		{Name: "rough, four tanks", Seed: 3, Params: world.Params{Bumpiness: 60, Slope: 60}, Tanks: 4, Cuts: 0, Look: 2},
		{Name: "flat, ten tanks", Seed: 4, Params: world.Params{}, Tanks: 10, Cuts: 5, Look: 0},
		{Name: "cavern", Seed: 5, Params: world.Params{Bumpiness: 20, Slope: 20, Cavern: true}, Tanks: 6, Cuts: 3, Look: 3},
		{Name: "hills, two tanks", Seed: 6, Params: hills, Tanks: 2, Cuts: 3, Look: 1},
	}
	img := image.NewRGBA(image.Rect(0, 0, 2*wide*scaleX+12, len(scenes)*(high*scaY+12)))
	for num, one := range scenes {
		want, tanks, s := o2scene.Build(one)
		began := time.Now()
		pic := o2.Fit(want, tanks)
		took := time.Since(began)
		off, foot := judge(want, &pic, tanks)
		fmt.Printf("%-24s wrong %4.1f%%  air under a tank %.1f lines worst %d  loads %d quads %d singles %d  %v\n", one.Name, off, foot[0], int(foot[1]), len(pic.Loads), len(pic.Quads), len(pic.Singles), took.Round(time.Millisecond))
		show(img, 0, num*(high*scaY+12), one, want, tanks, s, false)
		show(img, wide*scaleX+12, num*(high*scaY+12), one, pic.Dirt(), tanks, s, true)
	}
	file, err := os.Create(*out)
	if err != nil {
		log.Fatal(err)
	}
	png.Encode(file, img)
	file.Close()
	for _, tanks := range []int{2, 4, 10} {
		for _, kind := range []struct {
			name string
			wp   world.Params
			cuts int
		}{{"hills", hills, 0}, {"cratered", hills, 15}, {"rough", world.Params{Bumpiness: 60, Slope: 60}, 5}, {"cavern", world.Params{Bumpiness: 20, Slope: 20, Cavern: true}, 5}} {
			var sum, most, foot, worst float64
			type found struct{ off, foot, worst float64 }
			got := make([]found, *stat)
			var group sync.WaitGroup
			slots := make(chan struct{}, 8) // (this machine runs CI too)
			for seed := range got {
				group.Add(1)
				go func() {
					defer group.Done()
					slots <- struct{}{}
					defer func() { <-slots }()
					want, chars, _ := o2scene.Build(o2scene.Scene{Seed: uint64(1000 + seed), Params: kind.wp, Tanks: tanks, Cuts: kind.cuts})
					pic := o2.Fit(want, chars)
					off, feet := judge(want, &pic, chars)
					got[seed] = found{off, feet[0], feet[1]}
				}()
			}
			group.Wait()
			for _, one := range got {
				sum += one.off
				most = math.Max(most, one.off)
				foot += one.foot
				worst = math.Max(worst, one.worst)
			}
			if *stat > 0 {
				fmt.Printf("%2d tanks %-9s wrong: mean %.1f%% worst %.1f%%; air under a tank: mean %.1f lines, worst %.0f\n", tanks, kind.name, sum/float64(*stat), most, foot/float64(*stat), worst)
			}
		}
	}
}

// judge: how much of the picture is wrong, and how far the ground seen is
// from each tank's foot (mean, worst), lines.
func judge(want []uint8, pic *o2.Picture, tanks []o2.Char) (float64, [2]float64) {
	have, off := pic.Dirt(), 0
	for at := range want {
		if want[at] != have[at] {
			off++
		}
	}
	var feet [2]float64 // lines of air right under a tank's middle
	for _, tank := range tanks {
		gap := float64(o2.PicH)
		for x := tank.X + 1; x < tank.X+7; x++ {
			y := tank.Y + 8
			for y < o2.PicH && have[y*o2.PicW+x] == 0 {
				y++
			}
			gap = math.Min(gap, float64(y-tank.Y-8))
		}
		feet[0] += gap / float64(len(tanks))
		feet[1] = math.Max(feet[1], gap)
	}
	return 100 * float64(off) / float64(len(want)), feet
}

func show(img *image.RGBA, atX, atY int, one o2scene.Scene, dirt []uint8, tanks []o2.Char, s *sim.Sim, chip bool) {
	lk := o2scene.Looks[one.Look]
	pix := make([]uint8, wide*high)
	for at := range pix {
		pix[at] = lk.Sky
	}
	inner := make([]uint8, len(dirt))
	deep := 0 // the first line under every surface
	for x := 0; x < o2.PicW; x++ {
		for y := o2.PicH - 1; y >= 0; y-- {
			if dirt[y*o2.PicW+x] == 0 {
				deep = max(deep, y+1)
				break
			}
		}
	}
	for at, solid := range dirt {
		inner[at] = lk.Sky
		if solid != 0 {
			inner[at] = lk.Dirt
			if at/o2.PicW >= deep+6 {
				inner[at] = lk.Deep
			}
		}
	}
	for _, tank := range tanks {
		tank.Draw(inner, tank.Ink)
	}
	// the shooter's barrel: a sprite; a shell and a fireball: two more
	shooter := tanks[0]
	angle := float64(s.Tanks[0].Angle) * math.Pi / 180
	dot := func(x, y int, ink uint8, w, h int) {
		for dy := 0; dy < h; dy++ {
			for dx := 0; dx < w; dx++ {
				if x+dx >= 0 && x+dx < o2.PicW && y+dy >= 0 && y+dy < o2.PicH {
					inner[(y+dy)*o2.PicW+x+dx] = ink
				}
			}
		}
	}
	for k := 0.0; k <= 5; k += 0.5 {
		x := float64(shooter.X) + 3.5 + k*math.Cos(angle)
		y := float64(shooter.Y) - k*math.Sin(angle)*1.7
		dot(int(x), int(y)&^1, shooter.Ink, 1, 2)
	}
	for num := range tanks { // a shell on its way
		if num == 1 {
			dot((shooter.X+tanks[1].X)/2, max(4, min(shooter.Y, tanks[1].Y)/2), o2.White, 2, 4)
		}
	}
	if one.Look == 2 || len(tanks) == 2 { // a fireball: a doubled sprite
		ball := [8]uint8{0x3C, 0x7E, 0xFF, 0xFF, 0xFF, 0xFF, 0x7E, 0x3C}
		for y := 0; y < 32; y++ {
			for x := 0; x < 16; x++ {
				if ball[y/4]>>(x/2)&1 != 0 {
					dot(tanks[1].X-4+x, tanks[1].Y-12+y, o2.Red, 1, 1)
				}
			}
		}
	}
	for y := 0; y < o2.PicH; y++ {
		copy(pix[(top+y)*wide+left:], inner[y*o2.PicW:(y+1)*o2.PicW])
	}
	for y := 0; y < o2.BaseH; y++ {
		for x := 0; x < o2.PicW; x++ {
			pix[(top+o2.PicH+y)*wide+left+x] = lk.Deep
		}
	}
	// under the picture the client shows the background alone
	words(pix, 0, shooter.Ink, 0, "THOM")
	words(pix, 0, o2.White, 6, "A45 P320")
	words(pix, 1, o2.Cyan, 0, "MINI MISSILE")
	words(pix, 1, o2.Tan, 13, ">12"[1:])
	for at, ink := range pix {
		rgb := o2.Palette[ink]
		shade := color.RGBA{uint8(rgb >> 16), uint8(rgb >> 8), uint8(rgb), 255}
		for dy := 0; dy < scaY; dy++ {
			for dx := 0; dx < scaleX; dx++ {
				img.SetRGBA(atX+at%wide*scaleX+dx, atY+at/wide*scaY+dy, shade)
			}
		}
	}
	_ = chip
}
