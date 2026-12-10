class_name Params
extends RefCounted
## CAT_STAGE1_SPEC의 5등급·스킨 풀·전시 모드 파라미터.

const BREED_COOLDOWN_MS := 24.0 * 3600e3
const GROWTH_WINDOW_MS := 3600e3
const BODY_MUTATION_SIGMA := 0.08
const INCOME_PER_HOUR_BY_GRADE := [1, 2, 4, 8, 40]
const INCOME_SPECIAL_PER_HOUR := 40
const INCOME_CAP_HOURS := 24
const SELL_PRICE_BY_GRADE := [10, 25, 60, 150, 2500]
const SELL_SPECIAL := 2500
const CARRIER_BONUS_RATE := 0.15
const SHOP_BREED_MULT := 1.5
const DEX_REWARD_BY_GRADE := [5, 10, 20, 40, 500]
const DEX_REWARD_SPECIAL := 500
const DEX_MILESTONE_EVERY := 25
const DEX_MILESTONE_REWARD := 200
const SHOP_SIZE := 9   # 사랑방에는 수컷 9마리 · 암컷 9마리 (아빠·엄마 후보가 늘 9마리씩)
const SHOP_REFRESH_MS := 6.0 * 3600e3
const START_COINS := 999
const PLAYER_NAME := "아형"
const PEN_LEVELS := [
	{"capacity": 6, "cost": 0}, {"capacity": 7, "cost": 240}, {"capacity": 9, "cost": 650},
	{"capacity": 11, "cost": 1400}, {"capacity": 13, "cost": 2800}, {"capacity": 15, "cost": 5200},
	{"capacity": 17, "cost": 9000}, {"capacity": 19, "cost": 15000},
]

const GRADES := ["커먼", "언커먼", "레어", "에픽", "미시컬"]
const GRADE_COLORS := ["#a9a18f", "#7bbf6a", "#5aa9e6", "#b07be0", "#e7a342"]

## 창업(시작·샵·이웃) 개체군 대립유전자 빈도 (웹 FREQ에서 B의 b·bl을 b로 합침)
const FREQ := {
	"B": {"B": 0.70, "b": 0.30},
	"D": {"D": 0.70, "d": 0.30},
	"S": {"S": 0.28, "s": 0.72},
	"C": {"C": 0.90, "cs": 0.10},
	"O": {"O": 0.15, "o": 0.85},
}

const BONUS := [[0.03,0.14,0.03,0.01],[0.08,0.20,0.07,0.03],[0.20,0.28,0.12,0.08],[0.24,0.30,0.14,0.10],[0.30,0.32,0.16,0.12]]
static var MAP_THEME := "normal"
static var SKIN_POOL_MODE := "christmas_all"
static var exhibition := false

static func growth_ms() -> float:
	return 30e3 if exhibition else GROWTH_WINDOW_MS

static func cooldown_ms() -> float:
	return 60e3 if exhibition else BREED_COOLDOWN_MS

static func skin_pool(tier: int, theme := "", mode := "") -> Array:
	if theme == "": theme = MAP_THEME
	if mode == "": mode = SKIN_POOL_MODE
	var normal := [["chef","navy","detective","hanbok","monster","pinkmonster"],["wizard","crown","princess"],[]]   # 외계 선글라스는 외계 민트·라임 털에만 붙음 (CatEngine.roll_bonus)
	var christmas := [["rudolph","candycane","snowberry","snowman","festivefir"],["nutcracker","midnightrabbit","matchgirl","storybookwolf"],["santa"]]
	if mode == "all" or (mode == "christmas_all" and theme == "christmas"): return normal[tier]+christmas[tier]
	return christmas[tier].duplicate() if mode == "split" and theme == "christmas" else normal[tier].duplicate()
