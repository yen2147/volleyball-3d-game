extends Node
## Static game content: clubs, skills, arenas, difficulty levels, achievements.

const SURNAMES := ["林", "陳", "張", "李", "王", "吳", "劉", "蔡", "楊", "許", "鄭", "謝", "郭", "洪", "曾", "邱", "廖", "賴", "周", "葉", "蘇", "莊", "江", "呂", "何", "羅", "高", "簡", "朱", "宋"]
const GIVEN_A := ["子", "承", "宇", "冠", "柏", "家", "俊", "彥", "志", "明", "翔", "浩", "建", "凱", "睿", "品", "宥", "立", "昱", "博", "文", "哲", "威", "嘉", "亦", "晨", "以", "允", "安", "辰"]
const GIVEN_B := ["軒", "恩", "宏", "廷", "翰", "豪", "傑", "瑋", "佑", "霖", "勳", "倫", "銘", "澤", "安", "宸", "誠", "樂", "揚", "峰", "達", "凡", "然", "希", "行", "遠", "書", "颯", "川", "穎"]

const SKILLS := {
	"cannon": {"name": "重砲", "desc": "扣球球速 +12%", "role": ["OH", "OPP", "MB"]},
	"jump_serve": {"name": "跳發砲台", "desc": "跳發球速與旋轉大幅提升", "role": ["OH", "OPP", "MB", "S"]},
	"float_master": {"name": "飄球大師", "desc": "飄球晃動更劇烈，對手難以判斷", "role": ["S", "OH", "OPP", "MB"]},
	"wall": {"name": "鐵壁", "desc": "攔網覆蓋範圍 +25%，更容易攔死", "role": ["MB", "OPP", "OH"]},
	"quick": {"name": "閃電快攻", "desc": "快攻成功率與速度提升", "role": ["MB"]},
	"magic_hands": {"name": "魔術手", "desc": "舉球更精準，二傳吊球更刁鑽", "role": ["S"]},
	"guardian": {"name": "守護神", "desc": "防守撲救範圍 +0.4 公尺，接球更穩", "role": ["OH", "S", "OPP", "MB"]},
	"clutch": {"name": "關鍵先生", "desc": "局末關鍵時刻（任一隊距離局點 5 分內）所有動作品質提升", "role": ["S", "OH", "OPP", "MB"]},
	"hawk_eye": {"name": "鷹眼", "desc": "攻擊落點更準，更會找空檔", "role": ["OH", "OPP", "MB", "S"]},
}

## 必殺技: each player has a signature attack special (by role) plus the four shared ones.
## Effects scale with the player's special level (1..5).
const SPECIALS := {
	"meteor": {"name": "流星重砲", "kind": "attack", "color": "ff7a1a", "desc": "全力一擊：球速大增、落點精準，攔網幾乎攔不住"},
	"thunder": {"name": "雷鳴重扣", "kind": "attack", "color": "b070ff", "desc": "帶電的重扣：就算被接到，對手的一傳也會大亂"},
	"shadow": {"name": "瞬影快攻", "kind": "attack", "color": "40e0ff", "desc": "快到看不見：對手的攔網完全跟不上"},
	"phantom": {"name": "幻影二次球", "kind": "attack", "color": "ffd23a", "desc": "舉球員二次球化為幻影：對手反應變慢，吊到空檔（按吊球）"},
	"god_set": {"name": "神之舉球", "kind": "set", "color": "ffe680", "desc": "完美舉球並騙開攔網，攻手面前沒有人攔"},
	"guard": {"name": "絕對守備", "kind": "dig", "color": "6ad0ff", "desc": "任何球都接成完美的一傳"},
	"comet": {"name": "彗星發球", "kind": "serve", "color": "ff5a8a", "desc": "高速旋轉發球，對手很難接好"},
	"sky_wall": {"name": "天空之牆", "kind": "block", "color": "9aff8a", "desc": "跳起的那一刻化為高牆，攔死機率大增"},
}

