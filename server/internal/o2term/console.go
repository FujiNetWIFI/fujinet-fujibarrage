package o2term

import (
	"fmt"

	"fujibarrage/internal/o2"
	"fujibarrage/internal/proto"
)

// Console plays the stream as the client does (src/o2), for the tests and
// the rigs: what it holds is what the console has to hold.
type Console struct {
	Epoch      byte
	Used, Have byte
	ring       [Ring]byte
	Gap        bool

	Mode    int
	Text    [Rows][Cols]o2.Letter
	Words   [o2.WordRows][Cols]o2.Letter
	Space   [PicSpace]int
	Sprites [o2.NSprites][4]int
	Tracks  [2]track
	Aim     []byte
	Aimed   bool   // its columns are still as the person left them
	Turned  bool   // ...and the barrel is
	Keep    string // OpKeep's
	Sounds  []byte
	Ops     int
	Largest int // the longest op

	left int // frames of a wait
}

type track struct {
	at, speed, pull [2]int32
	left            int
	attr            int
}

// NewConsole is one that has just said HELLO.
func NewConsole(epoch byte) *Console { return &Console{Epoch: epoch, Mode: modeNone} }

// Frame takes a server frame of the stream.
func (c *Console) Frame(typ byte, p []byte) {
	switch {
	case typ == CSRestart && len(p) == 1 && p[0] != c.Epoch:
		c.Epoch, c.Used, c.Have, c.left, c.Gap = p[0], 0, 0, 0, false
		c.Tracks = [2]track{}
	case typ == CSStream && len(p) > 2 && p[0] == c.Epoch:
		if p[1] != c.Have {
			if int8(p[1]-c.Have) > 0 {
				c.Gap = true
			}
			return
		}
		for _, val := range p[2:] {
			c.ring[c.Have%Ring] = val
			c.Have++
		}
		c.Gap = false
	}
}

// Report is the SCStream payload.
func (c *Console) Report(ping bool) []byte {
	flags := byte(0)
	if c.Gap {
		flags |= FlagGap
	}
	if ping {
		flags |= FlagPing
	}
	return []byte{c.Epoch, c.Used, c.Have, flags}
}

// Step is a frame: the shells, then what is due.
func (c *Console) Step() error {
	for num := range c.Tracks {
		tr := &c.Tracks[num]
		if tr.left == 0 {
			continue
		}
		tr.left--
		if tr.left > 0 {
			for axis := range tr.at {
				tr.at[axis] += tr.speed[axis]
				tr.speed[axis] += tr.pull[axis]
			}
		}
		c.shell(num)
	}
	if c.left > 0 {
		c.left--
	}
	for c.left == 0 {
		was := c.Used
		if err := c.One(); err != nil {
			return err
		}
		if c.Used == was {
			break
		}
	}
	return nil
}

// One does one op or takes one wait, if it is there whole.
func (c *Console) One() error {
	if c.Used == c.Have {
		return nil
	}
	code := c.ring[c.Used%Ring]
	if code >= OpWait {
		c.left = int(code-OpWait) + 1
		c.Used++
		return nil
	}
	if c.Have-c.Used < 2 {
		return nil
	}
	size := int(c.ring[(c.Used+1)%Ring])
	if size+2 > Window {
		return fmt.Errorf("op %d of %d bytes", code, size)
	}
	if int(c.Have-c.Used) < size+2 {
		return nil
	}
	body := make([]byte, size)
	for num := range body {
		body[num] = c.ring[(int(c.Used)+2+num)%Ring]
	}
	c.Used += byte(size + 2)
	c.Ops++
	c.Largest = max(c.Largest, size+2)
	return c.op(code, body)
}

func (c *Console) shell(num int) {
	tr := &c.Tracks[num]
	x, y := int(tr.at[0]>>12), int(tr.at[1]>>12)
	if tr.left == 0 || x < 0 || x >= o2.PicW || y < 0 || y >= o2.PicH {
		c.Sprites[o2.SpShell+num] = [4]int{0xF8, 0, 0, ShapeShell}
		return
	}
	c.Sprites[o2.SpShell+num] = [4]int{y + o2.PicLine - 2, x + o2.PicX - 1, tr.attr, ShapeShell}
}

