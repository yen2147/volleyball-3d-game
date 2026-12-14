extends Node
## Screen flow, input map, platform detection and match result handling.

signal toast(text: String)

var is_touch := false
var is_web := false
var is_ios := false
var safe_left := 0.0
var main: Node
var screen_layer: CanvasLayer
var current: Node
var toast_layer: CanvasLayer
var _toasts: Array = []

func _input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch and not is_touch:
		is_touch = true

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	is_web = OS.has_feature("web")
	is_ios = OS.has_feature("web_ios")
	is_touch = DisplayServer.is_touchscreen_available() and (OS.has_feature("web_ios") or OS.has_feature("web_android") or OS.has_feature("mobile"))
	if is_web:
		var r = JavaScriptBridge.eval("(('ontouchstart' in window) || navigator.maxTouchPoints > 0) && (window.matchMedia('(pointer: coarse)').matches || !window.matchMedia('(pointer: fine)').matches)", true)
		if r is bool and r:
			is_touch = true
		var sl = JavaScriptBridge.eval("parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--sal')) || 0", true)
		if sl is float or sl is int:
			safe_left = float(sl) * 1.5
	Save.achievement_unlocked.connect(func(id): show_toast("★ 成就解鎖：%s（+%d 金幣）" % [DB.ACHIEVEMENTS[id]["name"], DB.ACHIEVEMENTS[id]["coins"]]))

func _setup_input() -> void:
	var map := {
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN],
		"act_a": [KEY_J, KEY_SPACE],
		"act_b": [KEY_K, KEY_SHIFT],
		"act_tip": [KEY_L],
		"act_special": [KEY_I, KEY_U],
		"pause": [KEY_ESCAPE, KEY_P],
	}
	for action in map:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		for k in map[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	var joy := {"act_a": JOY_BUTTON_A, "act_b": JOY_BUTTON_B, "act_tip": JOY_BUTTON_X, "act_special": JOY_BUTTON_Y, "pause": JOY_BUTTON_START}
	for action in joy:
		var jb := InputEventJoypadButton.new()
		jb.button_index = joy[action]
		InputMap.action_add_event(action, jb)
	var axes := {"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0], "move_up": [JOY_AXIS_LEFT_Y, -1.0], "move_down": [JOY_AXIS_LEFT_Y, 1.0]}
	for action in axes:
		var ja := InputEventJoypadMotion.new()
		ja.axis = axes[action][0]
		ja.axis_value = axes[action][1]
		InputMap.action_add_event(action, ja)

func boot(main_node: Node) -> void:
	main = main_node
	UIKit.init_theme()
	screen_layer = CanvasLayer.new()
	screen_layer.layer = 10
	main.add_child(screen_layer)
	toast_layer = CanvasLayer.new()
	toast_layer.layer = 50
	main.add_child(toast_layer)
	Sfx.set_volumes()
	if not Save.data.get("tutorial_done", false) and Save.data["stats"]["matches"] == 0:
		show_screen(load("res://scripts/ui/screens/title_screen.gd").new())
	else:
		show_screen(load("res://scripts/ui/screens/title_screen.gd").new())
	if is_web:
		JavaScriptBridge.eval("window.__spikeRiseReady = true", true)
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0] == "shots":
		var d: Node = load("res://scripts/core/debug_shots.gd").new()
		main.add_child(d)
	elif args.size() > 1 and args[0] == "uitest":
		# developer hook: run a UI flow test script from tests/ inside the real app
		var u: Node = load("res://tests/%s.gd" % args[1]).new()
		main.add_child(u)

func show_screen(node: Node) -> void:
	if current and is_instance_valid(current):
		current.queue_free()
	current = node
	if node is Control:
		(node as Control).theme = UIKit.init_theme()
		screen_layer.add_child(node)
	else:
		main.add_child(node)

func goto(script_path: String, args := {}) -> void:
	var n: Node = load(script_path).new()
	if n.has_method("init_args"):
		n.call("init_args", args)
	show_screen(n)

## Launch a match. `on_done(result)` is called when it ends (or with {} on quit).
func start_match(cfg: Dictionary, on_done: Callable) -> void:
	var ms := MatchScreen.new()
	ms.setup(cfg)
	# The callback usually lives on the screen that started the match, so keep that
	# screen alive (hidden) until the callback has run.
	var prev := current
	current = null
	if prev and is_instance_valid(prev) and prev.get_parent():
		# take it out of the tree entirely: its 3D menu backdrop (arena, lights,
		# warm-up players) must not render or light the match scene
		prev.get_parent().remove_child(prev)
	var done := [false]
	var finish := func(res: Dictionary) -> void:
		if done[0]:
			return
		done[0] = true
		on_done.call(res)
		if prev and is_instance_valid(prev) and prev != current and not prev.is_inside_tree():
			prev.queue_free()
	ms.finished.connect(func(res): finish.call(res))
	ms.quit_requested.connect(func(): finish.call({}))
	show_screen(ms)

func show_toast(text: String) -> void:
	if toast_layer == null:
		return
	var p := PanelContainer.new()
	p.theme = UIKit.init_theme()
	var sb := UIKit._sb(Color(0.08, 0.1, 0.2, 0.95), 14, UIKit.GOLD)
	p.add_theme_stylebox_override("panel", sb)
	var l := UIKit.label(text, 24, UIKit.GOLD, true)
	p.add_child(l)
	p.set_anchors_preset(Control.PRESET_CENTER_TOP)
	p.position = Vector2(-260, 110 + _toasts.size() * 70)
	p.custom_minimum_size = Vector2(520, 0)
	toast_layer.add_child(p)
	_toasts.append(p)
	Sfx.play("achieve")
	var tw := p.create_tween()
	tw.tween_interval(2.6)
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func():
		_toasts.erase(p)
		p.queue_free())