## 每日任務: three picked per day from this pool (progress keys are filled after matches / training).
const DAILY_POOL := {
	"win": {"text": "贏得 1 場比賽", "key": "wins", "goal": 1, "coins": 150},
	"matches": {"text": "完成 2 場比賽", "key": "matches", "goal": 2, "coins": 100},
	"hero_pts": {"text": "你操控的球員累計得 8 分", "key": "hero_points", "goal": 8, "coins": 120},
	"specials": {"text": "發動 3 次必殺技或組合技", "key": "specials", "goal": 3, "coins": 100},
	"perfect": {"text": "打出 10 次「完美」時機", "key": "perfect", "goal": 10, "coins": 100},
	"blocks": {"text": "攔網得分 2 次", "key": "blocks", "goal": 2, "coins": 100},
	"aces": {"text": "發球直接得分 2 次", "key": "aces", "goal": 2, "coins": 100},
	"digs": {"text": "接發球與防守 15 次", "key": "digs", "goal": 15, "coins": 80},
	"train": {"text": "完成 1 次訓練", "key": "training", "goal": 1, "coins": 80},
	"grade_a": {"text": "主角評價拿到 A 以上", "key": "grade_a", "goal": 1, "coins": 150},
}

## 組合技: setter + hitter pairs, unlocked and levelled with coins in 球員養成.
const COMBOS := {
	"s_mb": {"name": "雷光閃擊", "roles": ["S", "MB"], "color": "40e0ff", "cost": 400, "desc": "舉球員與攔中同步起跳的極速快攻，無法攔網"},
	"s_oh": {"name": "天墜流星", "roles": ["S", "OH"], "color": "ff7a1a", "desc": "拉高的完美長舉，主攻從天而降全力重砲", "cost": 600},
	"s_opp": {"name": "雙翼轟雷", "roles": ["S", "OPP"], "color": "b070ff", "desc": "舉球員背傳給副攻，雙翼展開的雷霆一擊", "cost": 600},
}

const DIFFICULTY := [
	{"name": "新手", "react": 0.40, "err": 2.2, "skill": 0.62, "read": 0.32, "aggr": 0.32, "desc": "對手常失誤，適合剛上手"},
	{"name": "業餘", "react": 0.28, "err": 1.55, "skill": 0.80, "read": 0.52, "aggr": 0.55, "desc": "均衡的對手，會打出有威脅的攻擊"},
	{"name": "職業", "react": 0.19, "err": 1.15, "skill": 0.93, "read": 0.72, "aggr": 0.78, "desc": "快速讀攔、精準攻擊，需要穩定操作"},
	{"name": "傳奇", "react": 0.13, "err": 0.88, "skill": 1.03, "read": 0.88, "aggr": 0.95, "desc": "頂尖戰術與失誤極少的強敵"},
]

const ARENAS := [
	{"id": "community", "name": "社區體育館", "floor": Color(0.80, 0.56, 0.32), "court": Color(0.85, 0.47, 0.22), "free": Color(0.24, 0.48, 0.40), "wall": Color(0.20, 0.24, 0.32), "light": 1.0, "crowd": 0.35, "tier": 1},
	{"id": "dome", "name": "城市巨蛋", "floor": Color(0.15, 0.33, 0.55), "court": Color(0.93, 0.55, 0.20), "free": Color(0.12, 0.30, 0.58), "wall": Color(0.10, 0.12, 0.20), "light": 1.15, "crowd": 0.7, "tier": 2},
	{"id": "palace", "name": "冠軍殿堂", "floor": Color(0.10, 0.10, 0.14), "court": Color(0.20, 0.42, 0.78), "free": Color(0.58, 0.16, 0.22), "wall": Color(0.06, 0.06, 0.10), "light": 1.25, "crowd": 1.0, "tier": 3},
]

const TIERS := [
	{"name": "城市聯賽", "arena": 0, "reward": 1.0},
	{"name": "全國聯賽", "arena": 1, "reward": 1.5},
	{"name": "天際冠軍盃", "arena": 2, "reward": 2.2},
]

