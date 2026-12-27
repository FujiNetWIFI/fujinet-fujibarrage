package server

import (
	"log"
	"time"

	"fujibarrage/internal/o2term"
	"fujibarrage/internal/project"
	"fujibarrage/internal/proto"
)

// The Odyssey 2's side of a connection: an o2term.Term in place of the
// documents. Lock order as ever: the room's, then the conn's.

// helloO2 is a HELLO of an Odyssey 2: byte HBands is its stream's epoch (the
// same HELLO again, unanswered yet, is no new one).
func (c *conn) helloO2(p []byte, caps project.Caps) {
	epoch := p[proto.HBands]
	c.mu.Lock()
	old, again := c.room, c.term != nil && c.hello == epoch
	c.mu.Unlock()
	if again {
		return
	}
	if old != nil {
		old.part(c)
	}
	name := cstr(p[proto.HName : proto.HName+proto.NameLen])
	want := cstr(p[proto.HRoom : proto.HRoom+proto.RoomLen])
	r := c.s.Room(want)
	if r == nil {
		want = ""
	}
	c.mu.Lock()
	c.q, c.acked, c.ack = nil, false, false
	c.term, c.hello = o2term.New(caps.Hz, epoch, name, want, time.Now()), epoch
	c.caps, c.name, c.watch, c.room, c.seat = c.term.Caps(), name, false, nil, -1
	c.mu.Unlock()
	if r != nil && name != "" {
		c.enter(r)
	}
}

// enter sits the console down in a room.
func (c *conn) enter(r *Room) {
	c.mu.Lock()
	c.room, c.name, c.watch = r, c.term.Name, false
	c.mu.Unlock()
	r.join(c)
}

// actO2 is an action: a key, the aim, a shot.
func (c *conn) actO2(p []byte) {
	r := c.roomOf()
	if r != nil {
		r.mu.Lock()
	}
	c.mu.Lock()
	again := c.acked && p[0] == c.lastSeq
	c.lastSeq, c.acked, c.ack, c.ackSeq = p[0], true, true, p[0]
	want := o2term.WantNothing
	arg := func(num int) int {
		if num < len(p) {
			return int(p[num])
		}
		return 0
	}
	if !again {
		switch {
		case r == nil && p[1] == o2term.ActKey:
			want = c.term.LobbyKey(arg(2))
		case r == nil:
		case p[1] == o2term.ActKey:
			r.syncLocked()
			want = c.term.Key(r.g, c.seat, arg(2))
		case p[1] == proto.ActAim:
			r.syncLocked()
			c.term.Aim(r.g, c.seat, arg(2), arg(3)|arg(4)<<8)
		case p[1] == proto.ActFire:
			r.syncLocked()
			c.term.Fire(r.g, c.seat, arg(2), arg(3)|arg(4)<<8)
		}
	}
	if want == o2term.WantLeave && r != nil {
		r.g.Act(c.seat, proto.ActLeave, nil)
	}
	seat := c.seat
	c.mu.Unlock()
	if r != nil {
		r.mu.Unlock()
	}
	switch want {
	case o2term.WantRoom:
		if to := c.s.Room(c.term.RoomID); to != nil {
			c.enter(to)
		}
	case o2term.WantLeave:
		if r != nil {
			c.mu.Lock()
			c.seat = -1 // (its seat is given up already)
			c.mu.Unlock()
			r.part(c)
			log.Printf("room %s: %s left seat %d", r.ID, c.name, seat)
		}
		c.mu.Lock()
		c.room = nil
		c.term.Left(time.Now())
		c.mu.Unlock()
	}
}

// pushO2 brings the console's screen up to date and sends what may go.
func (c *conn) pushO2() error {
	now := time.Now()
	r := c.roomOf()
	if r == nil {
		var rooms []o2term.Room
		for _, one := range c.s.Rooms(false) {
			rooms = append(rooms, o2term.Room{ID: one.ID, Name: one.Name, Humans: one.Humans})
		}
		c.mu.Lock()
		if c.room == nil {
			c.term.Lobby(rooms, now)
		}
		c.mu.Unlock()
	} else {
		r.mu.Lock()
		r.syncLocked()
		g := r.g
		c.mu.Lock()
		var film func() func()
		if c.room == r {
			if c.seat >= 0 {
				g.SetSkill(c.seat, true)
			}
			if g.Shot != nil && c.played != g.Shot.SID && g.Phase != proto.PhShot {
				c.played = g.Shot.SID // (the game left it behind)
				g.Played(c.seat, c.played)
			}
			var done byte
			done, film = c.term.Update(g, r.Name, c.seat, c.played, now)
			if done != 0 {
				c.played = done
				g.Played(c.seat, done)
				_, film = c.term.Update(g, r.Name, c.seat, c.played, now)
			}
		}
		c.mu.Unlock()
		r.mu.Unlock()
		if film != nil {
			go func() {
				ready := film()
				c.mu.Lock()
				ready()
				c.mu.Unlock()
				c.poke()
			}()
		}
	}
	c.mu.Lock()
	var out []byte
	for _, one := range c.q {
		out = append(out, one...)
	}
	c.q = nil
	if c.ack {
		out = append(out, proto.Frame(proto.CSCommit, []byte{c.ackSeq})...)
		c.ack = false
	}
	for _, one := range c.term.Frames(now) {
		out = append(out, one...)
	}
	c.total += len(out)
	c.mu.Unlock()
	if len(out) == 0 {
		return nil
	}
	if debug {
		log.Printf("stream %s: out %d bytes", c.nc.RemoteAddr(), len(out))
	}
	c.nc.SetWriteDeadline(now.Add(Idle))
	_, err := c.nc.Write(out)
	return err
}
