class_name PlayerData
extends RefCounted
## One athlete: identity, role, attributes and progression.

const STATS := ["atk", "srv", "rcv", "set", "blk", "jmp", "spd"]
const STAT_NAMES := {"atk": "扣球", "srv": "發球", "rcv": "接球", "set": "舉球", "blk": "攔網", "jmp": "彈跳", "spd": "速度"}
const ROLE_NAMES := {"S": "舉球員", "OH": "主攻手", "MB": "攔中", "OPP": "副攻手"}
const ROLE_SHORT := {"S": "舉", "OH": "主攻", "MB": "攔中", "OPP": "副攻"}

var id := ""
var name := ""
var number := 1
var role := "OH"
var height := 190          # cm
var stats := {}
var skills: Array[String] = []
var level := 1
var xp := 0
var skin := 0              # visual variation
var hair := 0
var hair_color := 0
var price := 0
var sp_lv := 1             # 必殺技等級 1..5
var sp_pts := 0            # 技能點（每升一級 +1）

func stat(key: String) -> float:
	return float(stats.get(key, 50))

## 0..1 normalised attribute
func n(key: String) -> float:
	return clampf(stat(key) / 100.0, 0.05, 1.0)

func overall() -> int:
	var w: Dictionary = {"S": {"set": 3.0, "rcv": 1.0, "spd": 1.0, "blk": 0.6, "srv": 0.8, "atk": 0.3, "jmp": 0.5},
		"OH": {"atk": 2.4, "rcv": 1.8, "srv": 0.9, "jmp": 1.0, "blk": 0.7, "spd": 0.8, "set": 0.2},
		"MB": {"blk": 2.6, "atk": 1.6, "jmp": 1.3, "spd": 0.9, "srv": 0.7, "rcv": 0.3, "set": 0.2},
		"OPP": {"atk": 2.8, "blk": 1.2, "jmp": 1.2, "srv": 1.0, "rcv": 0.6, "spd": 0.7, "set": 0.2}}[role]
	var tot := 0.0
	var ws := 0.0
	for k in w:
		tot += stat(k) * w[k]
		ws += w[k]
	return int(round(tot / ws))

func has_skill(sk: String) -> bool:
	return skills.has(sk)

func reach_stand() -> float:
	return height / 100.0 * 1.33

func jump_height() -> float:
	return 0.55 + n("jmp") * 0.45

func run_speed() -> float:
	return 4.3 + n("spd") * 2.0

## Signature special move of this player (see DB.SPECIALS).
func special_id() -> String:
	return {"S": "phantom", "OH": "meteor", "MB": "shadow", "OPP": "thunder"}[role]

func xp_to_next() -> int:
	return 60 + level * 40

func add_xp(amount: int) -> int:
	## returns number of level-ups
	xp += amount
	var ups := 0
	while xp >= xp_to_next() and level < 30:
		xp -= xp_to_next()
		level += 1
		ups += 1
		sp_pts += 1
		_level_up_growth()
	return ups

func _level_up_growth() -> void:
	var main: Array = {"S": ["set", "spd"], "OH": ["atk", "rcv"], "MB": ["blk", "atk"], "OPP": ["atk", "srv"]}[role]
	for k in main:
		stats[k] = mini(99, int(stats[k]) + 2)
	var other: String = STATS[(level * 7 + number) % STATS.size()]
	stats[other] = mini(99, int(stats[other]) + 1)

func to_dict() -> Dictionary:
	return {"id": id, "name": name, "number": number, "role": role, "height": height,
		"stats": stats.duplicate(), "skills": skills.duplicate(), "level": level, "xp": xp,
		"skin": skin, "hair": hair, "hair_color": hair_color, "price": price, "sp_lv": sp_lv, "sp_pts": sp_pts}

static func from_dict(d: Dictionary) -> PlayerData:
	var p := PlayerData.new()
	p.id = str(d.get("id", ""))
	p.name = str(d.get("name", "選手"))
	p.number = int(d.get("number", 1))
	p.role = str(d.get("role", "OH"))
	p.height = int(d.get("height", 190))
	p.stats = {}
	var st: Dictionary = d.get("stats", {})
	for k in STATS:
		p.stats[k] = int(st.get(k, 50))
	p.skills.clear()
	for s in d.get("skills", []):
		p.skills.append(str(s))
	p.level = int(d.get("level", 1))
	p.xp = int(d.get("xp", 0))
	p.skin = int(d.get("skin", 0))
	p.hair = int(d.get("hair", 0))
	p.hair_color = int(d.get("hair_color", 0))
	p.price = int(d.get("price", 0))
	p.sp_lv = clampi(int(d.get("sp_lv", 1)), 1, 5)
	p.sp_pts = int(d.get("sp_pts", maxi(0, p.level - 1)))
	return p

func clone() -> PlayerData:
	return PlayerData.from_dict(to_dict())
