package o2term

import (
	"crypto/sha256"
	"math"
	"sort"
	"strconv"
	"strings"

	"fujibarrage/internal/game"
	"fujibarrage/internal/items"
	"fujibarrage/internal/o2"
	"fujibarrage/internal/project"
	"fujibarrage/internal/proto"
	"fujibarrage/internal/sim"
	"fujibarrage/internal/world"
)

// Shape is the client's field.
func Shape(hz int) project.Caps {
	return project.Caps{FieldW: o2.PicW, FieldH: o2.PicH, Par: o2.Par, Hz: hz, TankW: 8, TankH: 8, Buf: Ring, Slots: 2, Plat: proto.PlatOdyssey2}
}

// look is a round's colours for one viewer: its own tank is white.
type look struct {
	sky, dirt, deep uint8
	seats           [proto.Seats]uint8
}

func lookOf(sky, pal, seat int) (out look) {
	switch sky {
	case proto.SkyPlain, proto.SkyGradient:
		out.sky = o2.DimBlue
	case proto.SkySunset:
		out.sky = o2.DimViolet
	default:
		out.sky = o2.Black
	}
	grounds := [][2]uint8{{o2.Green, o2.DimGreen}, {o2.Tan, o2.Khaki}, {o2.Cyan, o2.DimCyan}, {o2.Grey, o2.Grey}}
	ground := grounds[pal%len(grounds)]
	if sky == proto.SkyCavern {
		ground = [][2]uint8{{o2.Grey, o2.Grey}, {o2.Tan, o2.Khaki}}[pal%2]
	}
	out.dirt, out.deep = ground[0], ground[1]
	var inks []uint8
	for _, ink := range []uint8{o2.Red, o2.Tan, o2.Cyan, o2.Violet, o2.Green, o2.Blue, o2.Grey} {
		if ink != out.dirt && !(ink == o2.Blue && out.sky == o2.DimBlue) && !(ink == o2.Violet && out.sky == o2.DimViolet) {
			inks = append(inks, ink)
		}
	}
	for num := range out.seats {
		out.seats[num] = inks[num%len(inks)]
	}
	if seat >= 0 {
		out.seats[seat] = o2.White
	}
	return
}

// stand is a tank in the world: loose, one on its way down.
type stand struct {
	on, loose bool
	x, y      float64
}

type scene struct {
	ground *world.Terrain
	tanks  [proto.Seats]stand
}

func sceneOf(g *game.Game) (out scene) {
	out.ground = g.Sim.T
	for num, tank := range g.Sim.Tanks {
		if tank != nil && tank.Alive {
			out.tanks[num] = stand{on: true, x: tank.X, y: tank.Y}
		}
	}
	return
}

func before(shot *game.Shot) (out scene) {
	out.ground = shot.Pre
	for num := range out.tanks {
		on, x, y := shot.Before(num)
		out.tanks[num] = stand{on: on, x: x, y: y}
	}
	return
}

// picture is a scene fitted to the chip, and each seat's tank in it.
type picture struct {
	o2.Picture
	seats [proto.Seats]int // the place in Tanks, -1: none
}

type fits struct {
	have map[[32]byte]*picture
	keys [][32]byte
}

const fitsMost = 48

// place is where a tank's character goes.
func place(caps project.Caps, ground *world.Terrain, tank stand) o2.Char {
	foot := caps.TankY(ground, tank.x, tank.y)
	if tank.loose {
		foot = caps.IY(tank.y)
	}
	return o2.TankChar(caps.IX(tank.x), foot, 0)
}

