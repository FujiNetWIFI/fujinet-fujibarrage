package o2term

import (
	"strconv"
	"strings"
	"time"

	"fujibarrage/internal/game"
	"fujibarrage/internal/items"
	"fujibarrage/internal/o2"
	"fujibarrage/internal/project"
	"fujibarrage/internal/proto"
)

// Room is a line of the list of rooms.
type Room struct {
	ID, Name string
	Humans   int
}

// Want is what a key asks of the connection.
type Want int

const (
	WantNothing Want = iota
	WantRoom         // sit down in Term.RoomID
	WantLeave        // out of the room, to the list
)

// The screens over the phase's own.
const (
	ovNone = iota
	ovWeapons
	ovItems
	ovTarget
	ovScores
	ovHelp
	ovLeave
	ovSettings
	ovDrive // (the field: the stick drives)
)

// Term is one console: what it has been sent, and where its person is in the
// menus. The caller's lock guards it (a film is made without).
type Term struct {
	caps   project.Caps
	stream stream
	screen ops
	fits   fits

	Name   string
	RoomID string
	asking bool // the name
	typed  string
	rooms  []Room
	cursor int
	top    int
	note   string // the last line of a list, until a key

	phase, round int
	over         int
	item         int // ovTarget: which item is to be aimed
	guide        int
	target       int

	shot    byte // the shot being filmed or played
	filming bool
	film    *film
	filmFor byte
	showing bool
	until   int // the stream's place where it is over
	waited  int // ...or a new one began (Skip)
	hud     time.Time
	kept    string // OpKeep's last
	turnOf  int    // whose turn was announced
	aimAt   [4]int
}

// New begins a console's stream: hz its frames a second, epoch HELLO's.
func New(hz int, epoch byte, name, room string, now time.Time) *Term {
	t := &Term{caps: Shape(hz), Name: name, RoomID: room, asking: name == "", phase: -1, turnOf: -1, guide: proto.INone, target: proto.NoSeat}
	t.stream.begin(epoch, false, now)
	t.screen.forget()
	return t
}

// Caps is the console's field.
func (t *Term) Caps() project.Caps { return t.caps }

// Epoch is the stream's.
func (t *Term) Epoch() byte { return t.stream.epoch }

// Report is an SCStream frame's payload; ping: answer it.
func (t *Term) Report(p []byte, now time.Time) (ping bool) {
	t.stream.report(p, now)
	return len(p) > 3 && p[3]&FlagPing != 0
}

// Frames is what may go out.
func (t *Term) Frames(now time.Time) [][]byte { return t.stream.frames(now) }

// Backlog is how many bytes the client has not used.
func (t *Term) Backlog() int { return len(t.stream.buf) }

func (t *Term) send() {
	t.stream.buf = append(t.stream.buf, t.screen.out...)
	t.screen.out = nil
}

// restart drops what the client has not used: its stream begins again.
func (t *Term) restart(now time.Time) {
	t.stream.begin(t.stream.epoch+1, true, now)
	t.screen.out = nil
	t.screen.forget()
	t.showing, t.film, t.kept = false, nil, ""
}

// ---- the list of rooms, and the name -----------------------------------------

// Lobby brings the screen of a console in no room up to date.
func (t *Term) Lobby(rooms []Room, now time.Time) {
	if t.stream.sentAhead() {
		return
	}
	t.phase, t.over, t.turnOf, t.shot, t.filming, t.showing = -1, ovNone, -1, 0, false, false
	t.rooms = rooms
	var page text
	if t.asking {
		page.head("YOUR NAME?")
		page.put(2, 4, o2.White, t.typed+"-")
		page.put(4, 0, o2.Cyan, "TYPE IT")
		page.put(5, 0, o2.Cyan, "THEN ENTER")
	} else {
		page.head("PICK A ROOM")
		t.cursor = min(t.cursor, max(len(rooms)-1, 0))
		lines := make([]string, len(rooms))
		for num, room := range rooms {
			lines[num] = pad(room.Name, 13) + right(strconv.Itoa(room.Humans), 3)
		}
		t.list(&page, 1, Rows-1, lines)
	}
	t.keep()
	t.put(&page)
	t.send()
}

