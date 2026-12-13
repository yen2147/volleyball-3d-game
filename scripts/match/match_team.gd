class_name MatchTeam
extends RefCounted
## Runtime state of a team during a match: athletes, rotation, score, stats.

var idx := 0
var s := 1
var data: TeamData
var players: Array[Athlete] = []   # index i = lineup slot i (S, OH1, MB2, OPP, OH2, MB1)
var rot: Array[int] = [0, 1, 2, 3, 4, 5]   # rot[k] = player index at position k+1
var score := 0
var sets := 0
var set_scores: Array = []
var human := false
var ai: TeamAI
var stats := {}                    # player id -> {stat: n}

func server() -> Athlete:
	return players[rot[0]]

func position_of(a: Athlete) -> int:
	var i := players.find(a)
	return rot.find(i) + 1

func is_front(a: Athlete) -> bool:
	var p := position_of(a)
	return p == 2 or p == 3 or p == 4

func setter() -> Athlete:
	for a in players:
		if a.role == "S":
			return a
	return players[0]

func rotate() -> void:
	var n: Array[int] = []
	for k in 6:
		n.append(rot[(k + 1) % 6])
	rot = n

func stat_add(a: Athlete, key: String, n := 1) -> void:
	var id := a.data.id
	if not stats.has(id):
		stats[id] = {}
	stats[id][key] = int(stats[id].get(key, 0)) + n

func stat_get(a: Athlete, key: String) -> int:
	return int(stats.get(a.data.id, {}).get(key, 0))

func total(key: String) -> int:
	var t := 0
	for id in stats:
		t += int(stats[id].get(key, 0))
	return t