// fit is a scene's picture (some 40 ms, unless it was made before).
func (f *fits) fit(caps project.Caps, one *scene) *picture {
	want := make([]uint8, o2.PicW*o2.PicH)
	for x := 0; x < o2.PicW; x++ {
		for y, solid := range caps.Column(one.ground, x) {
			if solid {
				want[y*o2.PicW+x] = 1
			}
		}
	}
	pic := &picture{}
	var tanks []o2.Char
	for num, tank := range one.tanks {
		pic.seats[num] = -1
		if !tank.on {
			continue
		}
		pic.seats[num] = len(tanks)
		tanks = append(tanks, place(caps, one.ground, tank))
		if !tank.loose {
			settle(want, tanks[len(tanks)-1])
		}
	}
	sum := sha256.New()
	sum.Write(want)
	for _, ch := range tanks {
		sum.Write([]byte{byte(ch.X), byte(ch.Y)})
	}
	var key [32]byte
	sum.Sum(key[:0])
	if have := f.have[key]; have != nil {
		out := *have
		out.seats = pic.seats
		return &out
	}
	pic.Picture = o2.Fit(want, tanks)
	if f.have == nil {
		f.have = map[[32]byte]*picture{}
	}
	if len(f.keys) >= fitsMost {
		delete(f.have, f.keys[0])
		f.keys = f.keys[1:]
	}
	f.have[key] = pic
	f.keys = append(f.keys, key)
	return pic
}

// settle makes a tank's place in the wanted field: air where it is, ground
// under all of it.
func settle(want []uint8, tank o2.Char) {
	foot := tank.Y + 8
	for x := tank.X; x < tank.X+8; x++ {
		for y := max(tank.Y-2, 0); y < foot && y < o2.PicH; y++ {
			want[y*o2.PicW+x] = 0
		}
		for y := foot; y < min(foot+6, o2.PicH); y++ {
			want[y*o2.PicW+x] = 1
		}
	}
}

// screen is a picture in a look, no words and no sprites.
func (l look) screen(pic *picture) *o2.Screen {
	scr := o2.NewScreen()
	scr.Pic = pic.Picture
	scr.Sky, scr.Dirt, scr.Deep = l.sky, l.dirt, l.deep
	scr.Pic.Tanks = append([]o2.Char(nil), pic.Tanks...)
	for seat, at := range pic.seats {
		if at >= 0 {
			scr.Pic.Tanks[at].Ink = l.seats[seat]
		}
	}
	return scr
}

// ---- a shot ---------------------------------------------------------------

// step is something at a frame of a shot.
type step struct {
	frame, order int
	do           func(t *ops)
}

type timeline struct {
	steps []step
}

func (l *timeline) at(frame int, do func(t *ops)) {
	l.steps = append(l.steps, step{max(frame, 0), len(l.steps), do})
}

// play writes the steps out, the waits between them.
func (l *timeline) play(t *ops) {
	sort.SliceStable(l.steps, func(i, j int) bool {
		a, b := l.steps[i], l.steps[j]
		return a.frame < b.frame || a.frame == b.frame && a.order < b.order
	})
	now := 0
	for _, one := range l.steps {
		size := len(t.out)
		if one.frame > now {
			t.wait(one.frame - now)
			mark := len(t.out)
			one.do(t)
			if len(t.out) == mark { // nothing came of it: no wait either
				t.out = t.out[:size]
				continue
			}
			now = one.frame
			continue
		}
		one.do(t)
	}
}

// change is something that alters the scene: light, only a falling tank's
// place.
type change struct {
	frame int
	light bool
	do    func(*scene)
}

const (
	heavyGap = 10 // frames from a new picture to the next
	lightGap = 3
	sayFor   = 26 // frames a line stands before the next takes its place
)

// film is what a shot looks like. It takes some 40 ms a picture, so it is
// made away from the room's lock: it uses nothing that changes.
type film struct {
	timeline
	end int
}

type cast struct {
	names  [proto.Seats]string
	look   look
	header func(seat, angle int) [Cols]o2.Letter
}

