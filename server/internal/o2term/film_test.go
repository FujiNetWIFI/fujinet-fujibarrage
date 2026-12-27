package o2term

import (
	"fmt"
	"math/rand/v2"
	"testing"

	"fujibarrage/internal/bot"
	"fujibarrage/internal/o2"
	"fujibarrage/internal/proto"
	"fujibarrage/internal/sim"
	"fujibarrage/internal/world"
)

func sceneFrom(s *sim.Sim) (out scene) {
	out.ground = s.T.Clone()
	for num, tank := range s.Tanks {
		if tank != nil && tank.Alive {
			out.tanks[num] = stand{on: true, x: tank.X, y: tank.Y}
		}
	}
	return
}

// play has a console play ops as the stream would bring them.
func playOps(t *testing.T, con *Console, out []byte, frames int) {
	t.Helper()
	at := 0
	for num := 0; num < frames || at < len(out) || con.Used != con.Have || con.left > 0; num++ {
		if num > 20000 {
			t.Fatal("it never ends")
		}
		for at < len(out) && con.Have-con.Used < Window {
			con.Frame(CSStream, []byte{con.Epoch, con.Have, out[at]})
			at++
		}
		if err := con.Step(); err != nil {
			t.Fatal(err)
		}
	}
}

// All 33 weapons, three fields each: when a film is over the console shows
// the field the shot left, byte for byte what it would be sent afresh, and
// nothing is left in the air.
func TestFilms(t *testing.T) {
	for weapon := 0; weapon < proto.NWeapons; weapon++ {
		t.Run(fmt.Sprint(weapon), func(t *testing.T) {
			t.Parallel()
			for seed := uint64(1); seed <= 3; seed++ {
				oneFilm(t, weapon, seed, []int{60, 50}[seed%2])
			}
		})
	}
}

func oneFilm(t *testing.T, weapon int, seed uint64, hz int) {
	rng := rand.New(rand.NewPCG(seed, 99))
	s := &sim.Sim{T: world.Generate(world.Params{Bumpiness: 20, Slope: 20}, rng, true), Rng: rng,
		S: sim.Settings{Gravity: 0.2, Wind: float64(rng.IntN(60) - 30), Tunnel: true, TanksFall: true,
			ImpactDamage: true, Scale: 1, Borders: 150, Wall: proto.WallNone}}
	order := rng.Perm(proto.Seats)
	inv := [proto.NItems]int{}
	for num := range inv {
		inv[num] = 9
	}
	for num := range s.Tanks {
		s.Tanks[num] = &sim.Tank{Seat: num, Energy: 100, Alive: true, Shield: proto.INone, Angle: 90}
	}
	s.Place(order)
	seat := order[0]
	mem := bot.Memory{Target: -1, RoundTier: proto.TierSniper}
	shot := bot.Aim(s, &bot.Seat{Seat: seat, Tier: proto.TierSniper, Inv: &inv, Mem: &mem}, rng)
	shot.Weapon = weapon
	shot.Talk = "TAKE THAT!"
	first := sceneFrom(s)
	log := s.Resolve([]sim.Shot{shot}, false)
	after := sceneFrom(s)
	caps := Shape(hz)
	who := cast{look: lookOf(proto.SkyStars, int(seed), seat)}
	for num := range who.names {
		who.names[num] = fmt.Sprintf("TANK%d", num)
	}
	who.header = func(at, angle int) [Cols]o2.Letter { return header(who.names[at], o2.White, angle, 5) }
	cache := &fits{}
	film := makeFilm(log, first, caps, who, cache)
	term := &ops{}
	term.forget()
	term.setMode(ModeField)
	term.picture(space(who.look.screen(cache.fit(caps, &first)), hz == 50))
	film.play(term)
	con := NewConsole(3)
	playOps(t, con, term.out, 0)
	fresh := &ops{}
	fresh.forget()
	fresh.setMode(ModeField)
	fresh.picture(space(who.look.screen(cache.fit(caps, &after)), hz == 50))
	want := NewConsole(3)
	playOps(t, want, fresh.out, 0)
	want.Words = con.Words
	for num := 1; num < o2.NSprites; num++ {
		want.Sprites[num] = [4]int{0xF8, 0, 0, 0}
	}
	if diff := Differ(con, want); diff != "" {
		t.Errorf("weapon %d seed %d: %s", weapon, seed, diff)
	}
	t.Logf("weapon %d seed %d: %d bytes, %d frames", weapon, seed, len(term.out), film.end)
}

// A shell's place is 24 bits: 4096 pixels away it would be seen again. The
// highest there is, full power in the least gravity, stays well below that.
func TestHighest(t *testing.T) {
	caps := Shape(60)
	for _, angle := range []int{90, 80, 45, 0} {
		rng := rand.New(rand.NewPCG(1, 1))
		s := &sim.Sim{T: world.New(), Rng: rng, S: sim.Settings{Gravity: 0.05, Scale: 1, Borders: 150, Wind: 200, Wall: proto.WallNone}}
		s.Tanks[0] = &sim.Tank{Energy: 100, Alive: true, Shield: proto.INone, X: 500, Y: 300}
		log := s.Resolve([]sim.Shot{{Power: 1000, Angle: angle, Guide: proto.INone, Target: -1}}, false)
		low, wide := 0.0, 0.0
		for _, tr := range log.Evs {
			if tr.Trk == nil {
				continue
			}
			for _, pt := range tr.Trk.Pts {
				low, wide = min(low, caps.Y(pt.Y)), max(wide, caps.X(pt.X), -caps.X(pt.X))
			}
		}
		t.Logf("angle %d: up to row %.0f, out to column %.0f", angle, low, wide)
		if low < -3800 || wide > 3800 {
			t.Errorf("angle %d: row %.0f, column %.0f", angle, low, wide)
		}
	}
}