// LobbyKey is a key in no room.
func (t *Term) LobbyKey(key int) Want {
	if t.asking {
		letter := byte(0)
		if key < len(Letters) {
			letter = Letters[key]
		}
		switch {
		case key == KeyYes:
			letter = 'Y'
		case key == KeyNo:
			letter = 'N'
		}
		switch {
		case key == KeyClear:
			if len(t.typed) > 0 {
				t.typed = t.typed[:len(t.typed)-1]
			}
		case key == KeyEnter || key == KeyFire:
			if t.typed != "" {
				t.Name, t.asking = t.typed, false
			}
		case letter >= '0' && letter <= '9' || letter >= 'A' && letter <= 'Z':
			if len(t.typed) < proto.NameLen {
				t.typed += string(letter)
			}
		}
		if t.asking {
			return WantNothing
		}
		if t.RoomID != "" {
			return WantRoom
		}
		return WantNothing
	}
	switch key {
	case KeyUp, KeyDown:
		t.move(key, len(t.rooms))
	case KeyFire, KeyEnter:
		if t.cursor < len(t.rooms) {
			t.RoomID = t.rooms[t.cursor].ID
			t.cursor, t.top = 0, 0
			return WantRoom
		}
	}
	return WantNothing
}

// keep has the console remember who and where it is.
func (t *Term) keep() {
	both := make([]byte, proto.NameLen+proto.RoomLen)
	copy(both, t.Name)
	copy(both[proto.NameLen:], t.RoomID)
	if t.Name != "" && string(both) != t.kept {
		t.kept = string(both)
		t.screen.op(OpKeep, both...)
	}
}

// Asking: the console has given no name yet.
func (t *Term) Asking() bool { return t.asking }

// Left: the console is out of its room, and of the shot it was still showing.
func (t *Term) Left(now time.Time) {
	t.RoomID, t.cursor, t.top, t.over = "", 0, 0, ovNone
	if t.stream.sentAhead() {
		t.restart(now)
	}
}

func (s *stream) sentAhead() bool { return len(s.buf) > 48 }

// ---- text --------------------------------------------------------------------

type text [Rows][Cols]o2.Letter

func (p *text) put(row, col int, ink uint8, str string) {
	if p[0][0].Ink == 0 {
		for num := range p {
			p[num] = empty()
		}
	}
	letters(&p[row], col, ink, str)
}

func (p *text) head(str string) { p.put(0, (Cols-len(str))/2, o2.Cyan, str) }

func pad(str string, size int) string {
	if len(str) >= size {
		return str[:size]
	}
	return str + strings.Repeat(" ", size-len(str))
}

func right(str string, size int) string {
	if len(str) >= size {
		return str
	}
	return strings.Repeat(" ", size-len(str)) + str
}

func (t *Term) put(page *text) {
	t.screen.setMode(ModeText)
	for row := range page {
		t.screen.row(row, &t.screen.text[row], page[row], 0)
	}
}

// list shows lines from row on, the cursor's in its own ink.
func (t *Term) list(page *text, row, rows int, lines []string) {
	if len(lines) == 0 {
		return
	}
	t.cursor = min(max(t.cursor, 0), len(lines)-1)
	t.top = min(max(t.top, t.cursor-rows+1), t.cursor)
	t.top = max(min(t.top, len(lines)-rows), 0)
	for num := 0; num < rows && t.top+num < len(lines); num++ {
		ink := uint8(o2.White)
		if t.top+num == t.cursor {
			ink = o2.Tan
		}
		page.put(row+num, 0, ink, lines[t.top+num])
	}
}

func (t *Term) move(key, count int) {
	if count == 0 {
		return
	}
	if key == KeyUp {
		t.cursor--
	} else {
		t.cursor++
	}
	t.cursor = (t.cursor + count) % count
}

// ---- a room ------------------------------------------------------------------

// entry is a line of a list with something to choose.
type entry struct {
	id   int // an item; -1: done
	line string
}

func short(name string, size int) string {
	name = strings.NewReplacer("COMPUTER", "COMP.", "DEFLECTOR", "DEFLECT.").Replace(name)
	return pad(name, size)
}