func (c *Console) op(code byte, body []byte) error {
	bad := func() error { return fmt.Errorf("op %d: % x (mode %d)", code, body, c.Mode) }
	switch code {
	case OpPic:
		if c.Mode != ModeField {
			return bad()
		}
		past := false
		for len(body) > 0 {
			if len(body) < 2 || len(body) < 2+int(body[1]) || body[1] == 0 {
				return bad()
			}
			at, size := int(body[0]), int(body[1])
			if past && !late(at) {
				return bad()
			}
			past = late(at)
			for num := 0; num < size; num++ {
				if !inUse(at+num) || zone(at+num) != zone(at) {
					return bad()
				}
				c.Space[at+num] = int(body[2+num])
			}
			body = body[2+size:]
		}
	case OpRow:
		if len(body) < 4 || int(body[1])+len(body)-3 > Cols || body[2]&^0x0E != 0 {
			return bad()
		}
		row := &c.Text[0]
		switch {
		case c.Mode == ModeText && body[0] < Rows:
			row = &c.Text[body[0]]
		case c.Mode == ModeField && body[0] < o2.WordRows:
			row = &c.Words[body[0]]
		default:
			return bad()
		}
		for num, val := range body[3:] {
			if c.Mode == ModeField && body[0] == 0 && int(body[1])+num == 1 {
				c.Aimed = false // (the server writes all of them at once)
			}
			row[int(body[1])+num] = o2.Letter{Glyph: val, Ink: 8 | body[2]>>1}
		}
	case OpMode:
		if len(body) != 1 || body[0] > 1 {
			return bad()
		}
		c.Mode, c.Aim, c.Aimed, c.Turned, c.Tracks = int(body[0]), nil, false, false, [2]track{}
		for at := range c.Space {
			c.Space[at] = unknown
		}
		for num := range c.Sprites {
			c.Sprites[num] = [4]int{0xF8, unknown, unknown, unknown}
		}
		for row := range c.Text {
			c.Text[row] = empty()
		}
		for row := range c.Words {
			c.Words[row] = empty()
		}
	case OpFly:
		if len(body) != 19 || body[0] > 1 || c.Mode != ModeField {
			return bad()
		}
		tr := &c.Tracks[body[0]]
		for axis := range tr.at {
			val := body[1+8*axis:]
			tr.at[axis] = int32(uint32(val[0])<<8|uint32(val[1])<<16|uint32(val[2])<<24) >> 8
			tr.speed[axis] = int32(uint32(val[3])<<8|uint32(val[4])<<16|uint32(val[5])<<24) >> 8
			tr.pull[axis] = int32(int16(uint16(val[6]) | uint16(val[7])<<8))
		}
		tr.left, tr.attr = int(body[17]), int(body[18])
		c.shell(int(body[0]))
	case OpShow:
		if len(body) != 5 || body[0] > 3 || body[4] >= NShapes || c.Mode != ModeField {
			return bad()
		}
		if body[0] == o2.SpBarrel {
			c.Turned = false
		}
		c.Sprites[body[0]] = [4]int{int(body[1]), int(body[2]), int(body[3]), int(body[4])}
	case OpSound:
		if len(body) != 1 || body[0] >= NCues {
			return bad()
		}
		c.Sounds = append(c.Sounds, body[0])
	case OpAim:
		if len(body) != 0 && len(body) != 8 || c.Mode != ModeField {
			return bad()
		}
		c.Aim, c.Aimed = body, true
		c.Turned = c.Turned || len(body) > 0
		if len(body) == 0 {
			c.Aim = nil
		}
	case OpKeep:
		if len(body) != proto.NameLen+proto.RoomLen {
			return bad()
		}
		c.Keep = string(body)
	default:
		return bad()
	}
	return nil
}

// Lines is a text screen, or the words, as a person reads it.
func (c *Console) Lines() (out []string) {
	rows := c.Text[:]
	if c.Mode == ModeField {
		rows = c.Words[:]
	}
	names := map[uint8]byte{}
	for letter := byte(32); letter < 127; letter++ {
		if code := o2.Code(letter); code != o2.GBlank {
			names[code] = letter
		}
	}
	for _, row := range rows {
		line := make([]byte, Cols)
		for col, letter := range row {
			line[col] = ' '
			if name, ok := names[letter.Glyph]; ok {
				line[col] = name
			}
		}
		out = append(out, string(line))
	}
	return
}

// Differ says how two consoles' fields differ ("": not at all), the aim's
// own columns and barrel aside.
func Differ(a, b *Console) string {
	if a.Mode != b.Mode {
		return fmt.Sprintf("mode %d, %d", a.Mode, b.Mode)
	}
	for at := range a.Space {
		if a.Space[at] != b.Space[at] && inUse(at) {
			return fmt.Sprintf("table byte %d: %d, %d", at, a.Space[at], b.Space[at])
		}
	}
	for row := range a.Words {
		for col := range a.Words[row] {
			if !same(a.Words[row][col], b.Words[row][col]) && !(row == 0 && aimKeep>>col&1 != 0) && !(row == 1 && col >= 13) {
				return fmt.Sprintf("words %d,%d: %q, %q", row, col, a.Lines()[row], b.Lines()[row])
			}
		}
	}
	for num := 1; num < o2.NSprites; num++ {
		if a.Sprites[num][0] != b.Sprites[num][0] {
			return fmt.Sprintf("sprite %d: %v, %v", num, a.Sprites[num], b.Sprites[num])
		}
	}
	return ""
}