const TEAM_DEFS := [
	# id, name, short, color1, color2, tier, base rating, style, motto
	["harbor", "港灣海鷗", "HBR", "f2f2f2", "2a7fd4", 1, 44, "defense", "接得起來就有機會"],
	["foxes", "山城火狐", "FOX", "ff7a1a", "3a2a20", 1, 47, "speed", "快一步，就贏一步"],
	["academy", "晨星學院", "MSA", "8fd3ff", "1b2a5c", 1, 49, "balanced", "練習不會背叛你"],
	["steel", "鋼鐵工人", "STL", "9aa3ad", "202326", 1, 52, "power", "硬碰硬"],
	["hares", "綠谷野兔", "HRE", "65d36e", "16402a", 1, 50, "speed", "跳得比誰都高"],
	["ronin", "北岸浪人", "RNN", "e8d6a8", "5b2a86", 1, 54, "balanced", "一球一世界"],
	["brick", "紅磚隊", "BRK", "c8423a", "f0e0c8", 1, 57, "power", "城市之王"],
	["eagles", "雷霆鷹", "THE", "ffd23a", "222222", 2, 63, "power", "從天而降"],
	["aurora", "極光", "AUR", "4de0c0", "28306a", 2, 64, "speed", "在你看見前結束"],
	["kuroshio", "黑潮", "KRS", "2a3a6a", "6ad0ff", 2, 66, "defense", "潮水不會停"],
	["tigers", "白虎", "WTG", "f6f6f6", "e04040", 2, 67, "balanced", "王者之風"],
	["blaze", "赤焰", "BLZ", "ff4a2a", "ffd080", 2, 69, "power", "燃燒吧"],
	["whales", "藍鯨", "WHL", "3070e0", "c0e4ff", 2, 70, "defense", "深海般的防守"],
	["jade", "翡翠龍", "JDE", "18a070", "f4e2a0", 2, 72, "balanced", "龍騰四海"],
	["sovereign", "天穹王者", "SVR", "f4c430", "4a1a6a", 3, 78, "balanced", "王座只有一個"],
	["storm", "風暴", "STM", "7a8cff", "10142a", 3, 79, "speed", "風暴來臨"],
	["phoenix", "鳳凰", "PHX", "ff5a3a", "ffcf3a", 3, 81, "power", "浴火重生"],
	["wolves", "冰原狼", "ICW", "d8f0ff", "3a5a7a", 3, 82, "defense", "群狼戰術"],
	["night", "暗夜", "NGT", "30304a", "b070ff", 3, 84, "speed", "無聲的致命一擊"],
	["lions", "金獅", "LNS", "e0a020", "5a2a10", 3, 86, "power", "百獸之王"],
	["galaxy", "銀河", "GLX", "1a1a40", "80f0ff", 3, 88, "balanced", "傳奇的終點"],
]

const PLAYER_TEAM := ["dawn", "曙光隊", "DWN", "ff8a3d", "1b2440", 1, 46, "balanced", "從零開始，飛向天際"]

const ACHIEVEMENTS := {
	"first_win": {"name": "首勝", "desc": "贏得第一場比賽", "coins": 100},
	"first_ace": {"name": "發球得分", "desc": "打出第一顆 ACE", "coins": 50},
	"first_block": {"name": "攔網得分", "desc": "攔網直接得分", "coins": 50},
	"perfect_spike": {"name": "完美扣殺", "desc": "以完美時機扣球得分", "coins": 60},
	"rally_15": {"name": "馬拉松回合", "desc": "一個回合來回 15 次觸球", "coins": 80},
	"comeback": {"name": "逆轉勝", "desc": "落後 5 分以上逆轉贏下該局", "coins": 120},
	"sweep": {"name": "橫掃", "desc": "不失一局贏得三局以上的比賽", "coins": 120},
	"tutorial": {"name": "新人報到", "desc": "完成新手教學", "coins": 80},
	"train_all": {"name": "苦練不懈", "desc": "每項訓練都取得至少 1 顆星", "coins": 150},
	"train_master": {"name": "訓練大師", "desc": "所有訓練取得 3 顆星", "coins": 300},
	"league_tier1": {"name": "城市霸主", "desc": "奪得城市聯賽冠軍", "coins": 400},
	"league_tier2": {"name": "全國制霸", "desc": "奪得全國聯賽冠軍", "coins": 700},
	"league_tier3": {"name": "天際之巔", "desc": "奪得天際冠軍盃", "coins": 1200},
	"cup_win": {"name": "盃賽冠軍", "desc": "贏得一次錦標賽", "coins": 300},
	"legend_win": {"name": "屠龍者", "desc": "在傳奇難度下贏得比賽", "coins": 500},
	"level10": {"name": "成長中", "desc": "任一球員達到 10 級", "coins": 150},
	"recruit": {"name": "新血加入", "desc": "從轉會市場簽下一名球員", "coins": 80},
	"wins_10": {"name": "十連勝之路", "desc": "累計贏得 10 場比賽", "coins": 250},
	"kills_100": {"name": "百發百中", "desc": "累計扣球得分 100 次", "coins": 250},
	"skill_up": {"name": "絕招覺醒", "desc": "為球員學會第一個技能", "coins": 80},
}

