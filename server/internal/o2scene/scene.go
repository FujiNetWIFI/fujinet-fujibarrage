// Package o2scene makes fields to try the Odyssey 2's screen on.
package o2scene

import (
	"math/rand/v2"

	"fujibarrage/internal/o2"
	"fujibarrage/internal/project"
	"fujibarrage/internal/proto"
	"fujibarrage/internal/sim"
	"fujibarrage/internal/world"
)

// Look is a round's colours.
type Look struct {
	Sky, Dirt, Deep uint8
	Seats           [10]uint8
}

var Looks = []Look{
	{o2.DimBlue, o2.Green, o2.DimGreen, [10]uint8{o2.Red, o2.White, o2.Tan, o2.Violet, o2.Cyan, o2.Blue, o2.Grey, o2.Red, o2.White, o2.Tan}},
	{o2.Black, o2.Tan, o2.Khaki, [10]uint8{o2.Red, o2.White, o2.Green, o2.Violet, o2.Cyan, o2.Blue, o2.Grey, o2.Red, o2.White, o2.Green}},
	{o2.DimViolet, o2.Tan, o2.Khaki, [10]uint8{o2.Red, o2.White, o2.Green, o2.Violet, o2.Cyan, o2.Blue, o2.Grey, o2.Red, o2.White, o2.Green}},
	{o2.Black, o2.Grey, o2.Grey, [10]uint8{o2.Red, o2.White, o2.Green, o2.Violet, o2.Cyan, o2.Blue, o2.Tan, o2.Red, o2.White, o2.Green}},
}

// Scene says what field to make.
type Scene struct {
	Name   string
	Seed   uint64
	Params world.Params
	Tanks  int
	Cuts   int // craters
	Look   int
}

// Caps is the client's field.
var Caps = project.Caps{FieldW: o2.PicW, FieldH: o2.PicH, Par: o2.Par, Hz: 60, TankW: 8, TankH: 8, Buf: 256}

// Build makes the field (a byte a pixel, 1 dirt), the tanks' characters and
// the world they came from.
func Build(one Scene) ([]uint8, []o2.Char, *sim.Sim) {
	rng := rand.New(rand.NewPCG(one.Seed, 99))
	s := &sim.Sim{T: world.Generate(one.Params, rng, true), Rng: rng, S: sim.Settings{Gravity: 0.2, Tunnel: true, TanksFall: true, Scale: 1, Borders: 150}}
	var order []int
	for i := 0; i < one.Tanks; i++ {
		s.Tanks[i] = &sim.Tank{Seat: i, Energy: 100, Alive: true, Shield: proto.INone, Angle: 40 + 10*i}
		order = append(order, i)
	}
	rng.Shuffle(len(order), func(i, j int) { order[i], order[j] = order[j], order[i] })
	s.Place(order)
	for num := 0; num < one.Cuts; num++ {
		x := rng.IntN(world.W)
		y := s.T.SurfaceBelow(x, 0)
		if one.Params.Cavern {
			y = s.T.Floor(x)
		}
		s.T.Settle(s.T.Cut(float64(x), float64(y), float64(10+rng.IntN(30))))
	}
	for _, tank := range s.Tanks { // (they fell)
		if tank != nil {
			tank.Y = float64(s.T.Floor(int(tank.X)))
		}
	}
	want := make([]uint8, o2.PicW*o2.PicH)
	for x := 0; x < o2.PicW; x++ {
		for y, solid := range Caps.Column(s.T, x) {
			if solid {
				want[y*o2.PicW+x] = 1
			}
		}
	}
	var tanks []o2.Char
	for i := 0; i < one.Tanks; i++ {
		tank := s.Tanks[i]
		tanks = append(tanks, o2.TankChar(Caps.IX(tank.X), Caps.TankY(s.T, tank.X, tank.Y), Looks[one.Look].Seats[i]))
	}
	return want, tanks, s
}
