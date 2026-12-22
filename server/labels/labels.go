// Package labels draws QR code labels as a PDF in the exact size of the label stock.
package labels

import (
	"io"
	"strings"

	"codeberg.org/go-pdf/fpdf"
	"golang.org/x/image/font/gofont/gobold"
	"golang.org/x/image/font/gofont/gomonobold"
	"golang.org/x/image/font/gofont/goregular"
	"rsc.io/qr"

	"kruschtelkiste/store"
)

// Format is one kind of label stock. All measures are in millimetres.
type Format struct {
	ID   string `json:"id"`
	Name string `json:"name"`
	// Sheet is the number of labels on an A4 sheet, or 0 for a label printer with one label per page.
	Sheet int `json:"sheet"`

	w, h       float64
	cols, rows int
	// padX and padY keep clear of the area that printers cannot reach.
	padX, padY float64
	// maxQR limits the code on labels that have room to spare.
	maxQR float64
}

func sheet(id, name string, w, h float64) Format {
	return Format{ID: id, Name: name, Sheet: 24, w: w, h: h, cols: 3, rows: 8, padX: 6, padY: 5, maxQR: 22}
}

// Formats lists the supported stock. The label grid is centred on every A4 sheet.
var Formats = []Format{
	sheet("a4-66x33.8", "HERMA 4670: A4-Bogen, 24 Stück, 66 × 33,8 mm", 66, 33.8),
	sheet("a4-70x37", "HERMA 4464: A4-Bogen, 24 Stück, 70 × 37 mm", 70, 37),
	sheet("a4-70x36", "HERMA 4360: A4-Bogen, 24 Stück, 70 × 36 mm", 70, 36),
	sheet("a4-70x33.8", "HERMA 4263: A4-Bogen, 24 Stück, 70 × 33,8 mm", 70, 33.8),
	{ID: "62x29", Name: "Labeldrucker, 62 × 29 mm", w: 62, h: 29, padX: 2, padY: 3.1, maxQR: 20},
	{ID: "23x23", Name: "Labeldrucker, 23 × 23 mm (nur Code)", w: 23, h: 23, padX: 3, padY: 3},
}

type Options struct {
	Format string
	// Address is the server that the codes point to.
	Address string
	// Skip leaves out labels at the start of the first sheet that are already used.
	Skip int
	// DX and DY shift everything, for printers that feed the sheet slightly off.
	DX, DY float64
	// Frame draws the outlines, to check the position on plain paper.
	Frame bool
}

const (
	dot   = 25.4 / 300 // label printers have 300 dpi; whole dots keep the code sharp
	quiet = 4          // empty modules a QR code needs on each side
	mm    = 25.4 / 72  // one point
)

// Write renders the labels.
func Write(w io.Writer, all []store.Label, o Options) error {
	var f Format
	for _, x := range Formats {
		if x.ID == o.Format {
			f = x
		}
	}
	switch {
	case f.ID == "":
		return store.Invalid("Dieses Etikett kenne ich nicht.")
	case len(all) == 0:
		return store.Invalid("Bitte mindestens ein Etikett auswählen.")
	case f.Sheet == 0:
		o.Skip = 0
	case o.Skip < 0 || o.Skip >= f.Sheet:
		return store.Invalid("So viele Etiketten hat der Bogen nicht.")
	}
	if !(o.DX >= -10 && o.DX <= 10 && o.DY >= -10 && o.DY <= 10) {
		return store.Invalid("Die Verschiebung darf höchstens 10 mm betragen.")
	}

	page := fpdf.SizeType{Wd: f.w, Ht: f.h}
	if f.Sheet > 0 {
		page = fpdf.SizeType{Wd: 210, Ht: 297}
	}
	pdf := fpdf.NewCustom(&fpdf.InitType{UnitStr: "mm", Size: page})
	pdf.SetTitle("Etiketten", true)
	pdf.SetMargins(0, 0, 0)
	pdf.SetAutoPageBreak(false, 0)
	pdf.SetCellMargin(0)
	pdf.AddUTF8FontFromBytes("go", "", goregular.TTF)
	pdf.AddUTF8FontFromBytes("go", "B", gobold.TTF)
	pdf.AddUTF8FontFromBytes("mono", "B", gomonobold.TTF)

	for n, l := range all {
		x, y := 0.0, 0.0
		if f.Sheet > 0 {
			pos := (n + o.Skip) % f.Sheet
			if n == 0 || pos == 0 {
				pdf.AddPage()
			}
			x = (page.Wd-float64(f.cols)*f.w)/2 + float64(pos%f.cols)*f.w
			y = (page.Ht-float64(f.rows)*f.h)/2 + float64(pos/f.cols)*f.h
		} else {
			pdf.AddPage()
		}
		if err := draw(pdf, f, l, x+o.DX, y+o.DY, o); err != nil {
			return err
		}
	}
	return pdf.Output(w)
}

