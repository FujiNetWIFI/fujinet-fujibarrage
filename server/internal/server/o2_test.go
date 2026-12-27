package server

import (
	"bufio"
	"fmt"
	"math/rand/v2"
	"net"
	"strings"
	"testing"
	"time"

	"fujibarrage/internal/o2term"
	"fujibarrage/internal/proto"
)

// o2conn is an Odyssey 2 on the wire.
type o2conn struct {
	t      *testing.T
	nc     net.Conn
	frames chan []byte
	con    *o2term.Console
	seq    byte
	acked  byte
	lose   func() bool // drop a frame on its way here
	sent   time.Time
	told   [3]byte
	ck     *clock
	step   time.Duration // the server's clock a frame
}

func dialO2(t *testing.T, addr string, ck *clock) *o2conn {
	t.Helper()
	nc, err := net.Dial("tcp", addr)
	if err != nil {
		t.Fatal(err)
	}
	c := &o2conn{t: t, nc: nc, frames: make(chan []byte, 1000), ck: ck, step: time.Second / 60}
	t.Cleanup(func() { nc.Close() })
	go func() {
		br := bufio.NewReader(nc)
		var buf []byte
		for {
			one, err := br.ReadByte()
			if err != nil {
				close(c.frames)
				return
			}
			if one != 0 {
				buf = append(buf, one)
				continue
			}
			raw, ok := proto.COBSDecode(buf)
			buf = buf[:0]
			if ok {
				c.frames <- raw
			}
		}
	}()
	return c
}

func (c *o2conn) hello(epoch byte, room, name string) {
	p := make([]byte, proto.HelloLen)
	p[0] = proto.Version
	copy(p[proto.HRoom:], room)
	copy(p[proto.HName:], name)
	p[proto.HFieldW], p[proto.HFieldH], p[proto.HPar], p[proto.HHz] = 160, 144, 109, 60
	p[proto.HTankW], p[proto.HTankH], p[proto.HBuf], p[proto.HBands] = 8, 8, 128, epoch
	p[proto.HPlat] = proto.PlatOdyssey2
	c.con = o2term.NewConsole(epoch)
	c.nc.Write(proto.Frame(proto.SCHello, p))
}

func (c *o2conn) act(args ...byte) {
	c.seq++
	if c.seq == 0 {
		c.seq++
	}
	frame := proto.Frame(proto.SCAct, append([]byte{c.seq}, args...))
	c.nc.Write(frame)
	for try := 0; try < 4000 && c.acked != c.seq; try++ {
		c.frame()
		if try%200 == 199 {
			c.nc.Write(frame)
		}
	}
	if c.acked != c.seq {
		c.t.Fatalf("action % x was not acknowledged", args)
	}
}

func (c *o2conn) key(keys ...int) {
	for _, key := range keys {
		c.act(o2term.ActKey, byte(key))
	}
}

// frame is one of the console's.
func (c *o2conn) frame() {
	c.t.Helper()
	for more := true; more; {
		select {
		case raw, ok := <-c.frames:
			if !ok {
				c.t.Fatal("the server hung up")
			}
			if c.lose != nil && c.lose() {
				continue
			}
			typ, p, ok := proto.Unframe(raw)
			if !ok {
				c.t.Fatal("a bad frame")
			}
			if typ == proto.CSCommit && len(p) > 0 && p[0] != 0 {
				c.acked = p[0]
			} else {
				c.con.Frame(typ, p)
			}
		case <-time.After(400 * time.Microsecond):
			more = false
		}
	}
	if err := c.con.Step(); err != nil {
		c.t.Fatal(err)
	}
	now := [3]byte{c.con.Epoch, c.con.Used, c.con.Have}
	if now != c.told && time.Since(c.sent) > 2*time.Millisecond || time.Since(c.sent) > 200*time.Millisecond || c.con.Gap && time.Since(c.sent) > 20*time.Millisecond {
		c.told, c.sent = now, time.Now()
		c.nc.Write(proto.Frame(o2term.SCStream, c.con.Report(false)))
	}
	c.ck.add(c.step)
}

func (c *o2conn) until(what string, ok func() bool) {
	c.t.Helper()
	for try := 0; try < 6000; try++ {
		if ok() {
			return
		}
		c.frame()
	}
	c.t.Fatalf("no %s: mode %d\n%s", what, c.con.Mode, strings.Join(c.con.Lines(), "\n"))
}

func (c *o2conn) says(text string) bool {
	return strings.Contains(strings.Join(c.con.Lines(), "\n"), text)
}

// A person on an Odyssey 2 gives a name, picks a room, changes a setting,
// shops and plays a game against bots to its end. After every shot what the
// console holds is what a console that comes now is sent.
func TestO2Game(t *testing.T) {
	again, rewind := o2term.Again, o2term.Rewind
	o2term.Again, o2term.Rewind = 30*time.Millisecond, 10*time.Millisecond
	t.Cleanup(func() { o2term.Again, o2term.Rewind = again, rewind }) // (after the parallel ones)
	for _, lossy := range []bool{false, true} {
		t.Run(fmt.Sprintf("lossy=%v", lossy), func(t *testing.T) {
			t.Parallel()
			o2game(t, lossy)
		})
	}
}

