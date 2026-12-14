extends Node
## Rule / data unit tests. Run: godot --headless --path . res://tests/logic_test.tscn
## Prints one line per check and "LOGIC TESTS: n passed, m failed".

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
	_test_scoring()
	_test_deciding_set_and_rotation()
	_test_player_growth()
	_test_save_roundtrip()
	_test_career_season()
	_test_ball_physics()
	await _test_set_calls()
	await _test_free_play()
	await _test_specials()
	_test_daily_and_hero()
	print("LOGIC TESTS: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)

func _new_match(points := 25, first := 0) -> Match:
	var m := Match.new()
	add_child(m)
	m.setup({"home": DB.team("academy"), "away": DB.team("steel"), "human": -1, "visual": false, "seed": 7,
		"points": points, "deciding_points": 15, "sets_to_win": 2, "first_serve": first})
	m.start()
	return m

func _award(m: Match, winner: int) -> void:
	m.rally_over = false
	m.phase = "rally"
	m._point(winner, "in", {})
	m._after_point()

func _test_scoring() -> void:
	var m := _new_match(25, 0)
	check(m.serving == 0, "first serve honoured")
	var srv0 := m.teams[0].server()
	_award(m, 0)
	check(m.teams[0].score == 1 and m.serving == 0, "serving team scores, keeps serve")
	check(m.teams[0].server() == srv0, "no rotation when serving team scores")
	var srv1_before := m.teams[1].server()
	_award(m, 1)
	check(m.serving == 1, "side-out gives serve to receiving team")
	check(m.teams[1].server() != srv1_before, "side-out rotates the team that wins serve")
	# rotation is a clockwise shift of six positions
	var rot_before := m.teams[1].rot.duplicate()
	m.teams[1].rotate()
	check(m.teams[1].rot[0] == rot_before[1] and m.teams[1].rot[5] == rot_before[0], "rotation order")
	m.teams[1].rot = rot_before
	# deuce: 24-24 needs a two point lead
	m.teams[0].score = 24
	m.teams[1].score = 24
	_award(m, 0)
	check(m.teams[0].sets == 0 and m.teams[0].score == 25, "25-24 does not end the set")
	_award(m, 1)
	_award(m, 1)
	check(m.teams[1].sets == 0 and m.teams[1].score == 26, "26-25 does not end the set")
	_award(m, 1)
	check(m.teams[1].sets == 1 and m.teams[1].set_scores == [27] and m.teams[0].set_scores == [25], "27-25 ends the set")
	m.queue_free()
	# clean: 25-23 ends the set and next set alternates first server, rotations reset
	var m2 := _new_match(25, 1)
	m2.teams[0].score = 24
	m2.teams[1].score = 23
	m2.teams[0].rotate()
	_award(m2, 0)
	check(m2.teams[0].sets == 1 and m2.phase == "between_sets", "25-23 wins the set")
	check(m2.teams[0].set_scores == [25] and m2.teams[1].set_scores == [23], "set scores recorded")
	for i in 500:
		m2.step(VB.SIM_DT)
	check(m2.set_no == 2 and m2.teams[0].score == 0 and m2.teams[1].score == 0, "set 2 starts at 0-0")
	check(m2.serving == 0, "set 2 first serve goes to the other team")
	check(m2.teams[0].rot == [0, 1, 2, 3, 4, 5], "rotation reset for new set")
	m2.queue_free()

func _test_deciding_set_and_rotation() -> void:
	var m := _new_match(25, 0)
	m.teams[0].sets = 1
	m.teams[1].sets = 1
	m.set_no = 3
	check(m.set_target_points() == 15, "deciding set is played to 15")
	m.teams[0].score = 14
	m.teams[1].score = 14
	_award(m, 0)
	check(m.phase != "over", "15-14 does not end the match")
	_award(m, 0)
	check(m.phase == "over" and m.result()["winner"] == 0, "16-14 wins the deciding set and match")
	check(m.result()["sets"] == [2, 1], "match result 2-1")
	m.queue_free()

func _test_player_growth() -> void:
	var p := DB.make_player(RandomNumberGenerator.new(), "OH", 50)
	var lv := p.level
	var before := p.overall()
	var ups := p.add_xp(p.xp_to_next() * 3 + 500)
	check(ups >= 3 and p.level >= lv + 3, "xp levels up a player")
	check(p.overall() >= before, "levels do not lower overall")
	var d := p.to_dict()
	var q := PlayerData.from_dict(JSON.parse_string(JSON.stringify(d)))
	check(q.name == p.name and q.level == p.level and q.overall() == p.overall(), "player JSON round trip")

func _test_save_roundtrip() -> void:
	Save.new_profile()
	Save.add_coins(123)
	Save.data["achievements"] = {"first_win": true}
	var txt := JSON.stringify(Save.data.merged({"team": Save.my_team.to_dict()}))
	var parsed: Dictionary = JSON.parse_string(txt)
	Save.new_profile()
	Save._apply(parsed)
	check(Save.coins() == 423, "coins survive save/load (%d)" % Save.coins())
	check(Save.has_achievement("first_win"), "achievements survive save/load")
	check(Save.my_team.players.size() >= 8 and Save.my_team.starters().size() == 6, "team survives save/load")

func _test_career_season() -> void:
	Save.new_profile()
	Career.new_season(1)
	check(Career.active() and Career.state()["schedule"].size() == 7, "season has 7 rounds")
	var seen := {}
	for r in Career.state()["schedule"]:
		for p in r:
			if Career.ME in p:
				seen[p[0] if p[1] == Career.ME else p[1]] = true
	check(seen.size() == 7, "we meet every other club once")
	# simulate a season through JSON round trips (as the web save does)
	var guard := 0
	while not Career.next_fixture().is_empty() and guard < 20:
		Career.report(2, 0)
		Save.data = JSON.parse_string(JSON.stringify(Save.data))
		guard += 1
	var c := Career.state()
	check(c["phase"] == "done", "season finishes (phase=%s)" % c["phase"])
	check(String(c["champion"]) == Career.ME, "winning every match makes us champion")
	var st := Career.standings()
	check(st[0]["id"] == Career.ME and int(st[0]["pts"]) == 21, "7 clean wins = 21 points")
	check(Save.highest_tier_unlocked() >= 2, "title unlocks next tier")

func _test_ball_physics() -> void:
	# a set solved for an apex should land on target within a few cm
	var p0 := Vector3(0.5, 2.2, 1.0)
	var target := Vector3(-3.5, 2.4, 0.8)
	var v := VB.solve_apex(p0, target, 4.4)
	var path := VB.simulate(p0, v, Vector3.ZERO, Vector4.ZERO, 0.0, 2.4)
	var last := path[path.size() - 1]
	check(Vector2(last.x - target.x, last.z - target.z).length() < 0.25, "solve_apex hits target (%.2f m off)" % Vector2(last.x - target.x, last.z - target.z).length())
	var top := 0.0
	for s in path:
		top = maxf(top, s.y)
	check(absf(top - 4.4) < 0.2, "apex height %.2f" % top)
	# a hard serve clears the net and lands in
	var sp := Vector3(1.0, 2.9, 10.0)
	var tgt := Vector3(-2.0, 0.0, -6.0)
	var vs := VB.solve_speed(sp, tgt, 20.0, 48.0, VB.NET_H + 0.12)
	check(vs != Vector3.ZERO, "jump serve solvable")
	var spin := VB.topspin_for(vs, 48.0)
	var sp_path := VB.simulate(sp, vs, spin, Vector4.ZERO, 0.0)
	var lp := sp_path[sp_path.size() - 1]
	check(VB.in_court(Vector3(lp.x, 0, lp.z)) and lp.z < 0, "jump serve lands in opponent court")
	var nh := VB.net_cross_height(sp, vs, spin)
	check(nh.x > VB.NET_H, "jump serve clears the net (%.2f)" % nh.x)

func _test_set_calls() -> void:
	# every set call the player can pick is executed and attacked by the right hitter
	for call in TeamAI.CALLS:
		var m := Match.new()
		add_child(m)
		m.setup({"home": DB.team("academy"), "away": DB.team("steel"), "human": 0, "visual": false, "seed": 11,
			"points": 25, "sets_to_win": 1, "first_serve": 0, "assist": 1})
		m.drill_mode = true
		m.human_types = ["set"]
		m.start()
		m.drill_toss(0)
		var got := {"lane": "", "hit": false, "window": false}
		m.game_event.connect(func(k, info):
			if k == "set" and info["team"] == 0:
				got["lane"] = info["call"]
			if k == "attack" and info["team"] == 0:
				got["hit"] = true)
		for i in 600:
			if m.set_window():
				got["window"] = true
				m.human_set_pick(call)
			m.step(VB.SIM_DT)
			if got["hit"]:
				break
		check(got["window"], "set window opens (%s)" % call)
		check(got["lane"] == call, "set call %s executed (got %s)" % [call, got["lane"]])
		check(got["hit"], "hitter attacks the %s set" % call)
		check(Match.set_call_from_dir(Vector2(cos(deg_to_rad(90.0)), sin(deg_to_rad(90.0)))) == "quick_a", "up = A quick")
		m.queue_free()
		await get_tree().process_frame
	check(Match.set_call_from_dir(Vector2(-1, 0)) == "left" and Match.set_call_from_dir(Vector2(1, 0)) == "right", "left/right map")
	check(Match.set_call_from_dir(Vector2(-0.7, 0.7)) == "quick_b" and Match.set_call_from_dir(Vector2(0.7, 0.7)) == "quick_c", "diagonals map to B/C")
	check(Match.set_call_from_dir(Vector2(0.7, -0.7)) == "quick_d" and Match.set_call_from_dir(Vector2(0, -1)) == "pipe", "down = pipe, down-right = D")

func _toss_match(slot: int) -> Match:
	var m := Match.new()
	add_child(m)
	m.setup({"home": DB.team("academy"), "away": DB.team("steel"), "human": 0, "visual": false, "seed": 11,
		"points": 25, "sets_to_win": 1, "first_serve": 0, "assist": 1})
	m.drill_mode = true
	m.start()
	m.set_control(slot)
	m.drill_toss(0)
	return m

## Runs the toss; `press` is called every step and returns the input key to press ("" = none).
func _run_toss(m: Match, press: Callable) -> Dictionary:
	var got := {"events": [], "touch_by": null, "over": false}
	m.game_event.connect(func(k, info):
		got["events"].append(k)
		if k in ["set", "free", "tip", "pass", "dig"] and info.get("team", -1) == 0 and got["touch_by"] == null:
			got["touch_by"] = info["player"])
	for i in 600:
		var key: String = press.call(m)
		if key != "":
			m.inp[key] = true
		m.step(VB.SIM_DT)
		if got["touch_by"] != null and m.ball.pos.z < -0.5:
			got["over"] = true
			break
		if m.phase != "rally":
			break
	return got

func _test_free_play() -> void:
	# setter in single-player mode: the second ball can be tipped / lobbed over instead of set
	var m := _toss_match(0)
	var st: Athlete = m.teams[0].players[0]
	var g := _run_toss(m, func(mm: Match) -> String:
		var pl: Dictionary = st.plan
		return "tip" if pl.get("type", "") == "set" and mm.time > float(pl["t"]) - 0.05 and not pl.has("press") else "")
	check(g["events"].has("tip") and g["over"], "setter second-ball tip goes over the net")
	m.queue_free()
	await get_tree().process_frame
	# outside hitter calls for the setter's ball ("我來！") and plays it
	m = _toss_match(1)
	var oh: Athlete = m.teams[0].players[1]
	var asked := [false]
	g = _run_toss(m, func(mm: Match) -> String:
		if not asked[0] and mm.time > 0.3:
			asked[0] = true
			return "a"
		var pl: Dictionary = oh.plan
		return "a" if not pl.is_empty() and pl.has("t") and mm.time > float(pl["t"]) - 0.03 and not pl.has("press") else "")
	check(g["events"].has("msg") and g["touch_by"] == oh, "controlled player can take a teammate's ball")
	m.queue_free()
	await get_tree().process_frame
	# dive: B lunges for the ball and plays it automatically
	m = _toss_match(1)
	oh = m.teams[0].players[1]
	var dived := [false]
	g = _run_toss(m, func(mm: Match) -> String:
		if oh.action == "dive":
			dived[0] = true
		return "b" if mm.time > 0.4 and not dived[0] and oh.action != "dive" else "")
	check(dived[0] and g["touch_by"] == oh, "dive reaches the ball and plays it")
	m.queue_free()
	await get_tree().process_frame

func _test_specials() -> void:
	# points fill 熱血; a full gauge can be armed once
	var m := _new_match()
	m.human_idx = 0
	m.teams[0].human = true
	for i in 8:
		_award(m, 0)
	check(m.spirit_ready(0), "winning points fills the spirit gauge (%.0f)" % m.spirit[0])
	m.human_arm()
	check(m.armed[0] and not m.spirit_ready(0), "arming uses the full gauge")
	m.queue_free()
	await get_tree().process_frame
	# setter + middle combo fires on the set and the attack is unblockable
	for setup_combo in [true, false]:
		var m2 := _toss_match(-1)
		m2.drill_mode = false
		m2.spirit_on = true
		m2.spirit[0] = m2.SPIRIT_MAX
		m2.armed[0] = true
		m2.human_types = ["set"]
		if setup_combo:
			m2.combos[0] = {"s_mb": 1}
		var seen := {"special": "", "attack": false, "block": false}
		m2.game_event.connect(func(k, info):
			if k == "special" and seen["special"] == "":
				seen["special"] = info["id"]
			if k == "attack" and info["team"] == 0:
				seen["attack"] = true
			if k == "block":
				seen["block"] = true)
		for i in 700:
			if m2.set_window():
				m2.human_set_pick("quick_a")
			var st: Athlete = m2.teams[0].setter()
			var pl: Dictionary = st.plan
			if pl.get("type", "") == "set" and m2.time > float(pl["t"]) - 0.05 and not pl.has("press"):
				m2.inp["a"] = true
			m2.step(VB.SIM_DT)
			if seen["attack"]:
				break
		if setup_combo:
			check(seen["special"] == "s_mb", "setter-middle combo triggers (%s)" % seen["special"])
		else:
			check(seen["special"] == "god_set", "god set when no combo is unlocked (%s)" % seen["special"])
		check(seen["attack"] and not m2.armed[0] and m2.block_done, "special attack happens, gauge used, no block (%s %s %s)" % [seen["attack"], m2.armed[0], m2.block_done])
		m2.queue_free()
		await get_tree().process_frame

func _test_daily_and_hero() -> void:
	Save.data.erase("daily")
	var d := Save.daily()
	check(d["missions"].size() == 3 and str(d["date"]) == Save.today(), "three daily missions for today")
	var m0: Dictionary = d["missions"][0]
	var info: Dictionary = DB.DAILY_POOL[m0["id"]]
	check(Save.daily_claim(0) == 0, "unfinished mission can't be claimed")
	Save.daily_progress(str(info["key"]), int(info["goal"]) + 5)
	check(int(m0["progress"]) == int(info["goal"]), "progress caps at the goal")
	var before := Save.coins()
	check(Save.daily_claim(0) == int(info["coins"]) and Save.coins() == before + int(info["coins"]), "claiming pays coins")
	check(Save.daily_claim(0) == 0, "a mission is claimed only once")
	# 主角評價
	var res := {"hero": "p1", "sets": [2, 1], "stats": [{"p1": {"kills": 30, "blocks": 4, "aces": 3, "digs": 6, "errors": 2}}, {}]}
	var g: Dictionary = Game.hero_grade(res, 0)
	check(g["grade"] == "S" and int(g["points"]) == 37, "hero grade from the controlled athlete's stats (%s %.1f)" % [g["grade"], g["score"]])
	res["hero"] = ""
	check(Game.hero_grade(res, 0).is_empty(), "no hero grade when steering the whole team")
