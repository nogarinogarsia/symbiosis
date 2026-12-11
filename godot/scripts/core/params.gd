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
## 게임 모드(false) / 전시 모드(true). 기본은 전시 모드. 개발자 패널에서 바꾸면 user://play_mode.cfg에 남음 (main.gd)
static var exhibition := true

## ───── 전시 모드 숫자 (과제전 인계 12/9 HANDOFF_1209.md「숫자 값」, 시뮬레이션으로 확정) ─────
## 맵별 확률표 [커먼, 언커먼, 레어, 에픽, 미시컬]. special = 스페셜 털(4종 중 외계 2종), rare = 희귀 스킨 칸, santa = 산타 칸
const EXHIBITION_ODDS := {
	"normal": {"special": [0.026, 0.073, 0.182, 0.222, 0.269], "rare": [0.052, 0.103, 0.172, 0.201, 0.201], "santa": [0.0, 0.0, 0.0, 0.0, 0.0]},
	"christmas": {"special": [0.010, 0.027, 0.067, 0.083, 0.100], "rare": [0.072, 0.143, 0.240, 0.280, 0.280], "santa": [0.013, 0.040, 0.107, 0.128, 0.160]},
}
const EXHIBITION_SKIN_NORMAL := [0.20, 0.24, 0.28, 0.30, 0.32]   # 일반 스킨 칸 (두 맵 공통)
const EXHIBITION_COOLDOWN_MS := 45e3   # 재교배 45초
const EXHIBITION_GROWTH_MS := 40e3     # 아기 → 성체 40초
const EXHIBITION_START_COINS := 500   # 12/11 보정 (인계본 200)
const EXHIBITION_INCOME_PER_MIN := [10, 20, 40, 80, 160]   # 1마리 분당 (특수털·스킨 ×2). 12/11 보정: 재교배 45초마다 커먼·언커먼 사랑방 교배는 계속 할 수 있게
const EXHIBITION_SELL_PRICE := [60, 120, 240, 480, 960]  # 판매가 (스킨 ×1.3, 숨은 유전자 1개당 +15%)
const EXHIBITION_SHOP_BREED_MULT := 0.4                  # 사랑방 교배비 = 판매가 × 0.4 (12/11 보정, 인계본 1.2)
const EXHIBITION_DEX_REWARD := [10, 20, 40, 80, 200]     # 도감 새 모습 보상 (스페셜 털은 미시컬 값)
const EXHIBITION_CARE_COOLDOWN_MS := 20e3                # 돌보기 다시 하기까지
const EXHIBITION_PEN_LEVELS := [
	{"capacity": 10, "cost": 0}, {"capacity": 12, "cost": 150}, {"capacity": 14, "cost": 250},
	{"capacity": 17, "cost": 400}, {"capacity": 20, "cost": 600}, {"capacity": 24, "cost": 900},
	{"capacity": 28, "cost": 1300}, {"capacity": 32, "cost": 1800},
]
const EXHIBITION_SHOP_RESET_COST := 100   # 사랑방 새로 불러오기 가격
const SHOP_REROLL_COST := 5               # 게임 모드 사랑방 새로 불러오기 가격

## 개발자 패널에서 고른 모드 (없으면 "") — user://play_mode.cfg
const MODE_PREF_PATH := "user://play_mode.cfg"

static func load_mode_pref() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(MODE_PREF_PATH) != OK: return ""
	return str(cfg.get_value("play", "mode", ""))

## 모드를 바꾼 직후 한 번: 그 모드의 시작 냥으로 새 게임 시작 (true면 꺼내면서 지움)
static func take_mode_fresh() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(MODE_PREF_PATH) != OK: return false
	var fresh := bool(cfg.get_value("play", "fresh", false))
	if fresh:
		cfg.set_value("play", "fresh", false)
		cfg.save(MODE_PREF_PATH)
	return fresh

static func save_mode_pref(mode: String) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("play", "mode", mode)
	cfg.set_value("play", "fresh", true)
	cfg.save(MODE_PREF_PATH)

static func growth_ms() -> float:
	return EXHIBITION_GROWTH_MS if exhibition else GROWTH_WINDOW_MS

