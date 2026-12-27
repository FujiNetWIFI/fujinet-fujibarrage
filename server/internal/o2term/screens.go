package o2term

import (
	"sort"
	"strconv"

	"fujibarrage/internal/game"
	"fujibarrage/internal/items"
	"fujibarrage/internal/o2"
	"fujibarrage/internal/proto"
)

func (t *Term) waiting(page *text, g *game.Game, room string, seat int) {
	page.head(room)
	for num := range g.P {
		p := &g.P[num]
		if p.Kind == proto.KindEmpty {
			continue
		}
		ink := uint8(o2.White)
		if num == g.Host {
			ink = o2.Tan
		}
		if num == seat {
			ink = o2.Green
		}
		page.put(1+num/2, num%2*8, ink, p.Name)
	}
	last := "HOST STARTS  ?.."
	switch {
	case seat < 0:
		last = "YOU ARE WATCHING"
	case seat == g.Host && g.PeopleOnly && g.Humans() < 2:
		last = "TWO ARE NEEDED"
	case seat == g.Host:
		last = "FIRE:START S:SET"
	default:
		last = "WAIT FOR HOST"
	}
	page.put(Rows-1, 0, o2.Cyan, last)
}

func (t *Term) settings(page *text, g *game.Game, seat int) {
	page.put(0, 0, o2.Cyan, "SETTINGS "+right(strconv.Itoa(t.cursor+1), 2)+"/"+strconv.Itoa(proto.NSettings))
	var list []string
	for _, one := range game.Specs {
		list = append(list, one.Label)
	}
	t.list(page, 1, Rows-2, list)
	ink := uint8(o2.Green)
	if seat != g.Host {
		ink = o2.Grey
	}
	val := settingText(t.cursor, g.Set[t.cursor])
	page.put(Rows-1, 0, ink, "-"+pad(right(val, (14+len(val))/2), 14)+"+")
}

func (t *Term) shopping(page *text, g *game.Game, seat int) {
	left := int((g.DeadJ - g.J + game.Hz - 1) / game.Hz)
	if seat < 0 || g.P[seat].Done {
		page.head("SHOP")
		page.put(3, 0, o2.White, "WAITING FOR THE")
		page.put(4, 0, o2.White, "OTHERS")
		page.put(Rows-1, 14, o2.Red, right(strconv.Itoa(left), 2))
		return
	}
	p := &g.P[seat]
	page.put(0, 0, o2.Green, "$"+strconv.Itoa(p.Cash))
	page.put(0, 14, o2.Red, right(strconv.Itoa(left), 2))
	list := shop(g)
	t.list(page, 1, Rows-2, names(list))
	one := list[t.cursor]
	if one.id < 0 {
		page.put(Rows-1, 0, o2.Cyan, "ROUND "+strconv.Itoa(g.Round+1)+" OF "+strconv.Itoa(g.Rounds))
		return
	}
	it := items.All[one.id]
	ink := uint8(o2.Green)
	if p.Cash < it.Price {
		ink = o2.Grey
	}
	page.put(Rows-1, 0, ink, pad(strconv.Itoa(it.Price), 6)+pad("X"+strconv.Itoa(it.Bundle), 4))
	page.put(Rows-1, 10, o2.White, "GOT "+right(strconv.Itoa(p.Inv[one.id]), 2))
}

func (t *Term) defence(page *text, g *game.Game, seat int) {
	left := int((g.DeadJ - g.J + game.Hz - 1) / game.Hz)
	page.put(0, 0, o2.Cyan, "DEFENCES")
	page.put(0, 14, o2.Red, right(strconv.Itoa(left), 2))
	if seat < 0 || g.P[seat].Done {
		page.put(3, 0, o2.White, "OTHERS RAISE")
		page.put(4, 0, o2.White, "THEIR SHIELDS")
		return
	}
	t.list(page, 1, Rows-2, names(stores(&g.P[seat], false, true)))
	up := "NO SHIELD UP"
	if tank := g.Sim.Tanks[seat]; tank != nil && tank.Shield != proto.INone {
		up = short(items.All[tank.Shield].Name, 13) + "UP"
	}
	page.put(Rows-1, 0, o2.Green, up)
}

