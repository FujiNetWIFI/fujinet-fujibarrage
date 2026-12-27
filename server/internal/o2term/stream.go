package o2term

import (
	"time"

	"fujibarrage/internal/proto"
)

// The stream: bytes numbered from 0 (their place on the wire is mod 256),
// kept until the client has used them. Nothing else about the link matters:
// what is lost is sent again from the client's own place.

// How long before what the client does not have is sent again, unasked and
// asked (package vars so tests can change them).
var (
	Again  = 1500 * time.Millisecond
	Rewind = 300 * time.Millisecond
)

const chunk = 56 // bytes of the stream in a frame

type stream struct {
	epoch   byte
	buf     []byte // from used on
	used    int
	have    int
	sent    int
	heard   bool // the client is in this epoch
	restart bool // ...it has to be told of
	moved   time.Time
	back    time.Time
}

func (s *stream) begin(epoch byte, tell bool, now time.Time) {
	*s = stream{epoch: epoch, restart: tell, moved: now}
}

func (s *stream) end() int { return s.used + len(s.buf) }

// report is an SCStream payload; false: it is of another epoch, or no place
// we sent.
func (s *stream) report(p []byte, now time.Time) bool {
	if len(p) < 4 || p[0] != s.epoch {
		return false
	}
	used := s.used + int(p[1]-byte(s.used))
	have := s.used + int(p[2]-byte(s.used))
	if used > have || have > s.end() || have > s.used+Ring+Ring {
		return false
	}
	s.heard = true
	if used > s.used {
		s.buf = append([]byte(nil), s.buf[used-s.used:]...)
		s.used = used
	}
	if have > s.have {
		s.have, s.moved = have, now
	}
	s.sent = max(s.sent, s.have)
	if p[3]&FlagGap != 0 && s.sent > s.have && now.Sub(s.back) > Rewind {
		s.sent, s.back, s.moved = s.have, now, now
	}
	return true
}

// frames is what may go out now.
func (s *stream) frames(now time.Time) (out [][]byte) {
	if (s.sent > s.have || s.restart && !s.heard) && now.Sub(s.moved) > Again {
		s.sent, s.moved = s.have, now
	}
	if s.restart && !s.heard && s.sent == 0 && len(s.buf) > 0 {
		out = append(out, proto.Frame(CSRestart, []byte{s.epoch}))
	}
	for s.sent < s.end() && s.sent < s.used+Window {
		n := min(chunk, s.end()-s.sent, s.used+Window-s.sent)
		at := s.sent - s.used
		out = append(out, proto.Frame(CSStream, append([]byte{s.epoch, byte(s.sent)}, s.buf[at:at+n]...)))
		s.sent += n
		s.moved = now
	}
	return
}
