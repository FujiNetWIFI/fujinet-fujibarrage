package o2

import "math"

// The fitter: a field (a byte a pixel, PicW by PicH, 1 dirt) out of the grid
// and the characters the tanks leave. First the grid's loads for the whole
// picture; then the characters one at a time, each where it mends the most;
// then each taken up and put down again. A character can only add dirt, so
// the second time round the grid is not asked for what a character covers.

const (
	halfRows  = PicH / 2 // the fitter's rows are two lines, a glyph's row
	halfBlock = GridH / 2
	across    = PicW - 7
	never     = -1e9
	minChar   = 6.0  // pixels a character must mend
	minLoad   = 24.0 // ...and a load
)

// TankChar is a tank standing with its foot on line y, its middle at x.
func TankChar(x, y int, ink uint8) Char {
	return Char{X: min(max(x-4, 0), PicW-8), Y: min(max(y-8, 0), PicH-8) &^ 1, Glyph: GPeak, From: 3, Ink: ink}
}

// Inside is what a hole within solid ground costs.
var Inside = 1.8

type shape struct {
	glyph, from uint8
	rows        [][2]int
}

var fills = func() (out []shape) {
	for _, glyph := range []uint8{GBlock, GRise, GFall} {
		for from := uint8(0); from < 7; from++ {
			one := shape{glyph: glyph, from: from}
			for row := from; row < 7; row++ {
				dots := [2]int{8, 0}
				for dot := 0; dot < 8; dot++ {
					if shapes[glyph][row]>>(7-dot)&1 != 0 {
						dots[0], dots[1] = min(dots[0], dot), dot+1
					}
				}
				one.rows = append(one.rows, dots)
			}
			out = append(out, one)
		}
	}
	return
}()

type fitter struct {
	want   []uint8
	weight []float64 // what a wrong pixel costs
	hide   []bool
	busy   []int
	ground []uint8
	shown  []uint8
	save   [][]float64 // a shape's saving at every place
	pic    Picture
	ones   int // characters free
}

// Fit fits a field. The tanks' own characters are taken first.
func Fit(want []uint8, tanks []Char) Picture {
	fit := &fitter{want: want, weight: make([]float64, PicW*PicH), hide: make([]bool, PicW*PicH), ones: MaxSingles - len(tanks)}
	for at := range fit.weight {
		fit.weight[at] = 1
		if inside(want, at%PicW, at/PicW) {
			fit.weight[at] = Inside // (a stripe of sky in a hill is worse than a rough edge)
		}
	}
	for _, tank := range tanks {
		for row := tank.Y; row < min(tank.Y+16, PicH); row++ { // its place, and what it stands on
			for col := max(tank.X-1, 0); col < min(tank.X+9, PicW); col++ {
				if row >= tank.Y+8 && want[row*PicW+col] != 0 {
					fit.weight[row*PicW+col] = 8
				} else {
					fit.weight[row*PicW+col] = 6
				}
			}
		}
	}
	best, least := Picture{}, math.Inf(1)
	for round := 0; round < 4; round++ {
		fit.grid()
		fit.chars(tanks)
		total := 0.0
		for at, val := range fit.shown {
			if val != want[at] {
				total += fit.weight[at]
			}
		}
		if total < least {
			least = total
			best = Picture{Loads: fit.pic.Loads, Quads: append([]Quad(nil), fit.pic.Quads...), Singles: append([]Char(nil), fit.pic.Singles...)}
		}
		for at := range fit.hide {
			fit.hide[at] = fit.shown[at] != fit.ground[at]
		}
	}
	best.Tanks = tanks
	return best
}

// inside: dirt with dirt all round it.
func inside(want []uint8, col, row int) bool {
	for _, by := range [][2]int{{0, 0}, {0, -8}, {0, 8}, {-5, 0}, {5, 0}} {
		x, y := min(max(col+by[0], 0), PicW-1), min(max(row+by[1], 0), PicH-1)
		if want[y*PicW+x] == 0 {
			return false
		}
	}
	return true
}

