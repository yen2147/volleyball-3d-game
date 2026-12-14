class_name TouchControls
extends Control
## Multi-touch on-screen controls: floating joystick on the left half,
## action buttons on the right. Reads InputEventScreenTouch/Drag directly so
## the stick and a button can be held at the same time.

var stick_center := Vector2.ZERO
var stick_pos := Vector2.ZERO
var stick_idx := -1
var move := Vector2.ZERO
var a_just := false
var b_just := false
var tip_just := false
var sp_just := false
var sp_state := ""          # "" hidden, "ready" (熱血滿), "armed"
var pause_just := false
var held := {}            # touch index -> button name
var flash := {}           # button -> time
var labels := {"a": "擊球", "b": "跳躍", "tip": "吊球", "sp": "必殺"}
var enabled := true
var safe := Rect2()
var hint_a := ""
var hint_b := ""

const STICK_R := 95.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _btn_layout() -> Dictionary:
	var r := get_rect()
	var right := r.size.x - safe.position.x - 40.0
	var bottom := r.size.y - 50.0
	return {
		"a": {"c": Vector2(right - 95.0, bottom - 105.0), "r": 92.0},
		"b": {"c": Vector2(right - 285.0, bottom - 55.0), "r": 70.0},
		"tip": {"c": Vector2(right - 70.0, bottom - 300.0), "r": 52.0},
		"sp": {"c": Vector2(right - 255.0, bottom - 235.0), "r": 54.0},
		"pause": {"c": Vector2(r.size.x - safe.position.x - 60.0, 56.0), "r": 40.0},
	}

func _input(ev: InputEvent) -> void:
	if not enabled or not visible:
		return
	if ev is InputEventScreenTouch:
		var t := ev as InputEventScreenTouch
		var p := t.position
		if t.pressed:
			var hit := _hit_button(p)
			if hit != "":
				held[t.index] = hit
				flash[hit] = Time.get_ticks_msec()
				match hit:
					"a":
						a_just = true
					"b":
						b_just = true
					"tip":
						tip_just = true
					"sp":
						sp_just = true
					"pause":
						pause_just = true
				get_viewport().set_input_as_handled()
			elif p.x < get_rect().size.x * 0.5 and stick_idx == -1:
				stick_idx = t.index
				stick_center = p
				stick_pos = p
				get_viewport().set_input_as_handled()
		else:
			if t.index == stick_idx:
				stick_idx = -1
				move = Vector2.ZERO
			held.erase(t.index)
		queue_redraw()
	elif ev is InputEventScreenDrag:
		var d := ev as InputEventScreenDrag
		if d.index == stick_idx:
			stick_pos = d.position
			var off := stick_pos - stick_center
			if off.length() > STICK_R:
				stick_center = stick_pos - off.normalized() * STICK_R
				off = stick_pos - stick_center
			move = Vector2(off.x, -off.y) / STICK_R
			if move.length() < 0.18:
				move = Vector2.ZERO
			queue_redraw()
			get_viewport().set_input_as_handled()

func _hit_button(p: Vector2) -> String:
	var lay := _btn_layout()
	for k in lay:
		if k == "sp" and sp_state == "":
			continue
		var b: Dictionary = lay[k]
		if p.distance_to(b["c"]) <= float(b["r"]) * 1.25:
			return k
	return ""

func consume() -> Dictionary:
	var out := {"move": move, "a": a_just, "b": b_just, "tip": tip_just, "sp": sp_just, "pause": pause_just}
	a_just = false
	b_just = false
	tip_just = false
	sp_just = false
	pause_just = false
	return out

func is_held(btn: String) -> bool:
	return held.values().has(btn)

func _process(_d: float) -> void:
	if visible:
		queue_redraw()

func _draw() -> void:
	if not enabled:
		return
	var lay := _btn_layout()
	var now := Time.get_ticks_msec()
	var font := UIKit.font_black
	for k in lay:
		if k == "sp" and sp_state == "":
			continue
		var b: Dictionary = lay[k]
		var c: Vector2 = b["c"]
		var r: float = b["r"]
		var pressed := is_held(k) or now - int(flash.get(k, 0)) < 120
		var base := Color(1, 1, 1, 0.16)
		var ring := Color(1, 1, 1, 0.55)
		if k == "a":
			base = Color(UIKit.ORANGE, 0.45 if not pressed else 0.85)
			ring = UIKit.ORANGE.lightened(0.3)
		elif k == "b":
			base = Color(UIKit.BLUE, 0.38 if not pressed else 0.8)
			ring = UIKit.BLUE.lightened(0.3)
		elif k == "sp":
			var pulse := 0.5 + 0.5 * sin(now * 0.012)
			base = Color(UIKit.GOLD, 0.45 + 0.35 * pulse) if sp_state == "ready" else Color(1.0, 0.35, 0.2, 0.75)
			ring = Color.WHITE
		elif pressed:
			base = Color(1, 1, 1, 0.5)
		draw_circle(c, r, base)
		draw_arc(c, r, 0, TAU, 48, ring, 4.0, true)
		if k == "pause":
			draw_rect(Rect2(c + Vector2(-12, -14), Vector2(8, 28)), Color.WHITE)
			draw_rect(Rect2(c + Vector2(4, -14), Vector2(8, 28)), Color.WHITE)
			continue
		var txt: String = labels[k]
		if k == "a" and hint_a != "":
			txt = hint_a
		if k == "b" and hint_b != "":
			txt = hint_b
		if k == "sp" and sp_state == "armed":
			txt = "蓄勢"
		var fs := 34 if k == "a" else (28 if k == "b" else 24)
		var sz := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		draw_string(font, c + Vector2(-sz.x / 2.0, fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	# joystick
	if stick_idx != -1:
		draw_circle(stick_center, STICK_R, Color(1, 1, 1, 0.12))
		draw_arc(stick_center, STICK_R, 0, TAU, 48, Color(1, 1, 1, 0.4), 3.0, true)
		draw_circle(stick_pos, 44.0, Color(1, 1, 1, 0.45))
	else:
		var hc := Vector2(safe.position.x + 170.0, get_rect().size.y - 150.0)
		draw_arc(hc, STICK_R, 0, TAU, 48, Color(1, 1, 1, 0.16), 3.0, true)
		draw_circle(hc, 40.0, Color(1, 1, 1, 0.12))