// shop is what is for sale.
func shop(g *game.Game) (out []entry) {
	out = append(out, entry{-1, "- DONE -"})
	for num, it := range items.All {
		if num != items.Unlimited && it.Arms <= g.Set[proto.SetArms] {
			out = append(out, entry{num, short(it.Name, Cols)})
		}
	}
	return
}

// stores is what a seat has: weapons, or the rest.
func stores(p *game.Seat, weapons, defence bool) (out []entry) {
	if defence {
		out = append(out, entry{-1, "- DONE -"})
	}
	for num, it := range items.All {
		count := p.Inv[num]
		if (num < proto.NWeapons) != weapons || count == 0 && num != items.Unlimited {
			continue
		}
		if defence && !items.IsShield(num) && num != proto.IParachute && num != proto.IBattery {
			continue
		}
		if num == proto.IDefenseComputer {
			continue
		}
		tail := right(strconv.Itoa(count), 2)
		if num == items.Unlimited {
			tail = " "
		}
		if num == proto.IParachute && p.Chute || num == proto.IImpactFuse && p.Fuse {
			tail = "ON"
		}
		out = append(out, entry{num, short(it.Name, 14) + tail})
	}
	return
}

func names(list []entry) (out []string) {
	for _, one := range list {
		out = append(out, one.line)
	}
	return
}

func settingText(num, val int) string { return game.SettingText(num, val) }

func (t *Term) openOver(over int) { t.over, t.cursor, t.top, t.note = over, 0, 0, "" }

// overlay leaves a screen that has had its time.
func (t *Term) settle(g *game.Game, seat int) {
	if g.Phase != t.phase || g.Round != t.round {
		if t.over != ovLeave {
			t.openOver(ovNone)
		}
		t.phase, t.round, t.turnOf = g.Phase, g.Round, -1
		if g.Phase == proto.PhShop && t.over == ovNone {
			t.cursor = 1
		}
		t.guide, t.target = proto.INone, proto.NoSeat
	}
	aiming := g.CanAim(seat)
	switch t.over {
	case ovWeapons, ovItems, ovTarget, ovDrive:
		if !aiming {
			t.openOver(ovNone)
		}
	case ovSettings:
		if g.Phase != proto.PhWait {
			t.openOver(ovNone)
		}
	}
	if t.over == ovDrive && g.P[seat].Inv[proto.IFuel] == 0 {
		t.openOver(ovNone)
	}
}