func (t *Term) scores(page *text, g *game.Game, seat int) {
	switch {
	case g.Phase == proto.PhGameOver:
		page.head("GAME OVER")
	case g.Phase == proto.PhRoundEnd && g.Result >= 0 && g.Result < proto.Seats:
		page.head(g.P[g.Result].Name + " WINS")
	case g.Phase == proto.PhRoundEnd:
		page.head("A DRAW")
	default:
		page.head("ROUND " + strconv.Itoa(g.Round) + " OF " + strconv.Itoa(g.Rounds))
	}
	var order []int
	for num := range g.P {
		if g.P[num].Kind != proto.KindEmpty {
			order = append(order, num)
		}
	}
	sort.SliceStable(order, func(i, j int) bool {
		a, b := &g.P[order[i]], &g.P[order[j]]
		return a.Wins > b.Wins || a.Wins == b.Wins && a.Score > b.Score
	})
	row := 1
	for num, at := range order {
		if row == Rows-1 && at != seat && seat >= 0 { // the last line is ours, if we are further down
			below := false
			for _, later := range order[num:] {
				below = below || later == seat
			}
			if below {
				continue
			}
		}
		if row >= Rows {
			break
		}
		p := &g.P[at]
		ink := uint8(o2.White)
		if at == seat {
			ink = o2.Green
		} else if num == 0 {
			ink = o2.Tan
		}
		page.put(row, 0, ink, pad(p.Name, 8)+right(strconv.Itoa(p.Wins), 2)+right(strconv.Itoa(max(p.Score, 0)), 6))
		row++
	}
}

func (t *Term) help(page *text, g *game.Game) {
	lines := []string{"STICK AIMS", "UP DOWN POWER", "BUTTON FIRES", "W WEAPONS + -", "I ITEMS", "S SCORES", "CLEAR LEAVES"}
	if g.Phase == proto.PhWait {
		lines = []string{"TANKS TAKE TURNS", "TO SHOOT. THE", "LAST ONE LEFT", "WINS THE ROUND.", "BUTTON STARTS", "S SETTINGS", "CLEAR LEAVES"}
	} else if g.Phase == proto.PhShop {
		lines = []string{"SPEND YOUR CASH", "RIGHT BUYS", "LEFT SELLS", "A LETTER JUMPS", "ENTER IS DONE", "", "CLEAR LEAVES"}
	}
	for row, line := range lines {
		page.put(row, 0, o2.White, line)
	}
}

// Key is a key in a room (the room's lock held).
func (t *Term) Key(g *game.Game, seat, key int) Want {
	t.settle(g, seat)
	if key == KeyHelp && t.over != ovHelp {
		t.openOver(ovHelp)
		return WantNothing
	}
	letter := byte(0)
	if key < len(Letters) {
		letter = Letters[key]
	}
	choose := key == KeyFire || key == KeyEnter
	switch t.over {
	case ovHelp, ovScores:
		t.openOver(ovNone)
		return WantNothing
	case ovLeave:
		if key == KeyYes || letter == 'Y' {
			return WantLeave
		}
		t.openOver(ovNone)
		return WantNothing
	case ovSettings:
		switch key {
		case KeyUp, KeyDown:
			t.move(key, proto.NSettings)
		case KeyLeft, KeyRight, KeyPlus, KeyMinus:
			val, count := g.Set[t.cursor], game.Specs[t.cursor].N()
			if key == KeyRight || key == KeyPlus {
				val++
			} else {
				val--
			}
			g.Act(seat, proto.ActSet, []byte{byte(t.cursor), byte((val + count) % count)})
		case KeyFire, KeyEnter, KeyClear:
			t.openOver(ovNone)
		}
		return WantNothing
	case ovWeapons, ovItems:
		list := stores(&g.P[seat], t.over == ovWeapons, false)
		switch {
		case key == KeyUp || key == KeyDown:
			t.move(key, len(list))
		case key == KeyClear:
			t.openOver(ovNone)
		case choose && t.cursor < len(list):
			t.pick(g, seat, list[t.cursor].id)
		}
		return WantNothing
	case ovTarget:
		list := targets(g, seat)
		switch {
		case key == KeyUp || key == KeyDown:
			t.move(key, len(list))
		case key == KeyClear:
			t.openOver(ovNone)
		case choose && t.cursor < len(list):
			t.guide, t.target = t.item, list[t.cursor]
			t.openOver(ovNone)
		}
		return WantNothing
	case ovDrive:
		switch key {
		case KeyLeft, KeyRight:
			g.Act(seat, proto.ActDrive, []byte{byte((KeyLeft - key) / 2)})
		case KeyFire, KeyEnter, KeyClear:
			t.openOver(ovNone)
		}
		return WantNothing
	}
	if key == KeyClear {
		if seat < 0 {
			return WantLeave
		}
		t.openOver(ovLeave)
		return WantNothing
	}
	if seat < 0 {
		if letter == 'S' && g.Phase != proto.PhWait {
			t.openOver(ovScores)
		}
		return WantNothing
	}
	switch g.Phase {
	case proto.PhWait:
		if letter == 'S' {
			t.openOver(ovSettings)
		} else if choose {
			g.Act(seat, proto.ActStart, nil)
		}
	case proto.PhShop:
		t.shopKey(g, seat, key, letter)
	case proto.PhDefense:
		if g.P[seat].Done {
			break
		}
		list := stores(&g.P[seat], false, true)
		switch {
		case key == KeyUp || key == KeyDown:
			t.move(key, len(list))
		case choose && t.cursor < len(list):
			if list[t.cursor].id < 0 {
				g.Act(seat, proto.ActDone, nil)
			} else {
				g.Act(seat, proto.ActUse, []byte{byte(list[t.cursor].id)})
			}
		}
	case proto.PhAim, proto.PhShot:
		switch {
		case letter == 'S':
			t.openOver(ovScores)
		case !g.CanAim(seat):
		case letter == 'W' || key == KeyEnter:
			t.openOver(ovWeapons)
			for num, one := range stores(&g.P[seat], true, false) {
				if one.id == g.P[seat].Weapon {
					t.cursor = num
				}
			}
		case letter == 'I':
			t.openOver(ovItems)
		case key == KeyPlus || key == KeyMinus || key == KeySpace:
			list := stores(&g.P[seat], true, false)
			for num, one := range list {
				if one.id == g.P[seat].Weapon {
					step := 1
					if key == KeyMinus {
						step = len(list) - 1
					}
					g.Act(seat, proto.ActWeapon, []byte{byte(list[(num+step)%len(list)].id)})
					break
				}
			}
		}
	}
	return WantNothing
}

