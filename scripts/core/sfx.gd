extends Node
## Sound effects, crowd ambience and music. All audio is generated offline by
## tools/gen_audio.py.

const NAMES := ["bump", "set_touch", "hit_soft", "spike", "serve_jump", "tip", "block", "net", "floor", "whistle",
	"whistle_long", "jump", "toss", "achieve", "click", "levelup", "cheer", "groan"]

var streams := {}
var pool: Array[AudioStreamPlayer] = []
var music_player: AudioStreamPlayer
var crowd_player: AudioStreamPlayer
var cheer_player: AudioStreamPlayer
var current_music := ""
var crowd_level := 0.0
var _crowd_target := 0.0
var sfx_vol := 0.85
var music_vol := 0.55

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in NAMES:
		var p := "res://assets/audio/%s.ogg" % n
		if ResourceLoader.exists(p):
			streams[n] = load(p)
	for i in 10:
		var ap := AudioStreamPlayer.new()
		add_child(ap)
		pool.append(ap)
	music_player = AudioStreamPlayer.new()
	add_child(music_player)
	crowd_player = AudioStreamPlayer.new()
	add_child(crowd_player)
	cheer_player = AudioStreamPlayer.new()
	add_child(cheer_player)
	var cl: AudioStream = load("res://assets/audio/crowd_loop.ogg")
	if cl is AudioStreamOggVorbis:
		(cl as AudioStreamOggVorbis).loop = true
	crowd_player.stream = cl

func set_volumes() -> void:
	sfx_vol = float(Save.setting("sfx"))
	music_vol = float(Save.setting("music"))
	music_player.volume_db = linear_to_db(maxf(music_vol * 0.55, 0.0001))

func play(name: String, vol := 1.0, pitch_var := 0.06) -> void:
	if not streams.has(name) or sfx_vol <= 0.01:
		return
	var ap: AudioStreamPlayer = null
	for p in pool:
		if not p.playing:
			ap = p
			break
	if ap == null:
		ap = pool[0]
	ap.stream = streams[name]
	ap.volume_db = linear_to_db(maxf(vol * sfx_vol, 0.0001))
	ap.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	ap.play()

func music(name: String) -> void:
	if name == current_music:
		return
	current_music = name
	var p := "res://assets/audio/music_%s.ogg" % name
	if not ResourceLoader.exists(p):
		music_player.stop()
		return
	var s: AudioStream = load(p)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = name != "win"
	music_player.stream = s
	music_player.volume_db = linear_to_db(maxf(music_vol * (0.35 if name == "match" else 0.55), 0.0001))
	music_player.play()

func crowd(on: bool, level := 0.6) -> void:
	_crowd_target = level if on else 0.0
	if on and not crowd_player.playing:
		crowd_player.play()

func cheer(amount: float) -> void:
	if not streams.has("cheer"):
		return
	cheer_player.stream = streams["cheer"]
	cheer_player.volume_db = linear_to_db(maxf(amount * sfx_vol * 0.9, 0.0001))
	cheer_player.pitch_scale = randf_range(0.95, 1.05)
	cheer_player.play()

func _process(delta: float) -> void:
	crowd_level = move_toward(crowd_level, _crowd_target, delta * 0.5)
	if crowd_player.playing:
		crowd_player.volume_db = linear_to_db(maxf(crowd_level * sfx_vol * 0.45, 0.0001))
		if crowd_level <= 0.001 and _crowd_target == 0.0:
			crowd_player.stop()
