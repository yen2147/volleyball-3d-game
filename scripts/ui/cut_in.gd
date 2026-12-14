class_name CutIn
extends Control
## Full-screen special-move cut-in: a slanted colour band with speed lines, the
## player's portrait sliding in and the move name slamming down. Frees itself.

var col := Color.ORANGE
var t := 0.0
var dur := 1.5
var lines: Array = []
var band: Control
var portraits: Array[Portrait] = []
var title_lbl: Label
var sub_lbl: Label

## players: [{"data": PlayerData, "c1": Color, "c2": Color}] (one, or two for a combo)
static func show_on(parent: Node, players: Array, title: String, sub: String, color: Color, length := 1.5) -> CutIn:
	var c := CutIn.new()
	c.col = color
	c.dur = length
	parent.add_child(c)
	c._build(players, title, sub)
	return c

func _build(players: Array, title: String, sub: String) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	for i in 26:
		lines.append([rng.randf(), rng.randf_range(0.3, 1.0), rng.randf_range(2.0, 7.0), rng.randf_range(1.6, 3.2)])
	band = Control.new()
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	band.draw.connect(_draw_band)
	add_child(band)
	var n := players.size()
	for i in n:
		var info: Dictionary = players[i]
		var p := Portrait.new()
		p.setup(info["data"], info["c1"], info["c2"], col)
		add_child(p)
		portraits.append(p)
	title_lbl = UIKit.label(title, 92, Color.WHITE, true)
	title_lbl.add_theme_constant_override("outline_size", 22)
	title_lbl.add_theme_color_override("font_outline_color", col.darkened(0.55))
	add_child(title_lbl)
	sub_lbl = UIKit.label(sub, 30, Color.WHITE, true)
	sub_lbl.add_theme_constant_override("outline_size", 10)
	sub_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	add_child(sub_lbl)
	_layout()

func _layout() -> void:
	var vp := get_viewport_rect().size
	var ph := vp.y * 0.86
	var pw := ph * 600.0 / 720.0
	var n := portraits.size()
	for i in n:
		var p := portraits[i]
		p.size = Vector2(pw, ph)
		p.set_meta("home", Vector2(vp.x * (0.04 if i == 0 else 0.26) - (pw * 0.1 if n == 1 else 0.0), vp.y - ph))
	title_lbl.size = Vector2.ZERO
	title_lbl.set_meta("home", Vector2(vp.x * (0.46 if n == 1 else 0.52), vp.y * 0.40))
	sub_lbl.set_meta("home", Vector2(vp.x * (0.47 if n == 1 else 0.53), vp.y * 0.40 + 118.0))

func _process(delta: float) -> void:
	t += delta
	var vp := get_viewport_rect().size
	var e_in := clampf(t / 0.22, 0.0, 1.0)
	e_in = 1.0 - pow(1.0 - e_in, 3.0)
	var out_t := clampf((t - (dur - 0.25)) / 0.25, 0.0, 1.0)
	for i in portraits.size():
		var p := portraits[i]
		var home: Vector2 = p.get_meta("home")
		var delay := 0.08 * i
		var k := clampf((t - delay) / 0.22, 0.0, 1.0)
		k = 1.0 - pow(1.0 - k, 3.0)
		p.position = home + Vector2(-vp.x * 0.6 * (1.0 - k) + 30.0 * t, 0) + Vector2(-vp.x * out_t, 0)
	var th: Vector2 = title_lbl.get_meta("home")
	var tk := clampf((t - 0.12) / 0.16, 0.0, 1.0)
	title_lbl.position = th + Vector2(vp.x * (1.0 - tk), 0) + Vector2(vp.x * out_t, 0)
	title_lbl.scale = Vector2.ONE * (1.0 + 0.25 * maxf(0.0, 1.0 - (t - 0.28) / 0.12) * float(t > 0.28))
	var sh: Vector2 = sub_lbl.get_meta("home")
	sub_lbl.position = sh + Vector2(vp.x * (1.0 - clampf((t - 0.2) / 0.16, 0.0, 1.0)), 0) + Vector2(vp.x * out_t, 0)
	modulate.a = 1.0 - out_t
	band.set_meta("k", e_in)
	band.queue_redraw()
	if t >= dur:
		queue_free()

func _draw_band() -> void:
	var vp := band.size
	var k: float = band.get_meta("k", 0.0)
	band.draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.45 * k))
	# slanted band across the screen
	var h := vp.y * 0.62 * k
	var cy := vp.y * 0.56
	var sl := vp.y * 0.18
	var pts := PackedVector2Array([Vector2(0, cy - h / 2 + sl), Vector2(vp.x, cy - h / 2 - sl), Vector2(vp.x, cy + h / 2 - sl), Vector2(0, cy + h / 2 + sl)])
	band.draw_colored_polygon(pts, Color(col, 0.88))
	var edge := Color(col.lightened(0.6), 0.9)
	band.draw_line(pts[0], pts[1], edge, 6.0)
	band.draw_line(pts[3], pts[2], edge, 6.0)
	# speed lines streaming left
	for ln in lines:
		var y: float = cy - h / 2.0 + float(ln[0]) * h
		var speed: float = ln[3]
		var x := fposmod(vp.x * (1.0 - t * speed * 0.7 + float(ln[0]) * 3.0), vp.x * 1.4) - vp.x * 0.2
		var lw: float = ln[2]
		var length := vp.x * 0.35 * float(ln[1])
		var yy := y - (x / vp.x - 0.5) * sl * 2.0
		band.draw_line(Vector2(x, yy), Vector2(x + length, yy - length / vp.x * sl * 2.0), Color(1, 1, 1, 0.35 * k), lw)
	# flash on entry
	if t < 0.12:
		band.draw_rect(Rect2(Vector2.ZERO, vp), Color(1, 1, 1, 0.6 * (1.0 - t / 0.12)))