// grid is a least-cost choice, a grid row at a time: a row is whole, or cut
// once or twice by another load. A pattern changes for nothing where the
// grid's own rows meet.
func (fit *fitter) grid() {
	var cost [2][Cols][halfRows + 1]float64 // [lit][column], summed down
	for col := 0; col < Cols; col++ {
		for row := 0; row < halfRows; row++ {
			var sum [2]float64
			for line := 2 * row; line < 2*row+2; line++ {
				for at := line*PicW + col*ColW; at < line*PicW+(col+1)*ColW; at++ {
					if !fit.hide[at] {
						sum[1-fit.want[at]] += fit.weight[at]
					}
				}
			}
			for lit := range sum {
				cost[lit][col][row+1] = cost[lit][col][row] + sum[lit]
			}
		}
	}
	type part struct {
		row  int
		cols uint16
		load bool
	}
	stretch := func(from, to int, load bool) (uint16, float64) {
		body, total, cols := from, 0.0, uint16(0)
		if load {
			body += Seam / 2
			total += minLoad
		}
		for col := 0; col < Cols; col++ {
			total += cost[0][col][body] - cost[0][col][from]
			off, lit := cost[0][col][to]-cost[0][col][body], cost[1][col][to]-cost[1][col][body]
			if lit < off {
				cols |= 1 << col
				total += lit
			} else {
				total += off
			}
		}
		return cols, total
	}
	type way struct {
		cost  float64
		parts []part
	}
	var ways [MaxLoads]way
	for num := range ways {
		if num > 0 {
			ways[num].cost = math.Inf(1)
		}
	}
	for top := 0; top < halfRows; top += halfBlock {
		var next [MaxLoads]way
		for num := range next {
			next[num].cost = math.Inf(1)
		}
		end := top + halfBlock
		put := func(used int, total float64, parts ...part) {
			for have := 0; have+used < MaxLoads; have++ {
				if sum := ways[have].cost + total; sum < next[have+used].cost {
					next[have+used] = way{sum, append(append([]part(nil), ways[have].parts...), parts...)}
				}
			}
		}
		cols, total := stretch(top, end, false)
		put(0, total, part{top, cols, false})
		const apart = AfterLoad / 2
		for one := top + 1; one <= end-apart; one++ {
			first, was := stretch(top, one, false)
			second, now := stretch(one, end, true)
			put(1, was+now, part{top, first, false}, part{one, second, true})
			for two := one + apart; two <= end-apart; two++ {
				second, now := stretch(one, two, true)
				third, last := stretch(two, end, true)
				put(2, was+now+last, part{top, first, false}, part{one, second, true}, part{two, third, true})
			}
		}
		ways = next
	}
	best := 0
	for num := range ways {
		if ways[num].cost < ways[best].cost {
			best = num
		}
	}
	fit.pic.Loads = []Load{{}}
	for _, one := range ways[best].parts {
		if one.load {
			fit.pic.Loads = append(fit.pic.Loads, Load{Row: 2 * one.row})
		}
		load := &fit.pic.Loads[len(fit.pic.Loads)-1]
		for col := 0; col < Cols; col++ {
			load.Cols[col] |= uint8(one.cols>>col&1) << (one.row / halfBlock)
		}
	}
	fit.ground = fit.pic.Ground()
}

func (fit *fitter) chars(tanks []Char) {
	fit.shown = append([]uint8(nil), fit.ground...)
	fit.busy = make([]int, PicW*PicH)
	fit.pic.Quads, fit.pic.Singles = nil, nil
	for _, tank := range tanks {
		fit.cells(tank, 1)
	}
	fit.save = make([][]float64, len(fills))
	for num := range fit.save {
		fit.save[num] = make([]float64, halfRows*across)
	}
	fit.measure(0, 0, PicW, halfRows)
	for num := 0; num < MaxQuads && fit.putQuad(); num++ {
	}
	for num := 0; num < fit.ones && fit.putOne(); num++ {
	}
	for again := 0; again < 3; again++ {
		for num := len(fit.pic.Quads); num > 0; num-- {
			first := fit.pic.Quads[0]
			fit.pic.Quads = fit.pic.Quads[1:]
			for _, ch := range first.At {
				fit.lift(ch)
			}
			fit.putQuad()
		}
		for num := len(fit.pic.Singles); num > 0; num-- {
			first := fit.pic.Singles[0]
			fit.pic.Singles = fit.pic.Singles[1:]
			fit.lift(first)
			fit.putOne()
		}
	}
}