// Update brings the console's screen up to date with its room. played is
// the last shot it has seen; the answer is one it has just finished (0: none).
// more is called, without the lock, to make a film: nil if there is none to
// make.
func (t *Term) Update(g *game.Game, room string, seat int, played byte, now time.Time) (done byte, more func() func()) {
	if t.showing {
		if t.stream.used < t.until {
			if g.Phase == proto.PhShot && g.Shot != nil && g.Shot.SID == t.shot {
				return 0, nil
			}
			t.restart(now) // the game went on without us
		} else {
			t.showing = false
			return t.shot, nil
		}
	}
	if g.Shot != nil && g.Phase == proto.PhShot && g.Shot.SID != played {
		if t.film != nil && t.filmFor == g.Shot.SID {
			if t.stream.sentAhead() {
				return 0, nil
			}
			t.field(g, g.Shot, seat, now)
			t.film.play(&t.screen)
			t.screen.wait(1)
			t.send()
			t.film, t.showing, t.shot, t.until = nil, true, g.Shot.SID, t.stream.end()
			t.over, t.turnOf = ovNone, -1
			return 0, nil
		}
		if !t.filming {
			t.filming = true
			shot := g.Shot
			who := t.cast(g, seat)
			caps := t.caps
			return 0, func() func() {
				cache := &fits{}
				film := makeFilm(shot.Log, before(shot), caps, who, cache)
				return func() {
					t.filming, t.film, t.filmFor = false, film, shot.SID
					for key, pic := range cache.have {
						if t.fits.have == nil {
							t.fits.have = map[[32]byte]*picture{}
						}
						if t.fits.have[key] == nil {
							t.fits.have[key] = pic
							t.fits.keys = append(t.fits.keys, key)
						}
					}
				}
			}
		}
		return 0, nil
	}
	if t.stream.sentAhead() {
		return 0, nil
	}
	t.settle(g, seat)
	t.keep()
	var page text
	switch {
	case t.over == ovHelp:
		t.help(&page, g)
	case t.over == ovLeave:
		page.head("LEAVE THE GAME?")
		page.put(3, 3, o2.White, "Y: YES")
		page.put(4, 3, o2.White, "N: NO")
	case t.over == ovSettings:
		t.settings(&page, g, seat)
	case t.over == ovWeapons:
		page.head("WEAPONS")
		t.list(&page, 1, Rows-1, names(stores(&g.P[seat], true, false)))
	case t.over == ovItems:
		page.head("ITEMS")
		list := names(stores(&g.P[seat], false, false))
		if len(list) == 0 {
			page.put(3, 1, o2.White, "YOU HAVE NONE")
		}
		t.list(&page, 1, Rows-1, list)
	case t.over == ovTarget:
		page.head("AIM IT AT")
		var list []string
		for _, at := range targets(g, seat) {
			list = append(list, g.P[at].Name)
		}
		t.list(&page, 1, Rows-1, list)
	case t.over == ovScores || g.Phase == proto.PhRoundEnd || g.Phase == proto.PhGameOver:
		t.scores(&page, g, seat)
	case g.Phase == proto.PhWait:
		t.waiting(&page, g, room, seat)
	case g.Phase == proto.PhShop:
		t.shopping(&page, g, seat)
	case g.Phase == proto.PhDefense:
		t.defence(&page, g, seat)
	default:
		t.field(g, nil, seat, now)
		t.send()
		return 0, nil
	}
	t.put(&page)
	if t.turnOf < 0 && g.Phase == proto.PhGameOver {
		t.screen.op(OpSound, CueWin)
		t.turnOf = 0
	}
	t.send()
	return 0, nil
}

func (t *Term) cast(g *game.Game, seat int) cast {
	who := cast{look: lookOf(g.Sky, g.Pal, seat)}
	for num := range g.P {
		who.names[num] = g.P[num].Name
	}
	wind := int(g.Wind)
	who.header = func(at, angle int) [Cols]o2.Letter { return header(who.names[at], who.look.seats[at], angle, wind) }
	return who
}

// header is the first row of words while another aims: who, the angle, the
// wind.
func header(name string, ink uint8, angle, wind int) [Cols]o2.Letter {
	row := empty()
	letters(&row, 0, ink, pad(name, 8))
	letters(&row, 8, o2.White, right(strconv.Itoa(angle), 3))
	windAt(&row, wind)
	if row[Cols-5].Glyph != o2.GBlank { // (three digits: no W, or it touches the angle)
		row[Cols-5] = blank
	}
	return row
}

func windAt(row *[Cols]o2.Letter, wind int) {
	str := "W" + strconv.Itoa(wind)
	if wind > 0 {
		str = "W+" + strconv.Itoa(wind)
	}
	letters(row, Cols-len(str), o2.Cyan, str)
}

// The aim's own columns in the first row: "A 45 P 200".
const aimKeep = 7<<1 | 15<<6

