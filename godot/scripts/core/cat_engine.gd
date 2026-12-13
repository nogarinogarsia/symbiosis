class_name CatEngine
extends RefCounted
## CAT_STAGE1_SPEC: 유전 외형을 보존하고 별도 RNG로 스페셜 털·스킨을 독립 추첨.

const SPECIALS := {"special_1":"외계 민트", "special_2":"오로라", "special_3":"우주", "special_4":"외계 라임"}
const SPECIAL_KEYS := ["special_1","special_2","special_3","special_4"]
## 외계 민트·라임은 언제나 외계 선글라스를 끼고 태어남 (털+스킨 한 세트)
const ALIEN_KEYS := ["special_1","special_4"]
const FANTASY := {}
const FANTASY_KEYS := []
const BODY_KEYS := ["whisker", "ear", "face", "bulk"]
const NAMES := ["모찌", "콩이", "나비", "하루", "모모", "루루", "코코", "보리", "두리", "토리", "포포", "미미", "라라", "나나", "로로", "루비", "체리", "베리", "쿠키", "초코", "라떼", "모카", "밀크", "크림", "버터", "치즈", "푸딩", "젤리", "머핀", "슈슈", "망고", "자두", "살구", "앵두", "유자", "율무", "레몬", "딸기", "복숭아", "홍시", "오디", "키위", "멜론", "포도", "귤이", "구미", "봉봉", "캔디", "와플", "소보로", "두부", "찹쌀", "인절미", "백설", "설기", "누룽지", "시루", "만두", "호빵", "단팥", "밤톨", "호두", "땅콩", "뽀뽀", "도토리", "감자", "고구마", "단호박", "옥수수", "찰떡", "구름", "솜이", "솜솜", "몽글", "뭉치", "뽀송", "보송", "방울", "이슬", "눈송이", "별이", "달이", "초승", "노을", "햇살", "봄이", "여름", "가을", "겨울", "새봄", "꼬미", "꾸꾸", "꼬물이", "까미", "까꿍", "쪼꼬", "또또", "뚜뚜", "망고미", "복실이"]

static var _id_counter := 1


static func costume_name(id: String) -> String:
	return Genetics.COSTUME_NAMES.get(id, id)


static func draw_allele(rng: Rng, table: Dictionary) -> String:
	var r := rng.next()
	var keys := table.keys()
	for k in keys:
		r -= table[k]
		if r < 0:
			return k
	return keys[keys.size() - 1]


static func random_genome(rng: Rng, sex := "F") -> Dictionary:
	var g := {}
	for loc in Genetics.LOCI:
		g[loc] = [draw_allele(rng, Params.FREQ[loc])] if loc == "O" and sex == "M" else [draw_allele(rng, Params.FREQ[loc]), draw_allele(rng, Params.FREQ[loc])]
	return g


static func hidden_carrier_count(genome: Dictionary) -> int:
	var n := 0
	for loc in Genetics.LOCI:
		if genome[loc].size() == 2 and genome[loc][0] != genome[loc][1]:
			n += 1
	return n


static func grade_index(genome: Dictionary) -> int:
	return Genetics.GRADE_ORDER.find(Genetics.grade_of(genome))


## 유전자형에서 파생 값(표현형·등급·도감 ID·보인자 수)을 다시 계산한다.
static func finalize_cat(cat: Dictionary) -> Dictionary:
	cat["genome"] = Genetics.normalize(cat["genome"], cat["sex"])
	var id := Genetics.phenotype_id(cat["genome"])
	var info: Dictionary = Genetics.PHENOTYPES[id]
	cat["ph"] = {"id": id, "name": info["name"], "base": info["base"], "bicolor": info["bicolor"],
		"genotype": Genetics.genotype_string(cat["genome"])}
	cat["baseGrade"] = grade_index(cat["genome"])
	var special = cat.get("special")
	cat["fantasy"] = null
	cat["grade"] = 4 if special != null else cat["baseGrade"]
	cat["catalogId"] = special if special != null else ("calico:" + str(int(cat.get("calicoPattern",0))) if id == "calico" else id)
	if special != null:
		cat["ph"]["name"] = SPECIALS[special]
	cat["skinRarity"] = skin_rarity(cat)
	cat["carriers"] = hidden_carrier_count(cat["genome"])
	return cat


