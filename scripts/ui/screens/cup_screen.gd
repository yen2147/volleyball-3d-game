extends ScreenBase
## Knockout cup: 8 clubs, quarter-final → semi-final → final.

const ROUND_NAMES := ["八強賽", "準決賽", "決賽"]
var diff := 1

func _ready() -> void:
	build_frame("錦標賽", func(): Game.goto("res://scripts/ui/screens/title_screen.gd"))
	Sfx.music("menu")
	diff = int(Save.setting("difficulty"))
	var c: Dictionary = Save.data.get("cup", {})
	if c.is_empty() or c.get("done", false):
		_setup(c)
		return
	_hub(c)

func _setup(last: Dictionary) -> void:
	var p := UIKit.panel(28)
	body.add_child(p)
	var v := UIKit.vbox(14)
	p.add_child(v)
	v.add_child(UIKit.title("天際錦標賽", 40))
	v.add_child(UIKit.label("8 隊單淘汰，連贏 3 場即可捧盃。對手來自你已解鎖的聯賽等級。", 24))
	if not last.is_empty():
		v.add_child(UIKit.label("上屆結果：" + ("★ 冠軍！" if last.get("won", false) else "止步" + ROUND_NAMES[int(last.get("round", 0))]), 24, UIKit.GOLD))
	var tiers := Save.highest_tier_unlocked()
	for t in range(1, tiers + 1):
		var tt := t
		v.add_child(UIKit.button("報名：%s級錦標賽（獎金 %d）" % [DB.TIERS[t - 1]["name"], int(500 * float(DB.TIERS[t - 1]["reward"]))], func(): _create(tt), 26, 560, t == tiers))

func _create(tier: int) -> void:
	var pool: Array = DB.tier_teams(tier)
	pool.shuffle()
	var teams := [Career.ME]
	for i in 7:
		teams.append(pool[i % pool.size()])
	var c := {"tier": tier, "teams": teams, "round": 0, "alive": teams.duplicate(), "done": false, "won": false, "log": []}
	Save.data["cup"] = c
	Save.save_game()
	Game.goto("res://scripts/ui/screens/cup_screen.gd")

func _pairs(alive: Array) -> Array:
	var out := []
	for i in range(0, alive.size(), 2):
		out.append([alive[i], alive[i + 1]])
	return out

func _hub(c: Dictionary) -> void:
	var round: int = c["round"]
	var tier: int = c["tier"]
	var row := UIKit.hbox(18)
	body.add_child(row)
	var left := UIKit.panel(24)
	left.custom_minimum_size.x = 480
	row.add_child(left)
	var v := UIKit.vbox(12)
	left.add_child(v)
	v.add_child(UIKit.label("%s級錦標賽・%s" % [DB.TIERS[tier - 1]["name"], ROUND_NAMES[round]], 28, UIKit.GOLD, true))
	var opp_id := ""
	for p in _pairs(c["alive"]):
		if Career.ME in p:
			opp_id = p[1] if p[0] == Career.ME else p[0]
	var opp := Career.team_of(opp_id)
	v.add_child(UIKit.label("對手：%s（評價 %d）" % [opp.name, opp.rating()], 26, UIKit.INK, true))
	v.add_child(UIKit.label("「%s」" % opp.motto, 22, UIKit.MUTED))
	v.add_child(UIKit.row("難度", UIKit.selector(DB.DIFFICULTY.size(), diff, func(i): return DB.DIFFICULTY[i]["name"], func(i):
		diff = i
		Save.set_setting("difficulty", i), 180), 90))
	v.add_child(UIKit.button("開始比賽", func(): _play(c, opp), 30, 420, true))
	v.add_child(UIKit.button("放棄本屆", func():
		c["done"] = true
		Save.save_game()
		Game.goto("res://scripts/ui/screens/cup_screen.gd"), 22, 420))
	var rp := UIKit.panel(20)
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(rp)
	var rv := UIKit.vbox(6)
	rp.add_child(rv)
	rv.add_child(UIKit.label("賽程", 24, UIKit.MUTED))
	for line in c["log"]:
		rv.add_child(UIKit.label(line, 20))
	rv.add_child(UIKit.label("本輪對戰：", 22, UIKit.GOLD))
	for p in _pairs(c["alive"]):
		rv.add_child(UIKit.label("%s vs %s" % [Career.team_of(p[0]).name, Career.team_of(p[1]).name], 22, UIKit.ORANGE if Career.ME in p else UIKit.INK))

func _play(c: Dictionary, opp: TeamData) -> void:
	var tier: int = c["tier"]
	var cfg := {"home": Save.my_team, "away": opp, "human": 0, "difficulty": diff, "sets_to_win": 2,
		"points": int(Save.data["settings"].get("points", 15)), "arena": DB.TIERS[tier - 1]["arena"], "mode": "cup", "seed": Time.get_ticks_usec()}
	Save.save_game()
	Game.start_match(cfg, func(res):
		var won: bool = not res.is_empty() and int(res["winner"]) == 0
		var lines := []
		var rw := {}
		if not res.is_empty():
			rw = Game.apply_match_rewards(res, 0, float(DB.TIERS[tier - 1]["reward"]) * 0.8, diff, true)
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var next := []
		for p in _pairs(c["alive"]):
			if Career.ME in p:
				var o: String = p[1] if p[0] == Career.ME else p[0]
				next.append(Career.ME if won else o)
				c["log"].append("%s：%s %s %s" % [ROUND_NAMES[c["round"]], Save.my_team.name, "勝" if won else "敗", Career.team_of(o).name])
			else:
				var r := Career.sim_result(p[0], p[1], rng)
				next.append(p[0] if r[0] > r[1] else p[1])
		c["alive"] = next
		if not won:
			c["done"] = true
			lines.append("止步%s。" % ROUND_NAMES[c["round"]])
		elif c["round"] >= 2:
			c["done"] = true
			c["won"] = true
			var bonus := int(500 * float(DB.TIERS[tier - 1]["reward"]))
			Save.add_coins(bonus)
			Save.stat_add("cups")
			Save.unlock("cup_win")
			lines.append("★ 奪得錦標賽冠軍！獎金 +%d" % bonus)
		else:
			c["round"] += 1
			lines.append("晉級%s！" % ROUND_NAMES[c["round"]])
		Save.save_game()
		if res.is_empty():
			Game.goto("res://scripts/ui/screens/cup_screen.gd")
		else:
			Game.goto("res://scripts/ui/screens/result_screen.gd", {"res": res, "cfg": cfg, "rewards": rw, "extra_lines": lines, "next": "res://scripts/ui/screens/cup_screen.gd"}))