// wrap cuts a phrase into rows of at most Cols letters.
func wrap(text string) (out []string) {
	line := ""
	for _, word := range strings.Fields(text) {
		for len(word) > Cols {
			if line != "" {
				out, line = append(out, line), ""
			}
			out, word = append(out, word[:Cols]), word[Cols:]
		}
		if line != "" && len(line)+1+len(word) > Cols {
			out, line = append(out, line), ""
		}
		if line != "" {
			line += " "
		}
		line += word
	}
	if line != "" {
		out = append(out, line)
	}
	return
}

func makeFilm(shot *sim.Log, now scene, caps project.Caps, who cast, cache *fits) *film {
	fm := &film{end: int(math.Ceil(shot.End * float64(caps.Hz)))}
	frame := func(sec float64) int { return int(math.Round(sec * float64(caps.Hz))) }
	now.ground = now.ground.Clone()
	var changes []change

	evs := append([]sim.Ev(nil), shot.Evs...)
	sort.SliceStable(evs, func(i, j int) bool { return evs[i].T < evs[j].T })

	// the second row of words: phrases, then who was hurt
	said := 0
	say := func(at int, ink uint8, text string) {
		at = max(at, said)
		said = at + sayFor
		row := empty()
		letters(&row, (Cols-len(text)+1)/2, ink, text)
		fm.at(at, func(t *ops) { t.row(1, &t.words[1], row, 0) })
	}
	free := [2]int{}
	boom := 0 // the fireball's sprite is free from then on
	for num := range evs {
		ev := evs[num]
		at, dur := frame(ev.T), max(frame(ev.T+ev.Dur)-frame(ev.T), 0)
		cx, cy := int(math.Floor(caps.X(ev.X))), int(math.Floor(caps.Y(ev.Y)))
		switch ev.Op {
		case proto.OpArc:
			tol := 0.6
			if ev.Trk.Style == proto.StRoller || ev.Trk.Style == proto.StDigger {
				tol = 2
			}
			legs, from, to := caps.Flight(ev.Trk, tol)
			slot := -1
			for one, when := range free {
				if when <= from {
					slot = one
					break
				}
			}
			if len(legs) == 0 || slot < 0 {
				break
			}
			free[slot] = to + 1
			ink := uint8(o2.White)
			if ev.Trk.Style == proto.StDigger {
				ink = o2.Tan
			}
			for _, leg := range legs {
				fm.fly(slot, ink, leg)
			}
		case proto.OpExplode:
			fm.boom(at, max(dur, 10), cx, cy, caps.X(ev.R), ev.Kind)
			boom = at + max(dur, 10) + 4
			if ev.Kind == proto.ExNuke {
				fm.flash(at, 3)
			}
		case proto.OpFlash:
			fm.flash(at, min(max(dur, 2), 6))
		case proto.OpBeam:
			slot := 0
			if free[0] > at {
				slot = 1
			}
			steps := 6
			leg := project.Leg{At: at, N: steps}
			leg.X, leg.Y = int32(caps.X(ev.X)*4096), int32(caps.Y(ev.Y)*4096)
			leg.VX = int32((caps.X(ev.X1) - caps.X(ev.X)) * 4096 / float64(steps))
			leg.VY = int32((caps.Y(ev.Y1) - caps.Y(ev.Y)) * 4096 / float64(steps))
			fm.fly(slot, o2.Red, leg)
			free[slot] = max(free[slot], at+steps+1)
		case proto.OpFlow:
			if ev.Kind != proto.FlowFire || len(ev.Cells) == 0 {
				break
			}
			last := at + dur + frame(ev.Hold)
			for when, turn := at, 0; when < last; when, turn = when+5, turn+1 {
				reach := len(ev.Cells)
				if dur > 0 && when < at+dur {
					reach = max((when-at)*len(ev.Cells)/dur, 1)
				}
				cell := ev.Cells[turn*37%reach]
				x, y := caps.IX(float64(cell.X))-4, caps.IY(float64(cell.Y))-14
				flame := ShapeFlame1 + turn&1
				ink := []uint8{o2.Red, o2.Tan}[turn&1]
				if when >= boom {
					fm.at(when, func(t *ops) { t.show(o2.SpBoom, x, y, false, ink, flame) })
				}
			}
			fm.at(last, func(t *ops) { t.hide(o2.SpBoom) })
		case proto.OpSettle:
			when := at + dur
			changes = append(changes, change{when, false, func(one *scene) {
				n := ev.Span.X1 - ev.Span.X0
				for i := 0; i < n; i++ {
					copy(one.ground.Col(ev.Span.X0+i), ev.Cols[i*world.H:(i+1)*world.H])
				}
			}})
		case proto.OpFall:
			seat := ev.Seat
			from := -1.0
			for step := 0; step < dur; step += lightGap {
				part := float64(step) / float64(dur)
				changes = append(changes, change{at + step, true, func(one *scene) {
					tank := &one.tanks[seat]
					if from < 0 {
						from = tank.y
					}
					tank.loose = true
					tank.y = from + (ev.Y-from)*part
				}})
			}
			changes = append(changes, change{at + dur, false, func(one *scene) {
				tank := &one.tanks[seat]
				tank.loose, tank.x, tank.y = false, ev.X, ev.Y
			}})
		case proto.OpDeath:
			seat := ev.Seat
			changes = append(changes, change{at, false, func(one *scene) { one.tanks[seat].on = false }})
			fm.at(at, func(t *ops) { t.hide(o2.SpBarrel) })
			say(at, who.look.seats[seat], who.names[seat]+" IS OUT")
		case proto.OpDamage:
			if ev.A > 0 && ev.B > 0 {
				say(at, who.look.seats[ev.Seat], who.names[ev.Seat]+" -"+strconv.Itoa(ev.A))
			}
		case proto.OpTalk:
			rows := wrap(ev.Text)
			for _, text := range rows {
				said = max(said-6, 0)
				say(at, who.look.seats[ev.Seat], text)
				said = max(said, at+max(sayFor, dur/len(rows)))
			}
		case proto.OpSound:
			cue := byte(ev.Kind)
			if cue < NCues {
				fm.at(at, func(t *ops) { t.op(OpSound, cue) })
			}
		case proto.OpFire:
			head := who.header(ev.Seat, ev.A)
			fm.at(at, func(t *ops) { t.row(0, &t.words[0], head, 0) })
			said = max(said, at)
			ink := who.look.seats[ev.Seat]
			name := items.All[ev.Kind].Name
			say(at, ink, name[:min(len(name), Cols)])
		}
	}
	fm.scenes(changes, &now, caps, who.look, cache)
	fm.end = max(fm.end, min(said, fm.end+2*sayFor))
	fm.at(fm.end, func(t *ops) {
		t.hide(o2.SpBoom)
		t.hide(o2.SpShell)
		t.hide(o2.SpShell2)
	})
	return fm
}