static func cooldown_ms() -> float:
	return EXHIBITION_COOLDOWN_MS if exhibition else BREED_COOLDOWN_MS

static func growth_text() -> String:
	return "%d초" % int(growth_ms() / 1000) if exhibition else "1시간"

static func care_cooldown_ms() -> float:
	return EXHIBITION_CARE_COOLDOWN_MS if exhibition else 60e3

static func care_cooldown_text() -> String:
	return "%d초" % int(care_cooldown_ms() / 1000) if care_cooldown_ms() < 60e3 else "%d분" % int(care_cooldown_ms() / 60e3)

## 부모 등급(0~4)이 같을 때의 보너스 확률 [스페셜 털, 일반 스킨, 희귀 스킨, 산타 스킨]
static func bonus_row(grade: int) -> Array:
	grade = clampi(grade, 0, 4)
	if not exhibition: return BONUS[grade]
	var odds: Dictionary = EXHIBITION_ODDS["christmas" if MAP_THEME == "christmas" else "normal"]
	return [odds["special"][grade], EXHIBITION_SKIN_NORMAL[grade], odds["rare"][grade], odds["santa"][grade]]

static func pen_levels() -> Array:
	return EXHIBITION_PEN_LEVELS if exhibition else PEN_LEVELS

static func start_coins() -> int:
	return EXHIBITION_START_COINS if exhibition else START_COINS

## 고양이 1마리 시간당 수입 기본값(등급별). 전시는 분당 값 × 60
static func income_per_hour_base(grade: int) -> float:
	return EXHIBITION_INCOME_PER_MIN[grade] * 60.0 if exhibition else float(INCOME_PER_HOUR_BY_GRADE[grade])

static func income_special_per_hour() -> float:
	return EXHIBITION_INCOME_PER_MIN[4] * 60.0 if exhibition else float(INCOME_SPECIAL_PER_HOUR)

## 수입 표시: 전시는 분당, 게임은 시간당
static func income_label() -> String:
	return "분당 수입" if exhibition else "시간당 수입"

static func income_text(per_hour: float) -> String:
	return "%d냥 / 분" % roundi(per_hour / 60.0) if exhibition else "%d냥 / 시간" % roundi(per_hour)

static func income_short(per_hour: float) -> String:
	return "%d냥/분" % roundi(per_hour / 60.0) if exhibition else "%d냥/일" % int(per_hour * 24)

static func sell_base(grade: int, special: bool) -> float:
	if exhibition: return float(EXHIBITION_SELL_PRICE[4] if special else EXHIBITION_SELL_PRICE[grade])
	return float(SELL_SPECIAL if special else SELL_PRICE_BY_GRADE[grade])

static func shop_breed_mult() -> float:
	return EXHIBITION_SHOP_BREED_MULT if exhibition else SHOP_BREED_MULT

static func dex_reward(grade: int, special: bool) -> int:
	if exhibition: return EXHIBITION_DEX_REWARD[4] if special else EXHIBITION_DEX_REWARD[grade]
	return DEX_REWARD_SPECIAL if special else DEX_REWARD_BY_GRADE[grade]

static func shop_reroll_cost() -> int:
	return EXHIBITION_SHOP_RESET_COST if exhibition else SHOP_REROLL_COST

static func skin_pool(tier: int, theme := "", mode := "") -> Array:
	if theme == "": theme = MAP_THEME
	if mode == "": mode = SKIN_POOL_MODE
	var normal := [["chef","navy","detective","hanbok","monster","pinkmonster"],["wizard","crown","princess"],[]]   # 외계 선글라스는 외계 민트·라임 털에만 붙음 (CatEngine.roll_bonus)
	var christmas := [["rudolph","candycane","snowberry","snowman","festivefir"],["nutcracker","midnightrabbit","matchgirl","storybookwolf"],["santa"]]
	if mode == "all" or (mode == "christmas_all" and theme == "christmas"): return normal[tier]+christmas[tier]
	return christmas[tier].duplicate() if mode == "split" and theme == "christmas" else normal[tier].duplicate()
