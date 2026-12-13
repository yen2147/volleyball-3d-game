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

func _find(n: Node, t: String) -> Button:
	if n is Button and n.text == t:
		return n
	for c in n.get_children():
		var r := _find(c, t)
		if r:
			return r
	return null