// scenes makes the pictures the changes call for.
func (fm *film) scenes(changes []change, now *scene, caps project.Caps, colours look, cache *fits) {
	sort.SliceStable(changes, func(i, j int) bool { return changes[i].frame < changes[j].frame })
	pic := cache.fit(caps, now)
	last := -heavyGap
	for num := 0; num < len(changes); {
		light := true
		when := max(changes[num].frame, last+lightGap)
		next := num
		for ; next < len(changes) && changes[next].frame <= when; next++ {
			if !changes[next].light && light {
				light = false
				when = max(when, last+heavyGap)
			}
			changes[next].do(now)
		}
		num = next
		if light {
			moved := *pic
			moved.Tanks = append([]o2.Char(nil), pic.Tanks...)
			for seat, at := range pic.seats {
				if at >= 0 && now.tanks[seat].loose {
					moved.Tanks[at] = place(caps, now.ground, now.tanks[seat])
				}
			}
			pic = &moved
		} else {
			pic = cache.fit(caps, now)
		}
		last = when
		scr := colours.screen(pic)
		fm.at(when, func(t *ops) { t.picture(space(scr, caps.Hz == 50)) })
		fm.end = max(fm.end, when)
	}
}

const legMost = 250 // frames of an OpFly

func (fm *film) fly(slot int, ink uint8, leg project.Leg) {
	at, left, arc := leg.At, leg.N, leg.Arc
	for {
		steps := min(left, legMost)
		body := []byte{byte(slot)}
		for _, axis := range [2][3]int32{{arc.X, arc.VX, arc.AX}, {arc.Y, arc.VY, arc.AY}} {
			body = append(body, byte(axis[0]), byte(axis[0]>>8), byte(axis[0]>>16),
				byte(axis[1]), byte(axis[1]>>8), byte(axis[1]>>16), byte(axis[2]), byte(axis[2]>>8))
		}
		body = append(body, byte(steps+1), ink&7<<3)
		fm.at(at, func(t *ops) {
			t.op(OpFly, body...)
			t.sprites[o2.SpShell+slot] = [4]int{unknown, unknown, unknown, unknown}
		})
		left -= steps
		if left <= 0 {
			return
		}
		for num := 0; num < steps; num++ {
			arc.Step()
		}
		at += steps
	}
}