func o2game(t *testing.T, lossy bool) {
	s, ck, addr := serve(t)
	c := dialO2(t, addr, ck)
	if lossy {
		rng := rand.New(rand.NewPCG(5, 6))
		c.lose = func() bool { return rng.IntN(20) == 0 }
	}
	c.hello(9, "", "")
	c.until("question", func() bool { return c.says("YOUR NAME?") })
	for _, letter := range "ODY2" {
		c.key(strings.IndexRune(o2term.Letters, letter))
	}
	c.key(47)
	c.until("list", func() bool { return c.says("PICK A ROOM") && c.says("OPEN RANGE") })
	if !strings.HasPrefix(c.con.Keep, "ODY2\x00\x00\x00\x00\x00") {
		t.Fatalf("the name to keep: %q", c.con.Keep)
	}
	c.key(o2term.KeyDown, o2term.KeyUp, o2term.KeyFire)
	c.until("room", func() bool { return c.says("FIRE:START") && c.says("ODY2") })
	c.key(25)
	c.until("settings", func() bool { return c.says("SETTINGS") })
	r := s.Room("room1")
	r.mu.Lock()
	r.g.Set[proto.SetRounds] = 1
	r.g.Set[proto.SetTimer] = 4
	r.g.Set[proto.SetBotSkill] = 0 // (the softest: we live to shoot)
	r.mu.Unlock()
	c.key(o2term.KeyDown, o2term.KeyRight, o2term.KeyFire)
	r.mu.Lock()
	if r.g.Set[proto.SetBumpiness] != 5 {
		t.Fatalf("bumpiness %d", r.g.Set[proto.SetBumpiness])
	}
	r.mu.Unlock()
	c.key(o2term.KeyFire)
	c.until("shop", func() bool { return c.says("$200000") && c.says("MISSILE") })
	c.key(o2term.KeyRight, o2term.KeyDown, o2term.KeyRight, 28)
	c.until("jump", func() bool { return c.says("GOT") })
	c.key(47)
	shots, mine, checked := 0, 0, 0
	last := byte(0)
	r.mu.Lock()
	last = r.g.SID
	r.mu.Unlock()
	for try := 0; try < 200000; try++ {
		c.frame()
		r.mu.Lock()
		phase, sid := r.g.Phase, r.g.SID
		seat := r.g.SeatOf("ODY2")
		waiting := r.g.P[seat].Played == sid
		r.mu.Unlock()
		if phase == proto.PhGameOver {
			break
		}
		if sid != last {
			last = sid
			shots++
		}
		if c.con.Mode == o2term.ModeField && c.con.Aim != nil && phase == proto.PhAim && waiting {
			o2check(t, s, r, c)
			checked++
			mine++
			switch mine % 4 {
			case 1: // the weapons, and out again with the next one
				c.key(17)
				c.until("weapons", func() bool { return c.says("WEAPONS") })
				c.key(o2term.KeyDown, o2term.KeyFire)
				c.until("the aim", func() bool { return c.con.Mode == o2term.ModeField && c.con.Aim != nil })
			case 2:
				c.act(proto.ActAim, 40, 0x2C, 1)
			}
			c.act(proto.ActFire, byte(30+mine*17%120), byte(200+mine*30), 1)
			c.con.Aim = nil
		}
	}
	c.until("the end", func() bool { return c.says("GAME OVER") })
	if shots < 5 || checked < 3 {
		t.Fatalf("%d shots, %d checked", shots, checked)
	}
	t.Logf("%d shots, %d of them ours; %d ops, the longest %d", shots, mine, c.con.Ops, c.con.Largest)
	c.key(o2term.KeyClear)
	c.until("question", func() bool { return c.says("LEAVE THE GAME?") })
	c.key(o2term.KeyYes)
	c.until("list", func() bool { return c.says("PICK A ROOM") })
}

// o2check holds the console's field to a fresh one's.
func o2check(t *testing.T, s *Server, r *Room, c *o2conn) {
	t.Helper()
	for try := 0; try < 50 && c.con.Used != c.con.Have; try++ {
		c.frame()
	}
	r.mu.Lock()
	seat := r.g.SeatOf("ODY2")
	term := o2term.New(60, 1, "ODY2", "room1", time.Now())
	term.Update(r.g, r.Name, seat, r.g.SID, time.Now())
	r.mu.Unlock()
	fresh := o2term.NewConsole(1)
	for try := 0; try < 300; try++ {
		for _, wire := range term.Frames(time.Now()) {
			raw, _ := proto.COBSDecode(wire[:len(wire)-1])
			typ, p, _ := proto.Unframe(raw)
			fresh.Frame(typ, p)
		}
		if err := fresh.Step(); err != nil {
			t.Fatal(err)
		}
		term.Report(fresh.Report(false), time.Now())
	}
	if diff := o2term.Differ(c.con, fresh); diff != "" {
		t.Fatalf("the console is not what it should be: %s", diff)
	}
}
