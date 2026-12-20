package game

import (
	"testing"

	"fujibarrage/internal/proto"
)

// botsOnly: a room of n tanks, all bots of tier (the seated person made a
// bot too), at the shop's end.
func botsOnly(seed uint64, set [proto.NSettings]int, tier int) *Game {
	g := New(seed, set, nil)
	g.Join("ME")
	g.start()
	for i := range g.P {
		p := &g.P[i]
		if p.Kind == proto.KindHuman {
			p.Kind, p.Name = proto.KindBot, "MEBOT"
		}
		if p.Kind == proto.KindBot && tier >= 0 {
			p.Tier = tier
		}
	}
	return g
}

// playRound runs the round to its end; the shots it took.
func playRound(g *Game, most int) int {
	shots := 0
	for g.Phase != proto.PhRoundEnd && shots < most {
		if g.Phase == proto.PhShot {
			shots++
			g.afterShot()
			continue
		}
		g.Advance(1)
	}
	return shots
}

// Two Deadeyes behind shields with nothing but Mini Missiles: every hit
// meets a shield, nobody loses energy, so the round ends after CalmTurns
// shots each, a draw they share (a 5200 player watched one go on and on).
func TestShieldedBotsDraw(t *testing.T) {
	for _, mode := range []int{proto.ModeSequential, proto.ModeSynchronous, proto.ModeSimultaneous} {
		for _, sh := range []int{proto.IShield, proto.IHeavyShield, proto.ISuperDeflector} {
			set := Defaults()
			set[proto.SetTanks] = 0 // two
			set[proto.SetWalls] = proto.WallNone
			set[proto.SetMode] = mode
			g := botsOnly(3, set, proto.TierDeadeye)
			for i := range g.P {
				if g.P[i].Kind == proto.KindBot {
					g.P[i].Inv = [proto.NItems]int{proto.IBattery: 10}
					g.P[i].Inv[sh] = 6
				}
			}
			g.endShop()
			for i := range g.P {
				if g.tank(i) != nil {
					g.raise(i, sh)
				}
			}
			shots := playRound(g, 400)
			live := g.alive()
			t.Logf("mode %d shield %2d: round over after %d shots, %d alive, calm %d", mode, sh, shots, len(live), g.calm)
			if g.Phase != proto.PhRoundEnd {
				t.Fatalf("mode %d shield %d: still going after %d shots", mode, sh, shots)
			}
			if len(live) == 2 {
				if g.Result != proto.NoSeat {
					t.Errorf("a draw named seat %d", g.Result)
				}
				for _, i := range live {
					if g.P[i].Wins != 1 {
						t.Errorf("survivor %d has %d wins, want 1", i, g.P[i].Wins)
					}
				}
				most := StillTurns*2 + 2
				if sh != proto.ISuperDeflector { // a ring stops every shell: nothing gets through
					most = CalmTurns*2 + 2
				}
				if shots > most {
					t.Errorf("mode %d shield %d: a draw only after %d shots", mode, sh, shots)
				}
			}
		}
	}
}

// The counters: a hurt tank resets calm, a death both; a volley counts
// each shot.
func TestStallCounts(t *testing.T) {
	g := botsOnly(5, Defaults(), proto.TierRookie)
	g.endShop()
	shot := &Shot{}
	for i := range g.P {
		if tk := g.tank(i); tk != nil {
			shot.before[i] = snap{alive: true, energy: tk.Energy}
		}
	}
	live := len(g.alive())
	for k := 0; k < CalmTurns*live-1; k++ {
		g.progress(shot, 1)
	}
	if g.stalled() {
		t.Fatalf("stalled at %d shots", g.calm)
	}
	g.progress(shot, 1)
	if !g.stalled() {
		t.Fatalf("not stalled at %d calm shots", g.calm)
	}
	first := g.alive()[0]
	g.tank(first).Energy -= 5
	g.progress(shot, live)
	if g.calm != 0 || g.still != CalmTurns*live+live {
		t.Errorf("after a hurt volley: calm %d still %d", g.calm, g.still)
	}
	g.tank(first).Alive = false
	g.progress(shot, 1)
	if g.calm != 0 || g.still != 0 {
		t.Errorf("after a death: calm %d still %d", g.calm, g.still)
	}
}

// Games of the usual settings against bots end their rounds the usual way:
// one left standing (or none), hardly ever a stall.
func TestUsualRoundsDontStall(t *testing.T) {
	stalls, rounds := 0, 0
	for seed := uint64(1); seed <= 6; seed++ {
		g := botsOnly(seed, Defaults(), -1)
		for r := 0; r < 2; r++ {
			if r > 0 {
				g.enterShop()
			}
			g.endShop()
			shots := playRound(g, 2000)
			rounds++
			if n := len(g.alive()); n > 1 {
				stalls++
				t.Logf("seed %d round %d: a draw of %d after %d shots (calm %d, still %d)", seed, r+1, n, shots, g.calm, g.still)
				for _, i := range g.alive() {
					tk := g.tank(i)
					t.Logf("  seat %d %s energy %.0f shield %d hp %.0f", i, TierNames[g.P[i].Tier], tk.Energy, tk.Shield, tk.ShieldHP)
				}
			}
		}
	}
	t.Logf("%d stalls in %d rounds", stalls, rounds)
	if stalls*6 > rounds {
		t.Errorf("%d of %d rounds stalled", stalls, rounds)
	}
}

// BOT SKILL stays what a CAP_SKILL host set; when the host's client can't
// show it, it goes back to NORMAL in the waiting room.
func TestBotSkillHost(t *testing.T) {
	g := New(1, Defaults(), nil)
	a := g.Join("ANN")
	g.SetSkill(a, true)
	g.Act(a, proto.ActSet, []byte{proto.SetBotSkill, proto.SkillHard})
	b := g.Join("BOB")
	g.SetSkill(b, false)
	if g.Set[proto.SetBotSkill] != proto.SkillHard {
		t.Fatalf("BOT SKILL %d with a CAP_SKILL host", g.Set[proto.SetBotSkill])
	}
	g.Act(a, proto.ActLeave, nil)
	if g.Host != b || g.Set[proto.SetBotSkill] != proto.SkillNormal {
		t.Errorf("host %d, BOT SKILL %d: want BOB hosting at NORMAL", g.Host, g.Set[proto.SetBotSkill])
	}
}