// field is the round: the picture, the words, the one aiming.
func (t *Term) field(g *game.Game, shot *game.Shot, seat int, now time.Time) {
	fresh := t.screen.mode != ModeField
	one := scene{}
	if shot != nil {
		one = before(shot)
	} else {
		one = sceneOf(g)
	}
	who := t.cast(g, seat)
	pic := t.fits.fit(t.caps, &one)
	scr := who.look.screen(pic)
	t.screen.setMode(ModeField)
	mine := shot == nil && g.CanAim(seat)
	aiming := mine && t.over != ovDrive
	if !aiming && t.screen.aim != nil {
		t.endAim()
	}
	row0, row1 := empty(), empty()
	keep := uint16(0)
	from := g.Turn
	if mine || from == proto.NoSeat && seat >= 0 {
		from = seat
	}
	left := (g.DeadJ - g.J + game.Hz - 1) / game.Hz
	switch {
	case mine:
		p := &g.P[seat]
		letters(&row0, 0, o2.White, "A"+right(strconv.Itoa(p.Angle), 3)+" P"+right(strconv.Itoa(p.Power), 4))
		windAt(&row0, int(g.Wind))
		name := items.All[p.Weapon].Name
		if t.guide != proto.INone {
			name = pad(name, 7) + "/" + items.All[t.guide].Name
		}
		if t.over == ovDrive {
			letters(&row0, 0, o2.Cyan, pad("DRIVE", 11))
			name = "FUEL " + strconv.Itoa(p.Inv[proto.IFuel])
		}
		letters(&row1, 0, o2.Tan, pad(name, 13))
		if left < 100 && g.Set[proto.SetTimer] != 0 {
			letters(&row1, 14, o2.Red, right(strconv.Itoa(int(left)), 2))
		}
		if aiming {
			keep = aimKeep
		}
	case shot != nil:
		row0, row1 = t.screen.words[0], t.screen.words[1]
	case g.Turn != proto.NoSeat && g.Turn >= 0:
		p := &g.P[g.Turn]
		row0 = header(p.Name, who.look.seats[g.Turn], p.Angle, int(g.Wind))
		letters(&row1, 0, o2.Tan, pad(items.All[p.Weapon].Name, 13))
		if p.Kind == proto.KindHuman && left < 100 {
			letters(&row1, 14, o2.Red, right(strconv.Itoa(int(left)), 2))
		}
	default:
		letters(&row0, 0, o2.White, "WAITING FOR")
		letters(&row1, 0, o2.White, "THE OTHERS")
	}
	t.screen.picture(space(scr, t.caps.Hz == 50))
	if !fresh && !mine && shot == nil && now.Sub(t.hud) < 180*time.Millisecond {
		return
	}
	t.hud = now
	if keep != 0 && t.screen.aim == nil {
		t.screen.row(0, &t.screen.words[0], row0, 0) // (all of it, once)
	} else {
		t.screen.row(0, &t.screen.words[0], row0, keep)
	}
	t.screen.row(1, &t.screen.words[1], row1, 0)
	if shot != nil {
		return
	}
	at := -1
	if from >= 0 && from < proto.Seats {
		at = pic.seats[from]
	}
	if at < 0 {
		t.screen.hide(o2.SpBarrel)
		return
	}
	tank := pic.Tanks[at]
	ink := who.look.seats[from]
	if aiming {
		p := &g.P[seat]
		x, y := BarrelAt(tank)
		most := g.MaxPower(seat)
		want := [4]int{x, y, int(ink), most}
		if t.screen.aim == nil || t.aimAt != want {
			t.aimAt = want
			power := min(p.Power, most)
			t.screen.aim = []byte{byte(y + o2.PicLine), byte(x + o2.PicX), ink & 7 << 3, byte(p.Angle), byte(power), byte(power >> 8), byte(most), byte(most >> 8)}
			t.screen.op(OpAim, t.screen.aim...)
			t.screen.sprites[o2.SpBarrel] = [4]int{unknown, unknown, unknown, unknown}
		}
		if t.turnOf != seat {
			t.screen.op(OpSound, CueTurn)
		}
	} else {
		shape, x, y := Barrel(tank, g.P[from].Angle)
		t.screen.show(o2.SpBarrel, x, y, false, ink, shape)
	}
	t.turnOf = from
}

// endAim: the client aims no more; what it drew itself is not known.
func (t *Term) endAim() {
	t.screen.op(OpAim)
	t.aimGone()
}

func (t *Term) aimGone() {
	t.screen.aim = nil
	for col := 0; col < Cols; col++ {
		if aimKeep>>col&1 != 0 {
			t.screen.words[0][col] = o2.Letter{Glyph: 255}
		}
	}
	t.screen.sprites[o2.SpBarrel] = [4]int{unknown, unknown, unknown, unknown}
}

func targets(g *game.Game, seat int) (out []int) {
	for num := range g.P {
		if num != seat && g.Sim != nil && g.Sim.Tanks[num] != nil && g.Sim.Tanks[num].Alive {
			out = append(out, num)
		}
	}
	return
}