static func is_special(cat: Dictionary) -> bool:
	return cat.get("grade") == 4


static func grade_label(cat: Dictionary) -> String:
	return Params.GRADES[cat["grade"]]


static func grade_color(cat: Dictionary) -> String:
	return Params.GRADE_COLORS[cat["grade"]]   # 등급별 색은 항상 같게 (특별 고양이도 미시컬 색)


static func phenotype_name(cat: Dictionary) -> String:
	return cat["ph"]["name"]


static func random_name(rng: Rng) -> String:
	return rng.pick(NAMES)


## 이미 마을에 있는 이름이면 아직 안 쓴 이름으로 바꿈(같은 seed면 같은 결과). 다 쓰였으면 숫자를 붙임
static func unique_name(current: String, taken: Dictionary, seed_value: String) -> String:
	if not taken.has(current): return current
	var free := NAMES.filter(func(n): return not taken.has(n))
	if not free.is_empty(): return Rng.new(seed_value + ":name").pick(free)
	var n := 2
	while taken.has("%s %d" % [current, n]): n += 1
	return "%s %d" % [current, n]


static func new_id() -> String:
	var id := "c" + String.num_int64(int(Time.get_unix_time_from_system() * 1000), 36) + String.num_int64(_id_counter, 36)
	_id_counter += 1
	return id


## 창업 개체 (시작·샵·이웃)
static func create_founder(seed_value: String, opts: Dictionary = {}) -> Dictionary:
	var rng := Rng.new(seed_value)
	var sex: String = opts["sex"] if opts.get("sex") != null else ("M" if rng.chance(0.5) else "F")
	var genome := random_genome(rng,sex)
	var body := {}
	for k in BODY_KEYS:
		body[k] = clampf(0.5 + rng.gauss() * 0.2, 0.0, 1.0)
	var special = null
	var personality = opts["personality"] if opts.has("personality") else rng.int_below(8)
	var cat := {
		"id": new_id(), "name": random_name(rng), "sex": sex, "genome": genome, "body": body,
		"special": special, "fantasy": null, "costume": null, "fatherId": null, "motherId": null, "generation": 1,
		"seed": seed_value, "birthTime": opts.get("birthTime", 0.0), "personality": personality,
		"lastBreedAt": -1e15, "calicoPattern": rng.int_below(3), "chubby": rng.chance(0.2),
	}
	return finalize_cat(cat)


## 금지: 부모↔자식, 형제자매(동복·이복 포함)
static func is_forbidden_pair(a: Dictionary, b: Dictionary) -> String:
	if a["id"] == b["id"]:
		return "자기 자신과는 교배할 수 없어요"
	if a.get("fatherId") == b["id"] or a.get("motherId") == b["id"] or b.get("fatherId") == a["id"] or b.get("motherId") == a["id"]:
		return "부모와 자식은 교배할 수 없어요"
	if (a.get("fatherId") != null and a.get("fatherId") == b.get("fatherId")) or (a.get("motherId") != null and a.get("motherId") == b.get("motherId")):
		return "형제자매는 교배할 수 없어요"
	return ""


static func breed_cooldown_remaining(cat: Dictionary, now_ms: float) -> float:
	return maxf(0,float(cat.get("lastBreedAt",-1e15))+Params.cooldown_ms()-now_ms)


static func can_breed(father, mother, now_ms: float) -> String:
	if father == null or mother == null:
		return "부모를 선택하세요"
	if father["sex"] != "M" or mother["sex"] != "F":
		return "수컷 1마리와 암컷 1마리가 필요해요"
	var bad := is_forbidden_pair(father, mother)
	if bad != "":
		return bad
	for c in [father, mother]:
		if c.get("personality") == null:
			return "%s은(는) 아직 아기라서 성장이 끝나야 해요 (%s)" % [c["name"], Params.growth_text()]
		if breed_cooldown_remaining(c,now_ms) > 0:
			return "%s은(는) 쿨다운 중이에요" % c["name"]
	return ""