## Gameplay moments that can unlock achievements.
func notify_event(kind: String, info: Dictionary) -> void:
	match kind:
		"ace":
			Save.unlock("first_ace")
		"block_point":
			Save.unlock("first_block")
		"perfect_kill":
			Save.unlock("perfect_spike")
		"long_rally":
			Save.unlock("rally_15")
		"comeback":
			Save.unlock("comeback")

## 主角評價 for the athlete the player controlled all match ({} when they steered the whole team).
func hero_grade(res: Dictionary, human_idx: int) -> Dictionary:
	var hid: String = res.get("hero", "")
	if hid == "" or human_idx < 0:
		return {}
	var s: Dictionary = (res["stats"][human_idx] as Dictionary).get(hid, {})
	var pts := int(s.get("kills", 0)) + int(s.get("blocks", 0)) + int(s.get("aces", 0))
	var defence := int(s.get("digs", 0)) + int(s.get("receptions", 0))
	var sets_played := 0
	for v in res["sets"]:
		sets_played += int(v)
	sets_played = maxi(1, sets_played)
	var score := pts * 2.0 + defence * 0.5 + int(s.get("sets", 0)) * 0.15 - int(s.get("errors", 0)) * 1.5
	var per := score / float(sets_played)
	var grade := "C"
	if per >= 18.0:
		grade = "S"
	elif per >= 12.0:
		grade = "A"
	elif per >= 7.0:
		grade = "B"
	return {"id": hid, "grade": grade, "score": per, "points": pts, "kills": int(s.get("kills", 0)), "blocks": int(s.get("blocks", 0)),
		"aces": int(s.get("aces", 0)), "defence": defence, "sets": int(s.get("sets", 0)), "errors": int(s.get("errors", 0)),
		"bonus": {"S": 150, "A": 90, "B": 50, "C": 20}[grade]}

## Apply rewards after a match the player's club took part in. Returns a summary.
func apply_match_rewards(res: Dictionary, human_idx: int, mult: float, difficulty: int, my_club: bool) -> Dictionary:
	var won: bool = int(res["winner"]) == human_idx
	var summary := {"won": won, "coins": 0, "xp": {}, "levelups": []}
	Save.stat_add("matches")
	if won:
		Save.stat_add("wins")
		Save.unlock("first_win")
		if difficulty >= 3:
			Save.unlock("legend_win")
		var sets: Array = res["sets"]
		if sets[1 - human_idx] == 0 and sets[human_idx] >= 3:
			Save.unlock("sweep")
	var st: Dictionary = res["stats"][human_idx]
	var kills := 0
	var aces := 0
	var blocks := 0
	for id in st:
		kills += int(st[id].get("kills", 0))
		aces += int(st[id].get("aces", 0))
		blocks += int(st[id].get("blocks", 0))
	Save.stat_add("kills", kills)
	Save.stat_add("aces", aces)
	Save.stat_add("blocks", blocks)
	if int(Save.data["stats"]["wins"]) >= 10:
		Save.unlock("wins_10")
	if int(Save.data["stats"]["kills"]) >= 100:
		Save.unlock("kills_100")
	var coins := int(round((140.0 if won else 55.0) * mult * (0.8 + difficulty * 0.2)))
	# 主角評價: how well the player's own athlete played
	var hero := hero_grade(res, human_idx)
	if not hero.is_empty():
		hero["bonus"] = int(round(float(hero["bonus"]) * (0.8 + difficulty * 0.2)))
		coins += int(hero["bonus"])
		summary["hero"] = hero
		Save.daily_progress("hero_points", int(hero["points"]))
		if hero["grade"] in ["S", "A"]:
			Save.daily_progress("grade_a", 1)
	# 每日任務
	Save.daily_progress("matches", 1)
	if won:
		Save.daily_progress("wins", 1)
	Save.daily_progress("blocks", blocks)
	Save.daily_progress("aces", aces)
	var digs := 0
	for id in st:
		digs += int(st[id].get("digs", 0)) + int(st[id].get("receptions", 0))
	Save.daily_progress("digs", digs)
	var tl: Dictionary = res.get("tally", {})
	Save.daily_progress("specials", int(tl.get("specials", 0)))
	Save.daily_progress("perfect", int(tl.get("perfect", 0)))
	Save.add_coins(coins)
	summary["coins"] = coins
	if my_club:
		for p in Save.my_team.players:
			var ps: Dictionary = st.get(p.id, {})
			var starter := Save.my_team.lineup.has(Save.my_team.players.find(p))
			var xp := (45 if won else 28) if starter else 15
			xp += int(ps.get("kills", 0)) * 3 + int(ps.get("blocks", 0)) * 4 + int(ps.get("aces", 0)) * 4 + int(ps.get("digs", 0)) + int(ps.get("sets", 0)) / 3
			xp = int(xp * (0.8 + difficulty * 0.15))
			var ups := p.add_xp(xp)
			summary["xp"][p.id] = xp
			if ups > 0:
				summary["levelups"].append("%s 升到 Lv.%d" % [p.name, p.level])
			if p.level >= 10:
				Save.unlock("level10")
	Save.save_game()
	return summary
