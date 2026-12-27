// o2gen writes what the Odyssey 2's client shares with the server: the ops,
// the shapes, HELLO, its own screens (src/o2).
//
//	o2gen OUTDIR
package main

import (
	"bytes"
	"io"
	"log"
	"os"
	"path/filepath"

	"fujibarrage/internal/o2term"
)

func main() {
	log.SetFlags(0)
	if len(os.Args) != 2 {
		log.Fatal("o2gen OUTDIR")
	}
	var fail error
	plain := func(write func(io.Writer)) func(io.Writer) { return write }
	for name, write := range map[string]func(io.Writer){
		"gdefs.inc":  plain(o2term.Defs),
		"gshape.inc": plain(o2term.ShapeTable),
		"gwords.inc": plain(o2term.BlankWords),
		"ghello.inc": plain(o2term.HelloBytes),
		"glocal.inc": func(out io.Writer) { fail = o2term.LocalScreens(out) },
	} {
		var text bytes.Buffer
		write(&text)
		if fail != nil {
			log.Fatal(fail)
		}
		if err := os.WriteFile(filepath.Join(os.Args[1], name), text.Bytes(), 0o644); err != nil {
			log.Fatal(err)
		}
	}
}