func draw(pdf *fpdf.Fpdf, f Format, l store.Label, x, y float64, o Options) error {
	code, err := qr.Encode(o.Address+"/o/"+l.Code, qr.M)
	if err != nil {
		return err
	}
	if o.Frame {
		pdf.SetLineWidth(0.1)
		pdf.Rect(x, y, f.w, f.h, "D")
	}
	n := float64(code.Size)
	small := f.maxQR == 0
	room := f.h - 2*f.padY
	const codeSize = 8.0 // points
	if small {
		// Only the code and its short text: the margin of the label serves as quiet zone at the top.
		module := dots((room - codeSize*mm) / (n + quiet - 1))
		modules(pdf, code, x+(f.w-n*module)/2, y+f.padY, module)
		pdf.SetFont("mono", "B", codeSize)
		line(pdf, x, y+f.h-f.padY-codeSize*mm, f.w, codeSize, "C", l.Code)
		return nil
	}

	module := dots(min(room, f.maxQR) / n)
	size := n * module
	modules(pdf, code, x+f.padX, y+(f.h-size)/2, module)

	left := x + f.padX + size + quiet*module
	width := x + f.w - f.padX - left
	top := y + f.padY
	bottom := y + f.h - f.padY - codeSize*mm
	pdf.SetFont("mono", "B", codeSize)
	line(pdf, left, bottom, width, codeSize, "L", l.Code)

	path := strings.Join(l.Path, " → ")
	pathRoom := 0.0
	if path != "" {
		pathRoom = 2 * lineHeight(7)
	}
	used := text(pdf, "B", []float64{14, 12, 10, 8.5}, left, top, width, bottom-top-pathRoom-1, l.Name)
	if path != "" {
		text(pdf, "", []float64{7}, left, top+used+0.6, width, bottom-top-used-0.6, path)
	}
	return nil
}

// dots rounds a module down to whole printer dots.
func dots(module float64) float64 { return float64(int(module/dot+1e-6)) * dot }

func modules(pdf *fpdf.Fpdf, code *qr.Code, x, y, size float64) {
	pdf.SetFillColor(0, 0, 0)
	for row := range code.Size {
		for col := 0; col < code.Size; {
			run := 0
			for col+run < code.Size && code.Black(col+run, row) {
				run++
			}
			if run > 0 {
				pdf.Rect(x+float64(col)*size, y+float64(row)*size, float64(run)*size, size, "F")
			}
			col += run + 1
		}
	}
}

func lineHeight(points float64) float64 { return points * mm * 1.15 }

func line(pdf *fpdf.Fpdf, x, y, w, points float64, align, s string) {
	pdf.SetXY(x, y)
	pdf.CellFormat(w, points*mm, s, "", 0, align+"M", false, 0, "")
}

// text sets s in the largest size that fits and cuts it off if none does. It returns the height used.
func text(pdf *fpdf.Fpdf, style string, sizes []float64, x, y, w, h float64, s string) float64 {
	var lines []string
	var size float64
	for _, size = range sizes {
		pdf.SetFont("go", style, size)
		var whole bool
		lines, whole = wrap(pdf, s, w)
		if whole && float64(len(lines))*lineHeight(size) <= h {
			break
		}
	}
	if fit := max(1, int(h/lineHeight(size)+1e-6)); len(lines) > fit {
		last := []rune(lines[fit-1])
		for len(last) > 0 && pdf.GetStringWidth(string(last)+"…") > w {
			last = last[:len(last)-1]
		}
		lines = append(lines[:fit-1], strings.TrimSpace(string(last))+"…")
	}
	for n, s := range lines {
		line(pdf, x, y+float64(n)*lineHeight(size), w, size, "L", s)
	}
	return float64(len(lines)) * lineHeight(size)
}

// wrap breaks s into lines. whole is false if a single word had to be split.
func wrap(pdf *fpdf.Fpdf, s string, w float64) (lines []string, whole bool) {
	whole = true
	current := ""
	for _, word := range strings.Fields(s) {
		if next := strings.TrimSpace(current + " " + word); pdf.GetStringWidth(next) <= w {
			current = next
			continue
		}
		if current != "" {
			lines = append(lines, current)
		}
		current = ""
		for _, r := range word {
			if current != "" && pdf.GetStringWidth(current+string(r)) > w {
				lines = append(lines, current)
				current, whole = "", false
			}
			current += string(r)
		}
	}
	return append(lines, current), whole
}
