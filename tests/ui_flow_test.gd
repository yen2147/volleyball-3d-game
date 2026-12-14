extends Node
## UI flow test inside the real app: godot --headless --path . -- uitest ui_flow_test
## Starts matches from each menu, quits / finishes them, and checks where we land.

var passed := 0
var failed := 0

func check(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("FAIL ", what)

func _ready() -> void:
	Save.disabled = true
	await _wait(0.3)
	# quick match → pause → leave
	Game.goto("res://scripts/ui/screens/quick_screen.gd")
	await _wait(0.3)
	Game.current.call("_start")
	await _wait(0.8)
	check(Game.current is MatchScreen, "quick match starts")
	check(_find(Game.current.hud, "全隊（自動切換到碰球的人）") != null, "control picker shown before the match")
	check(Game.current.match_node.phase == "init", "match waits for the pick")
	var pick_btn := _find_prefix(Game.current.hud, "攔中（快攻） 1")
	check(pick_btn != null, "middle blocker option listed")
	if pick_btn:
		pick_btn.emit_signal("pressed")
	await _wait(0.2)
	var mm: Match = Game.current.match_node
	check(mm.human_player != null and mm.human_player.role == "MB", "controlling the chosen middle blocker")
	check(mm.phase != "init", "match starts after the pick")
	check(_count(get_tree().root, "MenuBackdrop") == 0, "menu backdrop is not rendered during the match")
	check(_count(get_tree().root, "Athlete") == 12, "exactly 12 players in the scene (%d)" % _count(get_tree().root, "Athlete"))
	Game.current.toggle_pause()
	await _wait(0.1)
	_press(Game.current.pause_panel, "離開比賽")
	await _wait(0.4)
	check(_at("title_screen.gd"), "leave from pause returns to title (at %s)" % _where())
	# quick match → finish → result screen
	Game.goto("res://scripts/ui/screens/quick_screen.gd")
	await _wait(0.3)
	Game.current.call("_start")
	await _wait(0.8)
	await _finish_match()
	check(_at("result_screen.gd"), "finished quick match shows results (at %s)" % _where())
	# single-set quick match (一局決勝): losing the only set must end the match
	Game.goto("res://scripts/ui/screens/quick_screen.gd")
	await _wait(0.3)
	Game.current.set("length", 0)
	Game.current.call("_start")
	await _wait(0.8)
	var m1: Match = Game.current.match_node
	check(m1.sets_to_win == 1, "single-set format")
	m1.teams[1].score = m1.set_target_points() - 1
	m1.teams[0].score = m1.set_target_points() - 3
	m1.rally_over = false
	m1.phase = "rally"
	m1._point(1, "in", {})
	m1._after_point()
	await _wait(2.2)
	check(_at("result_screen.gd"), "losing a one-set match shows results (at %s)" % _where())
	# career match → finish → result, league advanced
	Save.new_profile()
	Career.new_season(1)
	Game.goto("res://scripts/ui/screens/career_screen.gd")
	await _wait(0.3)
	Game.current.call("_play", Career.next_fixture())
	await _wait(0.8)
	await _finish_match()
	check(_at("result_screen.gd"), "finished career match shows results (at %s)" % _where())
	check(int(Career.state()["round"]) == 1, "career advanced to round 2")
	# career match → pause → leave counts as forfeit
	Game.goto("res://scripts/ui/screens/career_screen.gd")
	await _wait(0.3)
	Game.current.call("_play", Career.next_fixture())
	await _wait(0.8)
	Game.current.toggle_pause()
	await _wait(0.1)
	_press(Game.current.pause_panel, "離開比賽")
	await _wait(0.4)
	check(_at("career_screen.gd") and int(Career.state()["round"]) == 2, "leaving career match = forfeit, back to career")
	# training drill → leave
	Game.goto("res://scripts/ui/screens/training_screen.gd")
	await _wait(0.3)
	Game.current.call("_launch", "receive")
	await _wait(0.8)
	check(Game.current is MatchScreen, "drill starts")
	Game.current.quit_requested.emit()
	await _wait(0.4)
	check(_at("training_screen.gd"), "leaving drill returns to training (at %s)" % _where())
	# 球員養成: training with coins gives XP, the special move levels up with skill points
	Save.data["coins"] = 2000
	Game.goto("res://scripts/ui/screens/growth_screen.gd")
	await _wait(0.4)
	var gp: PlayerData = Save.my_team.players[0]
	var lv0 := gp.level
	Game.current.call("_train", {"name": "集訓", "xp": 600, "cost": 520})
	check(gp.level > lv0 and Save.coins() == 1480, "集訓 spends coins and levels the player up")
	Game.current.call("_set_tab", 2)
	await _wait(0.1)
	var up := _find_prefix(Game.current, "升級（技能點")
	check(up != null and not (up as Button).disabled, "special upgrade available after levelling")
	if up:
		up.emit_signal("pressed")
	await _wait(0.1)
	check(gp.sp_lv == 2, "special move levelled to 2")
	Game.current.call("_set_tab", 3)
	await _wait(0.1)
	var un := _find_prefix(Game.current, "解鎖（400")
	if un:
		un.emit_signal("pressed")
	await _wait(0.1)
	check(int((Save.data["combos"] as Dictionary).get("s_mb", 0)) == 1, "combo unlocked with coins")
	print("UI FLOW TESTS: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)

func _finish_match() -> void:
	var m: Match = Game.current.match_node
	m.teams[0].sets = m.sets_to_win - 1
	m.teams[0].score = m.set_target_points() - 1
	m.rally_over = false
	m.phase = "rally"
	m._point(0, "in", {})
	m._after_point()
	await _wait(2.2)

func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func _where() -> String:
	return Game.current.get_script().resource_path.get_file() if Game.current else "none"

func _at(file: String) -> bool:
	return _where() == file

func _press(n: Node, text: String) -> void:
	var b := _find(n, text)
	check(b != null, "button %s exists" % text)
	if b:
		b.emit_signal("pressed")

func _count(n: Node, cls: String) -> int:
	var k := 1 if n.get_script() and n.get_script().get_global_name() == cls else 0
	for c in n.get_children():
		k += _count(c, cls)
	return k

func _find_prefix(n: Node, t: String) -> Button:
	if n is Button and (n as Button).text.begins_with(t):
		return n
	for c in n.get_children():
		var r := _find_prefix(c, t)
		if r:
			return r
	return null

func _find(n: Node, t: String) -> Button:
	if n is Button and n.text == t:
		return n
	for c in n.get_children():
		var r := _find(c, t)
		if r:
			return r
	return null