// measure works out what every shape saves at each place that touches the
// pixels from (left, top) wide by high (rows of two lines).
func (fit *fitter) measure(left, top, wide, high int) {
	rowFrom, rowTo := max(0, top-6), min(halfRows, top+high)
	colFrom, colTo := max(0, left-7), min(across, left+wide)
	const pitch = PicW + 1
	sums := make([]float64, halfRows*pitch)
	for row := rowFrom; row < min(halfRows, rowTo+6); row++ {
		run := 0.0
		for col := 0; col < PicW; col++ {
			sums[row*pitch+col] = run
			for line := 2 * row; line < 2*row+2; line++ {
				at := line*PicW + col
				switch {
				case fit.busy[at] != 0:
					run += never
				case fit.shown[at] != 0:
				case fit.want[at] != 0:
					run += fit.weight[at]
				default:
					run -= fit.weight[at]
				}
			}
		}
		sums[row*pitch+PicW] = run
	}
	for num, one := range fills {
		for row := rowFrom; row < rowTo; row++ {
			for col := colFrom; col < colTo; col++ {
				total := 0.0
				if row+len(one.rows) > halfRows {
					total = never
				} else {
					for down, dots := range one.rows {
						base := (row+down)*pitch + col
						if sums[base+8]-sums[base] < never/2 {
							total = never
							break
						}
						total += sums[base+dots[1]] - sums[base+dots[0]]
					}
				}
				fit.save[num][row*across+col] = total
			}
		}
	}
}

func (fit *fitter) cells(ch Char, step int) {
	for line := ch.Y; line < min(ch.Y+ch.Lines(), PicH); line++ {
		for col := ch.X; col < ch.X+8; col++ {
			fit.busy[line*PicW+col] += step
		}
	}
}

func (fit *fitter) put(ch Char) {
	fit.cells(ch, 1)
	ch.Draw(fit.shown, 1)
	fit.measure(ch.X, ch.Y/2, 8, ch.Lines()/2)
}

func (fit *fitter) lift(ch Char) {
	fit.cells(ch, -1)
	for line := ch.Y; line < ch.Y+ch.Lines(); line++ {
		copy(fit.shown[line*PicW+ch.X:line*PicW+ch.X+8], fit.ground[line*PicW+ch.X:])
	}
	fit.measure(ch.X, ch.Y/2, 8, ch.Lines()/2)
}

func (fit *fitter) putOne() bool {
	most, which, where := minChar, -1, 0
	for num, save := range fit.save {
		for at, val := range save {
			if val > most {
				most, which, where = val, num, at
			}
		}
	}
	if which < 0 {
		return false
	}
	ch := Char{X: where % across, Y: where / across * 2, Glyph: fills[which].glyph, From: fills[which].from}
	fit.put(ch)
	fit.pic.Singles = append(fit.pic.Singles, ch)
	return true
}

// putQuad: the chip draws all four as tall as the last, so they share From.
func (fit *fitter) putQuad() bool {
	bestSave, bestAt, bestFrom := 2*minChar, -1, uint8(0)
	var chosen [4]int
	most, pick := make([]float64, halfRows*across), make([]int, halfRows*across)
	for from := uint8(0); from < 7; from++ {
		for at := range pick {
			pick[at], most[at] = -1, 0
		}
		for num, one := range fills {
			if one.from != from {
				continue
			}
			for at, save := range fit.save[num] {
				if save < never/2 {
					most[at] = never // (another is here: not even a blank)
				} else if save > most[at] {
					most[at], pick[at] = save, num
				}
			}
		}
		for row := 0; row+7-int(from) <= halfRows; row++ {
			for col := 0; col+48 < across; col++ {
				at := row*across + col
				if total := most[at] + most[at+16] + most[at+32] + most[at+48]; total > bestSave {
					bestSave, bestAt, bestFrom = total, at, from
					chosen = [4]int{pick[at], pick[at+16], pick[at+32], pick[at+48]}
				}
			}
		}
	}
	if bestAt < 0 {
		return false
	}
	var qd Quad
	for num := range qd.At {
		ch := Char{X: bestAt%across + 16*num, Y: bestAt / across * 2, Glyph: GBlank, From: bestFrom}
		if chosen[num] >= 0 {
			ch.Glyph = fills[chosen[num]].glyph
		}
		qd.At[num] = ch
		fit.put(ch)
	}
	fit.pic.Quads = append(fit.pic.Quads, qd)
	return true
}