func (t *Term) shopKey(g *game.Game, seat, key int, letter byte) {
	if g.P[seat].Done {
		return
	}
	list := shop(g)
	t.cursor = min(t.cursor, len(list)-1)
	one := list[t.cursor].id
	switch {
	case key == KeyUp || key == KeyDown:
		t.move(key, len(list))
	case key == KeyEnter || key == KeyFire && one < 0:
		g.Act(seat, proto.ActDone, nil)
	case key == KeyFire || key == KeyRight || key == KeyPlus:
		if one >= 0 {
			was := g.P[seat].Inv[one]
			g.Act(seat, proto.ActBuy, []byte{byte(one), 1})
			if g.P[seat].Inv[one] == was {
				t.screen.op(OpSound, CueNo)
			}
		}
	case key == KeyLeft || key == KeyMinus:
		if one >= 0 {
			g.Act(seat, proto.ActSell, []byte{byte(one), byte(items.All[one].Bundle)})
		}
	case letter >= 'A' && letter <= 'Z':
		for step := 1; step < len(list); step++ {
			at := (t.cursor + step) % len(list)
			if list[at].line[0] == letter {
				t.cursor = at
				break
			}
		}
	}
}

// pick: a weapon or an item out of what we have.
func (t *Term) pick(g *game.Game, seat, id int) {
	switch {
	case id < proto.NWeapons:
		g.Act(seat, proto.ActWeapon, []byte{byte(id)})
		t.openOver(ovNone)
	case items.IsGuidance(id):
		t.openOver(ovTarget)
		t.item = id
	case id == proto.IFuel:
		t.openOver(ovDrive)
	default:
		g.Act(seat, proto.ActUse, []byte{byte(id)})
	}
}

// Aim and Fire are the console's own aiming.
func (t *Term) Aim(g *game.Game, seat, angle, power int) {
	g.Act(seat, proto.ActAim, []byte{byte(angle), byte(power), byte(power >> 8)})
}

func (t *Term) Fire(g *game.Game, seat, angle, power int) {
	if t.screen.aim != nil {
		t.aimGone() // (it stopped when the button went down)
	}
	if !g.CanAim(seat) {
		return
	}
	g.Act(seat, proto.ActFire, []byte{byte(angle), byte(power), byte(power >> 8), byte(g.P[seat].Weapon), byte(t.guide), byte(t.target)})
	t.guide, t.target = proto.INone, proto.NoSeat
}