static func breed(father: Dictionary, mother: Dictionary, seed_value: String, now_ms: float = 0.0) -> Dictionary:
	var rng := Rng.new(seed_value)
	var sex := "M" if rng.chance(0.5) else "F"
	var genome := {}
	for loc in Genetics.AUTOSOMAL:
		genome[loc] = [father["genome"][loc][rng.int_below(2)], mother["genome"][loc][rng.int_below(2)]]
	var ma: String = mother["genome"]["O"][rng.int_below(2)]
	genome["O"] = [ma] if sex == "M" else [father["genome"]["O"][0],ma]
	var body := {}
	for k in BODY_KEYS:
		var mid: float = (father["body"][k] + mother["body"][k]) / 2.0
		var spread: float = absf(father["body"][k] - mother["body"][k]) / 2.0
		body[k] = clampf(mid + (rng.next() - 0.5) * 2.0 * spread * 0.6 + rng.gauss() * Params.BODY_MUTATION_SIGMA, 0.0, 1.0)
	var bonus := roll_bonus(father["grade"],mother["grade"],seed_value)
	var special = bonus["special"]
	var cat := finalize_cat({
		"id": new_id(), "name": random_name(rng), "sex": sex, "genome": genome, "body": body,
		"special": special, "fantasy": null, "costume": bonus["costume"], "calicoPattern": rng.int_below(3), "chubby": rng.chance(0.2), "fatherId": father["id"], "motherId": mother["id"], "generation": 1+maxi(int(father.get("generation",1)),int(mother.get("generation",1))),
		"seed": seed_value, "birthTime": now_ms, "personality": null, "lastBreedAt": -1e15,
		"care": {"scores": [0, 0, 0, 0, 0, 0, 0, 0], "last": {}, "log": []},
	})
	return cat


static func sell_price(cat: Dictionary) -> int:
	var base: float = Params.sell_base(cat["grade"], is_special(cat))
	if cat.get("costume") != null:
		base *= 1.3
	base *= 1.0 + Params.CARRIER_BONUS_RATE * cat["carriers"]
	return int(round(base))


static func shop_breed_price(cat: Dictionary) -> int:
	return int(round(sell_price(cat) * Params.shop_breed_mult()))


static func income_per_hour(cat: Dictionary) -> float:
	var base: float = Params.income_per_hour_base(cat["grade"])
	if is_special(cat): base = maxf(base,Params.income_special_per_hour())
	if cat.get("special") != null or cat.get("costume") != null: base *= 2
	if cat.get("fantasy") != null: base *= 2
	return base



static func roll_bonus(a: int,b: int,seed_value: String,theme := "",mode := "") -> Dictionary:
	var out := {"special":null,"costume":null}
	if a != b: return out
	var row: Array = Params.bonus_row(a)
	var fur := Rng.new(seed_value+":fur")
	if fur.chance(row[0]): out["special"] = fur.pick(SPECIAL_KEYS)
	var skin := Rng.new(seed_value+":skin")
	var r := skin.next()
	for tier in 3:
		r -= row[tier+1]
		if r < 0:
			var pool := Params.skin_pool(tier,theme,mode)
			if not pool.is_empty(): out["costume"] = skin.pick(pool)
			break
	if out["special"] in ALIEN_KEYS: out["costume"] = "alienglasses"
	return out

static func skin_rarity(cat: Dictionary) -> String:
	var skin = cat.get("costume")
	if skin == null: return ""
	if skin == "santa": return "산타냥"
	if skin == "alienglasses": return "초희귀" if cat.get("special") in ALIEN_KEYS else "희귀"
	return "희귀" if skin in Params.skin_pool(1,"christmas","all") else "일반"

static func skin_name(cat: Dictionary) -> String:
	return "외계 선글라스" if cat.get("costume") == "alienglasses" and cat.get("special") in ALIEN_KEYS else costume_name(str(cat.get("costume","")))
