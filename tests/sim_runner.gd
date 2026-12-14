extends Node
## Headless auto-play: runs AI-vs-AI matches and prints rally statistics.
## Usage: godot --headless -s res://tests/sim_runner.gd -- [matches] [diffA] [diffB] [points]

func _ready() -> void:
	run.call_deferred()

func run() -> void:
	if not (load("res://scripts/match/match.gd") as GDScript).can_instantiate():
		print("Match script failed to compile")
		get_tree().quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 3
	var da := int(args[1]) if args.size() > 1 else 1
	var db_ := int(args[2]) if args.size() > 2 else 1
	var pts := int(args[3]) if args.size() > 3 else 25
	var home_id := args[4] if args.size() > 4 else "academy"
	var tb: Dictionary = {}
	var away_id := args[5] if args.size() > 5 else "steel"
	var bot := float(args[6]) if args.size() > 6 else -1.0
	var db = get_node("/root/DB")
	get_node("/root/Save").disabled = true
	if db.team(home_id) == null or db.team(away_id) == null:
		print("unknown team id: ", home_id, " / ", away_id)
		get_tree().quit(2)
		return
	var agg := {}
	var wins := [0, 0]
	var total_rallies := 0
	var total_touch := 0
	var total_time := 0.0
	var t0 := Time.get_ticks_msec()
	for i in n:
		var m := Match.new()
		add_child(m)
		m.setup({"home": db.team(home_id), "away": db.team(away_id), "human": 0 if bot >= 0.0 else -1, "bot_human": bot >= 0.0, "visual": false, "seed": 1000 + i,
			"points": pts, "sets_to_win": 2, "diffs": [db.difficulty(da), db.difficulty(db_)],
			"control_slot": int(OS.get_environment("SIM_CONTROL")) if OS.get_environment("SIM_CONTROL") != "" else -1})
		if bot >= 0.0:
			m.bot_sigma = bot
		var cur_lane := [""]
		var cur_sp := [""]
		var cur_team := [0]
		m.game_event.connect(func(kind, info):
			if kind == "special":
				cur_sp[0] = "special %s %s" % ["H" if int(info["team"]) == 0 else "A", info["name"]]
				tb[cur_sp[0]] = int(tb.get(cur_sp[0], 0)) + 1
			if kind == "point" and cur_sp[0] != "":
				var won: bool = (str(cur_sp[0]).contains(" H ") and int(info["winner"]) == 0) or (str(cur_sp[0]).contains(" A ") and int(info["winner"]) == 1)
				if won:
					tb[cur_sp[0] + " → 得分"] = int(tb.get(cur_sp[0] + " → 得分", 0)) + 1
				cur_sp[0] = ""
			if cur_lane[0].begins_with("quick") and kind in ["tip", "free", "point", "pass", "dig", "block", "msg", "miss"] and OS.get_environment("SIM_QDBG") != "":
				var kq := "qdbg set by t%d %s: %s %s t%s" % [cur_team[0], cur_lane[0], kind, info.get("text", info.get("credit", "")), str(info.get("team", "?"))]
				tb[kq] = int(tb.get(kq, 0)) + 1
			if kind == "attack" and cur_lane[0].begins_with("quick") and OS.get_environment("SIM_QDBG") != "":
				cur_lane[0] = "x" + cur_lane[0]
			if kind == "set":
				cur_team[0] = int(info["team"])
				cur_lane[0] = info["lane"]
				tb["lane %-8s sets" % info["lane"]] = int(tb.get("lane %-8s sets" % info["lane"], 0)) + 1
			if kind == "attack" and cur_lane[0] != "":
				tb["lane %-8s hits" % cur_lane[0]] = int(tb.get("lane %-8s hits" % cur_lane[0], 0)) + 1
			if kind == "point" and cur_lane[0] != "":
				var outcome: String = "%s/%s" % [info.get("reason", "?"), info.get("credit", "?")]
				tb["lane %-8s end %s" % [cur_lane[0], outcome]] = int(tb.get("lane %-8s end %s" % [cur_lane[0], outcome], 0)) + 1
			if kind in ["point", "pass", "dig", "free"]:
				cur_lane[0] = ""
			if kind in ["missinfo", "assist", "timing", "msg", "noplan"]:
				var who := ""
				if info.has("player"):
					who = "H" if (info["player"] as Athlete).team_idx == 0 else "A"
				var k2 := "%s %s %s" % [kind, who, info.get("label", info.get("text", ""))]
				tb[k2] = int(tb.get(k2, 0)) + 1
			if kind in ["pass", "dig", "set"]:
				var k3 := "q_%s_%s" % [kind, "H" if info["team"] == 0 else "A"]
				tb[k3] = float(tb.get(k3, 0.0)) + float(info["q"])
				tb[k3 + "_n"] = int(tb.get(k3 + "_n", 0)) + 1)
		m.start()
		var steps := 0
		while m.phase != "over" and steps < 120 * 60 * 90:
			m.step(VB.SIM_DT)
			steps += 1
			if steps % (120 * 120) == 0 and OS.get_environment("SIM_TRACE") != "":
				print("  t=%.0f phase=%s score %d-%d touch=%s" % [m.time, m.phase, m.teams[0].score, m.teams[1].score, m.last_touch_type])
		var r := m.result()
		wins[r["winner"]] += 1
		for h in m.history:
			var key := "%s/%s → %s" % [h["reason"], h["credit"], "H" if h["winner"] == 0 else "A"]
			agg[key] = int(agg.get(key, 0)) + 1
			total_touch += int(h["touches"])
		total_rallies += m.history.size()
		total_time += m.time
		print("match %d: sets %s scores %s rallies %d sim-time %.0fs" % [i, r["sets"], r["set_scores"], m.history.size(), m.time])
		if m.human_player != null:
			print("  feed to player: %d / %d sets (%.0f%%)" % [m.feed["mine"], m.feed["sets"], 100.0 * float(m.feed["mine"]) / maxf(1.0, float(m.feed["sets"]))])
			var hg: Dictionary = get_node("/root/Game").hero_grade(r, 0)
			print("  hero grade %s score/set %.1f pts %d def %d err %d" % [hg["grade"], hg["score"], hg["points"], hg["defence"], hg["errors"]])
		m.free()
	print("wins ", wins, "  avg touches/rally %.2f  avg rally+dead time %.1fs" % [float(total_touch) / maxi(total_rallies, 1), total_time / maxi(total_rallies, 1)])
	var keys := agg.keys()
	keys.sort_custom(func(a, b): return agg[a] > agg[b])
	for k in keys:
		print("  %-28s %5d  %5.1f%%" % [k, agg[k], 100.0 * agg[k] / total_rallies])
	var tk := tb.keys()
	tk.sort()
	for k in tk:
		if k.begins_with("q_") and not k.ends_with("_n"):
			print("  avg %-14s %.2f (n=%d)" % [k, tb[k] / maxf(1.0, tb[k + "_n"]), tb[k + "_n"]])
		elif not k.begins_with("q_"):
			print("  %-30s %d" % [k, tb[k]])
	print("wall ms: ", Time.get_ticks_msec() - t0)
	get_tree().quit()
