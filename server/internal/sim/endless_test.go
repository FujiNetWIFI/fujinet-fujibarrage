package sim

import (
	"testing"

	"fujibarrage/internal/items"
	"fujibarrage/internal/proto"
)

// bomblet flies one cluster bomblet from (x, 60), pushed sideways by ax,
// over seat 1's deflector near the right wall: once, it was juggled up and
// down there until MaxTime and never burst (a 5200 player's round, 2026-12).
func bomblet(wall int, ax, x, vx float64) (*Sim, *Log, *cluster) {
	s := flat()
	s.S.Wall = wall
	s.Tanks[1].X = 604
	s.Tanks[1].Shield, s.Tanks[1].ShieldHP = proto.IDeflector, 55
	s.log = &Log{}
	s.now = 0
	for _, t := range s.Tanks {
		if t != nil {
			t.lift, t.liftAt, t.lastBy = 1000, 0, -1
		}
	}
	g := &cluster{left: 1, x: 600, y: ground - 10, r: 40, mult: 2, seat: 0}
	p := &shell{x: x, y: 60, vx: vx, seat: 0, w: proto.IClusterBomb,
		it: &items.Item{B: items.BBlast, R: 15, Mult: 1}, ax: ax, grp: g, guide: proto.INone}
	p.trk = s.newTrack(proto.StBomblet, 0, p.x, p.y)
	s.shells = []*shell{p}
	s.run()
	s.aftermath()
	s.log.End = s.now
	return s, s.log, g
}

func TestNoEndlessBomblet(t *testing.T) {
	for _, wall := range []int{proto.WallNone, proto.WallRubber, proto.WallPadded, proto.WallSpring} {
		for _, ax := range []float64{-200, 0, 100, 200} {
			for _, x := range []float64{590, 625, 638} {
				s, lg, g := bomblet(wall, ax, x, 0)
				if len(s.shells) > 0 || lg.End > FlightMax+5 {
					t.Errorf("wall %d ax %.0f x %.0f: still flying at %.1f s", wall, ax, x, lg.End)
				}
				if g.left != 0 {
					t.Errorf("wall %d ax %.0f x %.0f: the cluster's last blast never came", wall, ax, x)
				}
				if n := len(evs(lg, proto.OpExplode)); n < 2 {
					t.Errorf("wall %d ax %.0f x %.0f: %d blasts, want the bomblet's and the cluster's", wall, ax, x, n)
				}
				bounces := 0
				for _, e := range evs(lg, proto.OpSound) {
					if e.Kind == proto.SndBounce {
						bounces++
					}
				}
				if bounces > 20 {
					t.Errorf("wall %d ax %.0f x %.0f: %d wall bounces (pinned to the wall?)", wall, ax, x, bounces)
				}
			}
		}
	}
}

// A deflector's lift events are a few a second, not one a step.
func TestLiftEventsSparse(t *testing.T) {
	_, lg, _ := bomblet(proto.WallRubber, 0, 604, 0)
	lifts := 0
	for _, e := range evs(lg, proto.OpShield) {
		if e.Kind == proto.ShLift {
			lifts++
		}
	}
	if lifts == 0 {
		t.Fatal("no lift at all")
	}
	if max := int(lg.End/liftEvery) + 1; lifts > max {
		t.Errorf("%d lift events in %.1f s, want at most %d", lifts, lg.End, max)
	}
}

// A shell flying past FlightMax bursts where it is (here: tossed up and
// down off a spring floor between two walls, never meeting dirt).
func TestFuseBurnsOut(t *testing.T) {
	s := flat()
	for x := 0; x < 640; x++ {
		for y := ground; y < 400; y++ {
			s.T.Set(x, y, false)
		}
	}
	s.S.Wall = proto.WallSpring
	s.S.Gravity = 0
	s.Tanks[0].Y, s.Tanks[1].Y = 399, 399
	s.Tanks[0].Alive, s.Tanks[1].Alive = false, false
	lg := s.dropV(proto.IMissile, 320, 200, 0, 300)
	t.Logf("ended at %.2f s", lg.End)
	if lg.End > FlightMax+3 || lg.End < FlightMax {
		t.Errorf("ended at %.1f s, want the fuse at %.0f s", lg.End, FlightMax)
	}
	if len(evs(lg, proto.OpExplode)) == 0 {
		t.Error("it never burst")
	}
}
