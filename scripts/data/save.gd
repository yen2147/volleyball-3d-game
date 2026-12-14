extends Node
## Player profile: persisted to user://save.json (IndexedDB on the web) and
## mirrored to window.localStorage as a fallback.

const PATH := "user://save.json"
const LS_KEY := "spike_rise_save_v1"
const VERSION := 1

signal achievement_unlocked(id: String)

var data: Dictionary = {}
var my_team: TeamData
var disabled := false   # tests run without touching disk

func _ready() -> void:
	load_game()

func default_settings() -> Dictionary:
	var mobile := OS.has_feature("web_ios") or OS.has_feature("web_android") or OS.has_feature("mobile")
	return {"music": 0.55, "sfx": 0.85, "auto_move": true, "assist": 1, "marker": true,
		"speed": 0.88, "camera": 0, "quality": 0 if mobile else 1, "vibrate": true, "difficulty": 1, "cutin": true}

func new_profile() -> void:
	my_team = DB.make_player_team()
	data = {
		"version": VERSION,
		"saved_at": 0,
		"coins": 300,
		"settings": default_settings(),
		"tutorial_done": false,
		"training": {},
		"achievements": {},
		"stats": {"matches": 0, "wins": 0, "kills": 0, "aces": 0, "blocks": 0, "points": 0, "cups": 0, "titles": 0},
		"career": {},
		"cup": {},
		"market_seed": 1001,
		"market_bought": [],
		"kit": 0,
		"combos": {},
		"history": [],
	}

func load_game() -> void:
	new_profile()
	if disabled:
		return
	var best: Dictionary = {}
	if FileAccess.file_exists(PATH):
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				best = parsed
	var ls := _ls_get()
	if ls is Dictionary and int(ls.get("saved_at", 0)) > int(best.get("saved_at", -1)):
		best = ls
	if best.is_empty():
		return
	_apply(best)

func _apply(d: Dictionary) -> void:
	for k in d:
		if k == "team":
			continue
		data[k] = d[k]
	var st: Dictionary = default_settings()
	var cur: Dictionary = data.get("settings", {})
	for k in st:
		if not cur.has(k):
			cur[k] = st[k]
	data["settings"] = cur
	var stats: Dictionary = data.get("stats", {})
	for k in ["matches", "wins", "kills", "aces", "blocks", "points", "cups", "titles"]:
		if not stats.has(k):
			stats[k] = 0
	data["stats"] = stats
	if d.has("team") and d["team"] is Dictionary:
		my_team = TeamData.from_dict(d["team"])

func save_game() -> void:
	if disabled:
		return
	data["saved_at"] = int(Time.get_unix_time_from_system() * 1000.0)
	var out := data.duplicate(true)
	out["team"] = my_team.to_dict()
	var txt := JSON.stringify(out)
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(txt)
		f.close()
	_ls_set(txt)

func reset() -> void:
	new_profile()
	save_game()

func _ls_get() -> Variant:
	if not OS.has_feature("web"):
		return null
	var txt = JavaScriptBridge.eval("window.localStorage ? (localStorage.getItem('%s') || '') : ''" % LS_KEY, true)
	if txt is String and txt != "":
		return JSON.parse_string(txt)
	return null

func _ls_set(txt: String) -> void:
	if not OS.has_feature("web"):
		return
	var esc := JSON.stringify(txt)
	JavaScriptBridge.eval("try{localStorage.setItem('%s', %s)}catch(e){}" % [LS_KEY, esc], true)

# --- helpers -----------------------------------------------------------------

func setting(key: String) -> Variant:
	return data["settings"].get(key, default_settings().get(key))

func set_setting(key: String, value: Variant) -> void:
	data["settings"][key] = value

# ------------------------------------------------------------ 每日任務 ---

func today() -> String:
	return Time.get_date_string_from_system()

## Today's three missions (re-rolled on a new day).
func daily() -> Dictionary:
	var d: Dictionary = data.get("daily", {})
	if str(d.get("date", "")) != today():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(today())
		var ids: Array = DB.DAILY_POOL.keys()
		var pick: Array = []
		while pick.size() < 3:
			var id: String = ids[rng.randi() % ids.size()]
			if not pick.has(id):
				pick.append(id)
		var ms: Array = []
		for id in pick:
			ms.append({"id": id, "progress": 0, "claimed": false})
		d = {"date": today(), "missions": ms}
		data["daily"] = d
	return d

func daily_progress(key: String, n: int) -> void:
	if n <= 0:
		return
	for m in daily()["missions"]:
		var info: Dictionary = DB.DAILY_POOL[m["id"]]
		if info["key"] == key:
			m["progress"] = mini(int(info["goal"]), int(m["progress"]) + n)

func daily_claim(i: int) -> int:
	var m: Dictionary = daily()["missions"][i]
	var info: Dictionary = DB.DAILY_POOL[m["id"]]
	if m["claimed"] or int(m["progress"]) < int(info["goal"]):
		return 0
	m["claimed"] = true
	add_coins(int(info["coins"]))
	save_game()
	return int(info["coins"])

func coins() -> int:
	return int(data.get("coins", 0))

func add_coins(n: int) -> void:
	data["coins"] = maxi(0, coins() + n)

func stat_add(key: String, n := 1) -> void:
	data["stats"][key] = int(data["stats"].get(key, 0)) + n

func has_achievement(id: String) -> bool:
	return data["achievements"].has(id)

func unlock(id: String) -> bool:
	if has_achievement(id) or not DB.ACHIEVEMENTS.has(id):
		return false
	data["achievements"][id] = int(Time.get_unix_time_from_system())
	add_coins(int(DB.ACHIEVEMENTS[id]["coins"]))
	achievement_unlocked.emit(id)
	return true

func training_stars(drill: String) -> int:
	return int(data["training"].get(drill, 0))

func set_training_stars(drill: String, stars: int) -> void:
	if stars > training_stars(drill):
		data["training"][drill] = stars

func highest_tier_unlocked() -> int:
	var c: Dictionary = data.get("career", {})
	return int(c.get("max_tier", 1))
