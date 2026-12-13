class_name TeamData
extends RefCounted
## A club: identity, colours and roster. `lineup` holds 6 roster indices in
## rotation order (position 1..6 at the first serve): S, OH, MB, OPP, OH, MB.

var id := ""
var name := ""
var short := ""
var motto := ""
var color1 := Color.WHITE
var color2 := Color.BLACK
var tier := 1
var style := "balanced"    # balanced / power / speed / defense
var players: Array[PlayerData] = []
var lineup: Array[int] = [0, 1, 2, 3, 4, 5]

func starters() -> Array[PlayerData]:
	var out: Array[PlayerData] = []
	for i in lineup:
		out.append(players[i])
	return out

func rating() -> int:
	var s := 0
	for p in starters():
		s += p.overall()
	return int(round(s / 6.0))

func to_dict() -> Dictionary:
	var ps := []
	for p in players:
		ps.append(p.to_dict())
	return {"id": id, "name": name, "short": short, "motto": motto, "color1": color1.to_html(false),
		"color2": color2.to_html(false), "tier": tier, "style": style, "players": ps, "lineup": lineup.duplicate()}

static func from_dict(d: Dictionary) -> TeamData:
	var t := TeamData.new()
	t.id = str(d.get("id", "team"))
	t.name = str(d.get("name", "隊伍"))
	t.short = str(d.get("short", "TEAM"))
	t.motto = str(d.get("motto", ""))
	t.color1 = Color.html(str(d.get("color1", "ffffff")))
	t.color2 = Color.html(str(d.get("color2", "000000")))
	t.tier = int(d.get("tier", 1))
	t.style = str(d.get("style", "balanced"))
	for pd in d.get("players", []):
		t.players.append(PlayerData.from_dict(pd))
	t.lineup.clear()
	for i in d.get("lineup", [0, 1, 2, 3, 4, 5]):
		t.lineup.append(int(i))
	t.validate_lineup()
	return t

## Ensure the lineup is 6 distinct valid indices in S, OH, MB, OPP, OH, MB order when possible.
func validate_lineup() -> void:
	var ok := lineup.size() == 6
	if ok:
		var seen := {}
		for i in lineup:
			if i < 0 or i >= players.size() or seen.has(i):
				ok = false
				break
			seen[i] = true
	if not ok:
		auto_lineup()

func auto_lineup() -> void:
	var by_role := {"S": [], "OH": [], "MB": [], "OPP": []}
	var idx := range(players.size())
	idx.sort_custom(func(a, b): return players[a].overall() > players[b].overall())
	for i in idx:
		by_role[players[i].role].append(i)
	var used := {}
	var pick := func(role: String) -> int:
		for i in by_role[role]:
			if not used.has(i):
				used[i] = true
				return i
		for i in idx:
			if not used.has(i):
				used[i] = true
				return i
		return 0
	var s: int = pick.call("S")
	var oh1: int = pick.call("OH")
	var mb2: int = pick.call("MB")
	var opp: int = pick.call("OPP")
	var oh2: int = pick.call("OH")
	var mb1: int = pick.call("MB")
	lineup = [s, oh1, mb2, opp, oh2, mb1]