var teams: Dictionary = {}

func _ready() -> void:
	for d in TEAM_DEFS:
		var t := make_team(d)
		teams[t.id] = t

func team(id: String) -> TeamData:
	return teams.get(id)

func tier_teams(tier: int) -> Array:
	var out := []
	for d in TEAM_DEFS:
		if d[5] == tier:
			out.append(d[0])
	return out

func make_team(d: Array) -> TeamData:
	var t := TeamData.new()
	t.id = d[0]
	t.name = d[1]
	t.short = d[2]
	t.color1 = Color.html(d[3])
	t.color2 = Color.html(d[4])
	t.tier = d[5]
	t.style = d[7]
	t.motto = d[8]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(t.id)
	var roles := ["S", "OH", "MB", "OPP", "OH", "MB", "OH", "S"]
	var used_numbers := {}
	for i in roles.size():
		var base: int = d[6] - (6 if i >= 6 else 0)
		var p := make_player(rng, roles[i], base, t.style)
		var num := rng.randi_range(1, 24)
		while used_numbers.has(num):
			num = rng.randi_range(1, 24)
		used_numbers[num] = true
		p.number = num
		p.id = "%s_%d" % [t.id, i]
		t.players.append(p)
	t.lineup = [0, 1, 2, 3, 4, 5]
	return t

func make_player(rng: RandomNumberGenerator, role: String, base: int, style := "balanced") -> PlayerData:
	var p := PlayerData.new()
	p.role = role
	p.name = SURNAMES[rng.randi() % SURNAMES.size()] + GIVEN_A[rng.randi() % GIVEN_A.size()] + GIVEN_B[rng.randi() % GIVEN_B.size()]
	var prof: Dictionary = {
		"S": {"atk": -14, "srv": 0, "rcv": 2, "set": 16, "blk": -8, "jmp": -4, "spd": 6},
		"OH": {"atk": 8, "srv": 2, "rcv": 8, "set": -10, "blk": -2, "jmp": 4, "spd": 2},
		"MB": {"atk": 4, "srv": -4, "rcv": -14, "set": -14, "blk": 14, "jmp": 8, "spd": -2},
		"OPP": {"atk": 12, "srv": 6, "rcv": -6, "set": -10, "blk": 4, "jmp": 6, "spd": 0},
	}[role]
	var sty: Dictionary = {"balanced": {}, "power": {"atk": 5, "srv": 4, "rcv": -4, "spd": -3},
		"speed": {"spd": 6, "set": 3, "atk": -2, "blk": -3}, "defense": {"rcv": 7, "blk": 2, "atk": -4, "srv": -2}}[style]
	for k in PlayerData.STATS:
		var v: int = base + int(prof[k]) + int(sty.get(k, 0)) + rng.randi_range(-5, 5)
		p.stats[k] = clampi(v, 20, 99)
	p.height = {"S": 186, "OH": 193, "MB": 201, "OPP": 197}[role] + rng.randi_range(-5, 5)
	p.skin = rng.randi() % 4
	p.hair = rng.randi() % 4
	p.hair_color = rng.randi() % 4
	p.level = 1 + int(maxf(0.0, base - 40) / 4.0)
	p.sp_pts = p.level - 1
	if base >= 62:
		var pool := []
		for sk in SKILLS:
			if SKILLS[sk]["role"].has(role):
				pool.append(sk)
		p.skills.append(pool[rng.randi() % pool.size()])
		if base >= 80 and rng.randf() < 0.6:
			var s2: String = pool[rng.randi() % pool.size()]
			if not p.skills.has(s2):
				p.skills.append(s2)
	return p

func make_player_team() -> TeamData:
	return make_team(PLAYER_TEAM)

## Market players for the given season: deterministic per seed.
func market_players(seed_val: int, tier: int) -> Array[PlayerData]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var out: Array[PlayerData] = []
	var roles := ["S", "OH", "MB", "OPP", "OH"]
	for i in 4:
		var base := 46 + tier * 9 + rng.randi_range(-3, 6)
		var p := make_player(rng, roles[rng.randi() % roles.size()], base)
		p.number = rng.randi_range(1, 30)
		p.id = "mkt_%d_%d" % [seed_val, i]
		p.price = 120 + (p.overall() - 40) * 18
		out.append(p)
	return out

func difficulty(i: int) -> Dictionary:
	return DIFFICULTY[clampi(i, 0, DIFFICULTY.size() - 1)]
