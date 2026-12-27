package o2

// code is a letter's glyph (blank: the font has none).
var code = func() (table [128]uint8) {
	for num := range table {
		table[num] = GBlank
	}
	for at, letter := range "0123456789:$ ?LP+WERTUIOQSDFGHJKAZXCVBM.-x" {
		table[letter] = uint8(at)
	}
	table['='], table['Y'], table['N'], table['/'] = 43, 44, 45, 46
	return
}()

// Code is a letter's glyph.
func Code(letter byte) uint8 { return code[letter&127] }
