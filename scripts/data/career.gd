class_name Career
extends RefCounted
## League season logic. State lives in Save.data["career"] (plain dictionaries).
## 8 clubs, single round robin (7 rounds), top 4 into semi-finals and a final.

const ME := "dawn"

static func state() -> Dictionary:
	return Save.data["career"]

static func active() -> bool:
	return not state().is_empty()

static func team_of(id: String) -> TeamData:
	return Save.my_team if id == ME else DB.team(id)

static func new_season(tier: int) -> void:
	var prev: Dictionary = state()
	var ids: Array = [ME]
	ids.append_array(DB.tier_teams(tier))
	var c := {
		"tier": tier,
		"season": int(prev.get("season", 0)) + 1,
		"max_tier": maxi(int(prev.get("max_tier", 1)), tier),
		"teams": ids,
		"round": 0,
		"phase": "regular",
		"schedule": _round_robin(ids),
		"table": {},
		"playoff": {},
		"results": [],
		"champion": "",
	}
	for id in ids:
		c["table"][id] = {"w": 0, "l": 0, "sw": 0, "sl": 0, "pts": 0}
	Save.data["career"] = c
	Save.data["market_seed"] = int(Save.data.get("market_seed", 1001)) + 17
	Save.data["market_bought"] = []
	Save.save_game()

static func _round_robin(ids: Array) -> Array:
	var n := ids.size()
	var arr := ids.duplicate()
	var rounds := []
	for r in n - 1:
		var pairs := []
		for i in n / 2:
			pairs.append([arr[i], arr[n - 1 - i]])
		rounds.append(pairs)
		var last = arr.pop_back()
		arr.insert(1, last)
	return rounds

## The player's next fixture: {opp, label} or {} if the season is over.
static func next_fixture() -> Dictionary:
	var c := state()
	match c["phase"]:
		"regular":
			for p in c["schedule"][c["round"]]:
				if p[0] == ME:
					return {"opp": p[1], "label": "例行賽 第 %d 輪" % (int(c["round"]) + 1)}
				if p[1] == ME:
					return {"opp": p[0], "label": "例行賽 第 %d 輪" % (int(c["round"]) + 1)}
		"semi":
			for p in c["playoff"]["semi"]:
				if ME in p:
					return {"opp": p[1] if p[0] == ME else p[0], "label": "季後賽 準決賽"}
		"final":
			var f: Array = c["playoff"]["final"]
			if ME in f:
				return {"opp": f[1] if f[0] == ME else f[0], "label": "冠軍賽"}
	return {}

static func standings() -> Array:
	var c := state()
	var rows := []
	for id in c["teams"]:
		var r: Dictionary = c["table"][id].duplicate()
		r["id"] = id
		rows.append(r)
	rows.sort_custom(func(a, b):
		if a["pts"] != b["pts"]:
			return a["pts"] > b["pts"]
		if a["w"] != b["w"]:
			return a["w"] > b["w"]
		return (a["sw"] - a["sl"]) > (b["sw"] - b["sl"]))
	return rows

static func _record(a: String, b: String, sa: int, sb: int) -> void:
	var tb: Dictionary = state()["table"]
	var win_a := sa > sb
	tb[a]["w"] += 1 if win_a else 0
	tb[a]["l"] += 0 if win_a else 1
	tb[b]["w"] += 0 if win_a else 1
	tb[b]["l"] += 1 if win_a else 0
	tb[a]["sw"] += sa
	tb[a]["sl"] += sb
	tb[b]["sw"] += sb
	tb[b]["sl"] += sa
	# 3 points for a clean win, 2 for a deciding-set win, 1 for a deciding-set loss
	var lose_sets := mini(sa, sb)
	tb[a if win_a else b]["pts"] += 3 if lose_sets == 0 else 2
	tb[b if win_a else a]["pts"] += 0 if lose_sets == 0 else 1

## Quick result for AI-vs-AI fixtures, from club ratings.
static func sim_result(a: String, b: String, rng: RandomNumberGenerator) -> Array:
	var ra := team_of(a).rating()
	var rb := team_of(b).rating()
	var p := 1.0 / (1.0 + exp(-(ra - rb) / 6.0))
	var wa := 0
	var wb := 0
	while wa < 2 and wb < 2:
		if rng.randf() < p:
			wa += 1
		else:
			wb += 1
	return [wa, wb]

## Report the player's match and advance the calendar. Returns lines for the UI.
static func report(my_sets: int, opp_sets: int) -> Array:
	var c := state()
	var lines := []
	var fx := next_fixture()
	if fx.is_empty():
		return lines
	var opp: String = fx["opp"]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(c["season"]) * 1000 + int(c["round"]) * 7 + Time.get_ticks_msec()
	var won := my_sets > opp_sets
	match c["phase"]:
		"regular":
			_record(ME, opp, my_sets, opp_sets)
			for p in c["schedule"][c["round"]]:
				if ME in p:
					continue
				var r := sim_result(p[0], p[1], rng)
				_record(p[0], p[1], r[0], r[1])
			c["round"] += 1
			if int(c["round"]) >= c["schedule"].size():
				var st := standings()
				var top := []
				for i in 4:
					top.append(st[i]["id"])
				c["playoff"] = {"seeds": top, "semi": [[top[0], top[3]], [top[1], top[2]]]}
				if ME in top:
					c["phase"] = "semi"
					lines.append("例行賽結束：第 %d 名晉級季後賽！" % (top.find(ME) + 1))
				else:
					c["phase"] = "done"
					var rank := 0
					for i in st.size():
						if st[i]["id"] == ME:
							rank = i + 1
					lines.append("例行賽第 %d 名，未能晉級季後賽。" % rank)
		"semi":
			var finalists := []
			for p in c["playoff"]["semi"]:
				if ME in p:
					finalists.append(ME if won else opp)
				else:
					var r := sim_result(p[0], p[1], rng)
					finalists.append(p[0] if r[0] > r[1] else p[1])
			c["playoff"]["final"] = finalists
			if won:
				c["phase"] = "final"
				lines.append("挺進冠軍賽！")
			else:
				c["phase"] = "done"
				var other: Array = finalists
				lines.append("止步準決賽。")
		"final":
			c["phase"] = "done"
			if won:
				c["champion"] = ME
				lines.append("奪得%s冠軍！" % DB.TIERS[int(c["tier"]) - 1]["name"])
				Save.stat_add("titles")
				var bonus := int(600 * float(DB.TIERS[int(c["tier"]) - 1]["reward"]))
				Save.add_coins(bonus)
				lines.append("冠軍獎金 +%d 金幣" % bonus)
				Save.unlock("league_tier%d" % int(c["tier"]))
				if int(c["tier"]) < 3:
					c["max_tier"] = maxi(int(c["max_tier"]), int(c["tier"]) + 1)
					lines.append("解鎖：%s" % DB.TIERS[int(c["tier"])]["name"])
			else:
				c["champion"] = opp
				lines.append("冠軍賽惜敗，獲得亞軍。")
	c["results"].append({"opp": opp, "my": my_sets, "their": opp_sets, "label": fx["label"]})
	Save.save_game()
	return lines
