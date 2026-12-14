class_name Portrait
extends Control
## Layered anime-style bust (立繪) of a player, tinted at runtime: skin tone, hair
## style + colour, eye colour and team kit. Layers come from tools/portrait/make_portraits.py.
## A hand-drawn replacement can be dropped in as res://assets/portraits/custom/<player id>.png.

const DIR := "res://assets/portraits/"
const IRIS := [Color(0.85, 0.45, 0.15), Color(0.30, 0.55, 0.90), Color(0.45, 0.30, 0.18), Color(0.90, 0.75, 0.20), Color(0.30, 0.70, 0.45)]

static var _cache := {}

static func tex(name: String) -> Texture2D:
	if not _cache.has(name):
		_cache[name] = load(DIR + name + ".png")
	return _cache[name]

func setup(p: PlayerData, c1: Color, c2: Color, glow := Color(0, 0, 0, 0)) -> void:
	for c in get_children():
		c.queue_free()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var custom := DIR + "custom/" + p.id + ".png"
	if ResourceLoader.exists(custom):
		_layer(load(custom), Color.WHITE)
		# optional chest spot for the number: <id>.json {"num": [x, y], "size": 64, "rot": 0} in 600x720 art space
		var meta_path := DIR + "custom/" + p.id + ".json"
		if FileAccess.file_exists(meta_path):
			var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
			if meta is Dictionary and (meta as Dictionary).has("num"):
				var md: Dictionary = meta
				var at: Array = md["num"]
				_num_at = Vector2(float(at[0]), float(at[1]))
				_num_size = int(md.get("size", 64))
				_num_rot = float(md.get("rot", 0.0))
				_number(p.number, c2)
		return
	var hs := p.hair % 4
	var hair: Color = Athlete.HAIR[p.hair_color % Athlete.HAIR.size()]
	hair = Color(maxf(hair.r, 0.16), maxf(hair.g, 0.14), maxf(hair.b, 0.14))
	var skin: Color = Athlete.SKIN[p.skin % Athlete.SKIN.size()]
	var iris: Color = IRIS[(p.number + p.hair_color) % IRIS.size()]
	if glow.a > 0.0:
		iris = glow.lightened(0.2)
	_layer(tex("hair_back_%d" % hs), hair)
	_layer(tex("skin"), skin)
	_layer(tex("jersey"), c1)
	_layer(tex("trim"), c2)
	_number(p.number, c2)
	_layer(tex("eyes"), Color.WHITE)
	_layer(tex("iris"), iris)
	_layer(tex("face"), Color.WHITE)
	_layer(tex("shine"), Color.WHITE)
	_layer(tex("hair_front_%d" % hs), hair)

func _layer(t: Texture2D, col: Color) -> void:
	var r := TextureRect.new()
	r.texture = t
	r.modulate = col
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(r)

## Jersey number on the chest, placed in the portrait's 600x720 art space.
var _num: Label
var _num_at := Vector2(176, 520)
var _num_size := 64
var _num_rot := 0.0

func _number(n: int, col: Color) -> void:
	_num = UIKit.label(str(n), _num_size, col, true)
	_num.add_theme_constant_override("outline_size", 10)
	_num.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.14))
	_num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_num)
	_place_number()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_place_number()

func _place_number() -> void:
	if _num == null or not is_instance_valid(_num):
		return
	var s := minf(size.x / 600.0, size.y / 720.0)
	var off := (size - Vector2(600, 720) * s) / 2.0
	_num.scale = Vector2.ONE * s
	_num.rotation_degrees = _num_rot
	_num.position = off + _num_at * s