// boom is a fireball: it grows, breaks up and goes.
func (fm *film) boom(at, frames, cx, cy int, radius float64, kind int) {
	inks := []uint8{o2.White, o2.Tan, o2.Red, o2.Grey}
	if kind == proto.ExClear {
		inks = []uint8{o2.Grey, o2.Grey, o2.Tan, o2.Grey}
	} else if kind == proto.ExPlasma {
		inks = []uint8{o2.White, o2.Cyan, o2.Violet, o2.Blue}
	}
	big := radius > 5
	x, y := cx-4, cy-8
	if big {
		x, y = cx-8, cy-16
	}
	x = min(max(x, -8), o2.PicW)
	for num, shape := range []int{ShapeBoom1, ShapeBoom2, ShapeBoom3, ShapeBoom4} {
		if num == 2 && radius <= 3 {
			continue
		}
		ink := inks[num]
		fm.at(at+frames*num/4, func(t *ops) { t.show(o2.SpBoom, x, y, big, ink, shape) })
	}
	fm.at(at+frames, func(t *ops) { t.hide(o2.SpBoom) })
}

// flash lights the sky.
func (fm *film) flash(at, frames int) {
	var was []int
	fm.at(at, func(t *ops) {
		was = nil
		want := [PicSpace]byte{}
		for at := range want {
			want[at] = byte(max(t.space[at], 0))
		}
		first := int(want[AtBegin+1]) - (BandEndAt - 16) // the first band in use
		for _, at := range append([]int{AtFirst + 1}, bandColours(first, want)...) {
			was = append(was, at, int(want[at]))
			load := at < 16 && at&3 == 1 && want[at+1] > 1
			want[at] = want[at]&0x47 | o2.Silver<<3
			if load { // (its grid hides in the sky)
				want[at] = o2.Silver<<3 | o2.Silver
			}
		}
		t.picture(want)
	})
	fm.at(at+frames, func(t *ops) {
		want := [PicSpace]byte{}
		for at := range want {
			want[at] = byte(max(t.space[at], 0))
		}
		for num := 0; num < len(was); num += 2 {
			if want[was[num]]>>3&7 == o2.Silver { // (no new picture came meanwhile)
				want[was[num]] = byte(was[num+1])
			}
		}
		t.picture(want)
	})
}

// bandColours is where the field's bands have their colours.
func bandColours(first int, tab [PicSpace]byte) (out []int) {
	for at := max(first, 0); at < 16; at += 4 {
		out = append(out, at+1)
		if tab[at+2] > 1 { // a load: what it hides itself in, then its own
			out = append(out, at+2)
		}
	}
	return
}
