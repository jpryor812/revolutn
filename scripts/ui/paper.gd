extends RefCounted
## The company's paperwork, 1910: kraft envelopes, yellow cable forms, crate-label reds and
## greens, rubber stamps and typewriter ink. Every menu draws from here so they look like
## they came out of the same rusty filing cabinet in Puerto Platanera.
##
## Fonts are the ones every Mac ships with (no downloads): American Typewriter for anything
## typed, Rockwell for crate stencils, Bodoni for money, Bradley Hand for pencil notes. On
## another system Godot falls back to its own font.

const INK := Color("2b1d12")          # typewriter ribbon, a little brown
const PENCIL := Color("5d4a38")
const KRAFT := Color("d9bf8c")        # envelope paper
const KRAFT_DARK := Color("b8955a")
const FORM := Color("f4e3a1")         # the cable office's yellow form
const LEDGER := Color("f6efd9")       # ledger page
const RULE := Color("9bb4b8")         # ledger blue rule
const LABEL_RED := Color("c2362b")    # crate label red
const LABEL_GREEN := Color("1f5b3d")  # crate label green
const BANANA := Color("f2c230")
const NAVY := Color("1d2b45")
const STAMP_RED := Color(0.72, 0.12, 0.1, 0.85)
const STAMP_BLUE := Color(0.13, 0.22, 0.55, 0.8)
const ROT := Color("6b4a22")

static var _fonts := {}

static func _font(key: String, names: PackedStringArray, weight := 400, italic := false) -> Font:
	if not _fonts.has(key):
		var f := SystemFont.new()
		f.font_names = names
		f.font_weight = weight
		f.font_italic = italic
		f.fallbacks = [ThemeDB.fallback_font]
		_fonts[key] = f
	return _fonts[key]

static func typed() -> Font:
	return _font("typed", PackedStringArray(["American Typewriter", "Courier New", "Courier"]))

static func typed_bold() -> Font:
	return _font("typed_bold", PackedStringArray(["American Typewriter", "Courier New"]), 700)

static func stencil() -> Font:
	return _font("stencil", PackedStringArray(["Rockwell", "Copperplate", "Georgia"]), 700)

static func plate() -> Font:
	return _font("plate", PackedStringArray(["Copperplate", "Rockwell", "Georgia"]), 700)

static func money() -> Font:
	return _font("money", PackedStringArray(["Bodoni 72", "Didot", "Georgia"]), 700)

static func pencil() -> Font:
	return _font("pencil", PackedStringArray(["Bradley Hand", "Noteworthy", "Marker Felt"]), 700)

static func label(text: String, size: int, color: Color, font: Font = null, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", font if font else typed())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

## A flat box with square corners: paper is cut, not moulded.
static func sheet(bg: Color, border := Color.TRANSPARENT, width := 0, margin := 12, radius := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin * 0.6
	s.content_margin_bottom = margin * 0.6
	s.anti_aliasing = true
	return s

## Dollars the way the company's bank notes print them.
static func dollars(n: int) -> String:
	return ("−$%d" % -n) if n < 0 else ("$%d" % n)

## Hours as a ship's clerk writes them: "2 d 6 h", "14 h", "40 min".
static func span(minutes: float) -> String:
	var m := maxi(0, roundi(minutes))
	if m >= 1440:
		var d := m / 1440
		var h := (m % 1440) / 60
		return "%d d %d h" % [d, h] if h > 0 else "%d d" % d
	if m >= 60:
		return "%d h" % (m / 60)
	return "%d min" % m

## Day and hour of an absolute game minute: "Day 3, 6 pm".
static func when(abs_minute: float) -> String:
	var day := floori(abs_minute / 1440.0) + 1
	var h := floori(fposmod(abs_minute, 1440.0) / 60.0)
	var ampm := "am" if h < 12 else "pm"
	var h12 := h % 12
	return "Day %d, %d %s" % [day, 12 if h12 == 0 else h12, ampm]

## Green when fresh, banana-yellow at the turn, brown when it's gone.
static func freshness_color(f: float) -> Color:
	if f > 0.5:
		return LABEL_GREEN.lerp(BANANA, 1.0 - (f - 0.5) * 2.0)
	return BANANA.lerp(ROT, 1.0 - f * 2.0)
