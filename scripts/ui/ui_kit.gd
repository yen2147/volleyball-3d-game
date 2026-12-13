class_name UIKit
extends RefCounted
## Theme and widget helpers shared by every screen.

const ORANGE := Color("ff8a3d")
const ORANGE_D := Color("d9661f")
const NAVY := Color("141b33")
const NAVY_L := Color("222c52")
const NAVY_XL := Color("2f3b6b")
const INK := Color("f4f6ff")
const MUTED := Color("9aa6cf")
const GOLD := Color("ffd23f")
const GREEN := Color("4fd18b")
const RED := Color("ff5d5d")
const BLUE := Color("4da3ff")
const CYAN := Color(0.25, 0.95, 1.0)

static var font_med: Font
static var font_black: Font
static var theme: Theme

static func init_theme() -> Theme:
	if theme:
		return theme
	font_med = load("res://assets/fonts/ui_medium.ttf")
	font_black = load("res://assets/fonts/ui_black.ttf")
	theme = Theme.new()
	theme.default_font = font_med
	theme.default_font_size = 26
	theme.set_stylebox("normal", "Button", _sb(NAVY_XL, 16, Color(1, 1, 1, 0.08)))
	theme.set_stylebox("hover", "Button", _sb(NAVY_XL.lightened(0.12), 16, ORANGE))
	theme.set_stylebox("pressed", "Button", _sb(ORANGE_D, 16, ORANGE))
	theme.set_stylebox("focus", "Button", _sb(Color(0, 0, 0, 0), 16, ORANGE, 3))
	theme.set_stylebox("disabled", "Button", _sb(NAVY_L, 16, Color(1, 1, 1, 0.04)))
	theme.set_color("font_color", "Button", INK)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", MUTED.darkened(0.3))
	theme.set_stylebox("panel", "PanelContainer", _sb(Color(NAVY, 0.92), 22, Color(1, 1, 1, 0.06)))
	theme.set_stylebox("panel", "Panel", _sb(Color(NAVY, 0.92), 22, Color(1, 1, 1, 0.06)))
	theme.set_color("font_color", "Label", INK)
	theme.set_stylebox("panel", "TooltipPanel", _sb(NAVY, 8, ORANGE))
	var sb_bg := _sb(NAVY_L, 10, Color(0, 0, 0, 0))
	var sb_fill := _sb(ORANGE, 10, Color(0, 0, 0, 0))
	theme.set_stylebox("background", "ProgressBar", sb_bg)
	theme.set_stylebox("fill", "ProgressBar", sb_fill)
	theme.set_stylebox("slider", "HSlider", _sb(NAVY_L, 8, Color(0, 0, 0, 0)))
	theme.set_stylebox("grabber_area", "HSlider", _sb(ORANGE, 8, Color(0, 0, 0, 0)))
	theme.set_stylebox("grabber_area_highlight", "HSlider", _sb(ORANGE, 8, Color(0, 0, 0, 0)))
	var grab := _circle_tex(28, Color.WHITE)
	theme.set_icon("grabber", "HSlider", grab)
	theme.set_icon("grabber_highlight", "HSlider", grab)
	var vs := StyleBoxFlat.new()
	vs.bg_color = Color(1, 1, 1, 0.15)
	vs.set_corner_radius_all(6)
	theme.set_stylebox("grabber", "VScrollBar", vs)
	theme.set_stylebox("grabber_highlight", "VScrollBar", vs)
	theme.set_stylebox("grabber_pressed", "VScrollBar", vs)
	theme.set_stylebox("scroll", "VScrollBar", StyleBoxEmpty.new())
	return theme

static func _circle_tex(sz: int, c: Color) -> ImageTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in sz:
		for x in sz:
			var d := Vector2(x - sz / 2.0 + 0.5, y - sz / 2.0 + 0.5).length()
			img.set_pixel(x, y, Color(c, clampf(sz / 2.0 - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

static func _sb(bg: Color, radius := 14, border := Color(0, 0, 0, 0), bw := 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(bw if border.a > 0.0 else 0)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	s.anti_aliasing = true
	return s

static func label(text: String, size := 26, color := INK, black := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if black:
		l.add_theme_font_override("font", font_black)
	return l

static func title(text: String, size := 54) -> Label:
	var l := label(text, size, INK, true)
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.45))
	return l

static func button(text: String, cb: Callable, size := 28, min_w := 260, accent := false) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size = Vector2(min_w, maxf(64.0, size * 2.2))
	if accent:
		b.add_theme_stylebox_override("normal", _sb(ORANGE, 16, ORANGE.lightened(0.3)))
		b.add_theme_stylebox_override("hover", _sb(ORANGE.lightened(0.1), 16, Color.WHITE))
		b.add_theme_font_override("font", font_black)
	b.pressed.connect(func():
		Sfx.play("click")
		cb.call())
	b.focus_mode = Control.FOCUS_ALL
	return b

static func panel(margin := 24) -> PanelContainer:
	var p := PanelContainer.new()
	var sb: StyleBoxFlat = theme.get_stylebox("panel", "PanelContainer").duplicate()
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin
	sb.content_margin_bottom = margin
	p.add_theme_stylebox_override("panel", sb)
	return p

static func vbox(sep := 14) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v

static func hbox(sep := 14) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h

static func spacer(w := 0, h := 0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h)
	return c

static func expand(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

static func color_chip(c: Color, size := Vector2(26, 26)) -> Panel:
	var p := Panel.new()
	p.custom_minimum_size = size
	p.add_theme_stylebox_override("panel", _sb(c, 8, Color(1, 1, 1, 0.3)))
	return p

static func scroll(child: Control) -> DragScroll:
	var s := DragScroll.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(child)
	return s

static func bar(value: float, max_v: float, col := ORANGE, w := 160.0) -> ProgressBar:
	var b := ProgressBar.new()
	b.max_value = max_v
	b.value = value
	b.show_percentage = false
	b.custom_minimum_size = Vector2(w, 14)
	var f := _sb(col, 7)
	f.content_margin_top = 0
	f.content_margin_bottom = 0
	b.add_theme_stylebox_override("fill", f)
	var bg := _sb(NAVY_L.darkened(0.2), 7)
	bg.content_margin_top = 0
	bg.content_margin_bottom = 0
	b.add_theme_stylebox_override("background", bg)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b

static func stat_color(v: float) -> Color:
	if v >= 80:
		return GOLD
	if v >= 65:
		return GREEN
	if v >= 50:
		return BLUE
	return MUTED

## ◀ value ▶ cycling selector. `get_text(i)` returns the label; on_change(i) is called on change.
static func selector(count: int, start: int, get_text: Callable, on_change: Callable, w := 360) -> HBoxContainer:
	var h := hbox(8)
	var idx := [start]
	var lbl := label(get_text.call(start), 26, INK, true)
	lbl.custom_minimum_size.x = w
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var prev := button("◀", func():
		idx[0] = (idx[0] - 1 + count) % count
		lbl.text = get_text.call(idx[0])
		on_change.call(idx[0]), 26, 64)
	var nxt := button("▶", func():
		idx[0] = (idx[0] + 1) % count
		lbl.text = get_text.call(idx[0])
		on_change.call(idx[0]), 26, 64)
	h.add_child(prev)
	h.add_child(lbl)
	h.add_child(nxt)
	return h

static func row(label_text: String, ctrl: Control, lw := 200) -> HBoxContainer:
	var h := hbox(16)
	var l := label(label_text, 26, MUTED)
	l.custom_minimum_size.x = lw
	h.add_child(l)
	h.add_child(ctrl)
	return h
