class_name GameState
extends RefCounted
## 웹 game.js: 보유 고양이, 사랑방, 이웃(NPC, 교배 신청), 도감, 재화, 저장.
## 실행 중인 게임은 GameState.current 하나를 공유한다.

const KEY := "catgene-save-v1"
const NPC_DEF := [
	{"id": "n1", "name": "지우", "icon": "🌰"}, {"id": "n2", "name": "지혜", "icon": "☁️"}, {"id": "n3", "name": "하은", "icon": "🍑"},
	{"id": "n4", "name": "아형", "icon": "🍬"}, {"id": "n5", "name": "김윤지 교수님", "icon": "🎀"},
]

static var current: GameState

var storage: Storage
var coins: float = 0
var income_remainder: float = 0
var pen_level: int = 1
var pen_bonus: int = 0   # 개발자 패널에서 늘린 정원
var player_name := ""
var cats: Dictionary = {}
var mine: Array = []
var shop: Array = []
var npcs: Array = []
var dex: Dictionary = {}
var last_collect: float = 0
var shop_refresh_at: float = 0
var offset: float = 0
var seq: int = 0
var event_log: Array = []
var village_ballot: Dictionary = {}
## 전시(아케이드) 모드: 기기 하나로 여러 사람이 차례로 플레이. 게시판에 올린 고양이는 게임이 바뀌어도 순위에 남는다.
## 순위 저장소는 게임 저장과 따로 둔 파일(user://exhibition-hall.json). 게시·투표·저장 때마다 자동으로 기록한다.
const HALL_KEY := "exhibition-hall"
const HALL_MAX := 60          # 순위에 남기는 고양이 수 (넘치면 표가 가장 적고 오래된 것부터 뺀다)
static var arcade := false
var hall_cats := {}           # 앞사람들이 남긴 고양이 (내 고양이·마을 고양이와 따로)
var save_error := ""
var load_issue = null   # {raw, message}
var _breed_attempt := {} # Transient, pair-bound authorization. Never serialized.
## 전시 튜토리얼 연출용 (저장 안 함): 다음 교배 결과를 정해진 모습으로
var tutorial_next := ""        # "grade:N" = 그 등급 아기, "plain" = 보너스 없는 평범한 아기, "phenotype:<id>" / "calico:<n>" = 그 모습으로
var tutorial_skip_challenge := false   # 튜토리얼 이웃 교배: 이웃이 바로 수락(미니게임 없음)


## localStorage 대신 쓰는 저장소. 기본은 user:// 파일
class Storage:
	func get_item(key: String):
		var path := "user://%s.json" % key
		if not FileAccess.file_exists(path):
			return null
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			push_error("저장 파일을 열 수 없음")
			return null
		return f.get_as_text()

	func set_item(key: String, value: String) -> bool:
		var path := "user://%s.json" % key
		var tmp := path + ".tmp"
		var f := FileAccess.open(tmp, FileAccess.WRITE)
		if f == null:
			return false
		f.store_string(value)
		f.close()
		return DirAccess.rename_absolute(tmp, path) == OK

	func remove_item(key: String) -> void:
		var path := "user://%s.json" % key
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


## 테스트용 메모리 저장소
class MemoryStorage extends Storage:
	var data := {}
	var fail_writes := false

	func get_item(key: String):
		return data.get(key)

	func set_item(key: String, value: String) -> bool:
		if fail_writes:
			return false
		data[key] = value
		return true

	func remove_item(key: String) -> void:
		data.erase(key)


func _init(store: Storage = null) -> void:
	storage = store if store != null else Storage.new()


## 실제 시각(ms). 테스트에서 바꿔 끼울 수 있다 (웹 테스트의 Date.now 대체)
var clock: Callable = func() -> float: return Time.get_unix_time_from_system() * 1000.0


func now() -> float:
	return clock.call() + offset


func _uid() -> String:
	return Rng.random_seed_string()


func add_cat(c: Dictionary) -> Dictionary:
	# 새 고양이 이름이 기존 고양이와 겹치지 않게 (예: '김치'가 여러 마리 나오던 문제)
	var taken := {}
	for other in cats.values():
		if other["id"] != c["id"]: taken[str(other.get("name",""))] = true
	c["name"] = CatEngine.unique_name(str(c.get("name","")), taken, str(c.get("seed", c["id"])))
	cats[c["id"]] = c
	return c


func make_founder(prefix: String, opts: Dictionary = {}) -> Dictionary:
	var o := {"birthTime": now() - 2 * Params.growth_ms()}
	o.merge(opts, true)
	return add_cat(CatEngine.create_founder("%s-%s" % [prefix, _uid()], o))


## 이웃 고양이: 원하는 등급·성별이 나올 때까지 씨앗을 바꿔 가며 만든다
func make_graded_founder(prefix: String, grade: int, sex: String) -> Dictionary:
	var base := "%s-%s" % [prefix, _uid()]
	var c := {}
	for attempt in 400:
		c = CatEngine.create_founder("%s-%d" % [base, attempt], {"sex": sex, "birthTime": now() - 2 * Params.growth_ms()})
		if int(c["grade"]) == grade or grade >= 4: break
	var rng := Rng.new(base)
	if grade >= 4:   # 미시컬은 특별 고양이
		c["special"] = rng.pick(CatEngine.SPECIAL_KEYS)
	elif int(c["grade"]) != grade:
		# 드문 등급은 무작위로 잘 안 나오니 그 등급 무늬의 유전자로 맞춘다
		var looks: Array = [["BBDDSs"], ["BbDDss", "bbDdss"], ["bbddSs"], ["BbDdSs", "BbDdss"]][grade]
		c["genome"] = Genetics.parse_genotype(rng.pick(looks))
		c["genome"]["C"] = ["cs", "cs"] if grade == 3 else ["C", "C"]
		c["genome"]["O"] = ["o"] if sex == "M" else ["o", "o"]
	CatEngine.finalize_cat(c)
	return add_cat(c)


## 이웃마다 네 마리: 다섯 등급 중 이웃 순서에 해당하는 등급 하나만 빼고 한 마리씩 둔다.
## 성별은 이웃마다 엇갈려서 마을 전체로는 등급마다 수컷·암컷이 모두 있다.
static func npc_grades(npc_index: int) -> Array:
	var out := []
	for grade in Genetics.GRADE_ORDER.size():
		if grade != npc_index % Genetics.GRADE_ORDER.size(): out.append(grade)
	return out


static func npc_grade_sex(npc_index: int, grade: int) -> String:
	return "M" if (npc_index + grade) % 2 == 0 else "F"


func ensure_npc_all_grades() -> void:
	for i in npcs.size():
		var list: Array = npcs[i]["cats"]
		var out := []
		for grade in npc_grades(i):
			var sex := npc_grade_sex(i, grade)
			var pick := ""
			for id in list:
				if id in out or not cats.has(id): continue
				if int(cats[id]["grade"]) == grade and cats[id]["sex"] == sex: pick = id; break
			if pick == "": pick = make_graded_founder("npc" + npcs[i]["id"], grade, sex)["id"]
			out.append(pick)
		npcs[i]["cats"] = out


func new_game() -> void:
	cancel_breed_challenge()
	player_name = ""
	offset = 0
	coins = Params.start_coins()
	income_remainder = 0
	pen_level = 1
	pen_bonus = 0
	cats = {}
	mine = []
	shop = []
	npcs = []
	dex = {}
	last_collect = now()
	shop_refresh_at = now() + Params.SHOP_REFRESH_MS
	seq = 0
	event_log = []
	village_ballot = {}
	for sex in ["M", "F", "M", "F"]:
		var c := make_founder("start", {"sex": sex, "specialChance": 0.0})
		if Params.exhibition:
			c["genome"] = Genetics.normalize(Genetics.parse_genotype("BBDDss" if mine.size() < 2 else "BBDDSS"),sex)
			CatEngine.finalize_cat(c)
		mine.append(c["id"])
		register_dex(c, true)
	refill_shop()
	for n in NPC_DEF:
		var entry: Dictionary = n.duplicate()
		var ids := []
		for grade in npc_grades(npcs.size()):
			ids.append(make_graded_founder("npc" + n["id"], grade, npc_grade_sex(npcs.size(), grade))["id"])
		entry["cats"] = ids
		npcs.append(entry)
	hall_sync()
	save()


## 사랑방 새로 불러오기: 냥을 내고, 지금 있는 사랑방 고양이(손님 제외)를 보내고 새 고양이로 채운다
func reroll_shop() -> String:
	if coins < Params.shop_reroll_cost(): return "냥이 부족해요"
	coins -= Params.shop_reroll_cost()
	var keep := shop.filter(func(id): return cats.has(id) and bool(cats[id].get("sarangbangGuest", false)))
	for id in shop:
		if keep.has(id) or mine.has(id): continue
		var owned := false
		for n in npcs:
			if n["cats"].has(id): owned = true
		if not owned: cats.erase(id)
	shop = keep
	refill_shop()
	save()
	return ""


func refill_shop() -> void:
	shop = shop.filter(func(id): return cats.has(id))
	# 수컷·암컷 각각 정해진 마릿수로 (남는 자리는 줄이고 손님 고양이는 남긴다) — 새로 불러와도 늘 9마리씩
	for sex in ["M", "F"]:
		var mine_sex := shop.filter(func(id): return cats[id]["sex"] == sex)
		var i := mine_sex.size() - 1
		while mine_sex.size() > Params.SHOP_SIZE and i >= 0:
			if not bool(cats[mine_sex[i]].get("sarangbangGuest", false)):
				shop.erase(mine_sex[i])
				mine_sex.remove_at(i)
			i -= 1
		while mine_sex.size() < Params.SHOP_SIZE:
			var id: String = make_founder("shop", {"sex": sex})["id"]
			shop.append(id)
			mine_sex.append(id)
	ensure_shop_variety()


static func shop_design_key(c: Dictionary) -> String:
	return str(c["catalogId"])+"|"+str(c.get("costume",""))


func ensure_shop_variety() -> void:
	var seen := {}
	var duplicates := []
	for i in shop.size():
		var key := shop_design_key(cat(shop[i]))
		if seen.has(key):
			if not cat(shop[i]).get("sarangbangGuest",false) and CatEngine.breed_cooldown_remaining(cat(shop[i]),now()) <= 0: duplicates.append(i)
		else: seen[key] = true
	while seen.size()<3 and not duplicates.is_empty():
		var candidate: Dictionary = {}
		var source: Dictionary = cat(shop[duplicates.back()])
		for attempt in 24:
			candidate = CatEngine.create_founder("shop-variety-"+source["seed"]+str(attempt),{"birthTime":source["birthTime"],"sex":source["sex"]})
			candidate["id"] = "variety-"+str(source["id"]).sha256_text().left(20)
			if not seen.has(shop_design_key(candidate)): break
		if seen.has(shop_design_key(candidate)):
			# Ordinary black/white/bicolor founders are a bounded fallback, never rare rewards.
			for genotype in ["BBDDss","BBDDSS","BBDDSs"]:
				candidate["genome"] = Genetics.normalize(Genetics.parse_genotype(genotype),candidate["sex"])
				candidate["genome"]["O"] = ["o"] if candidate["sex"]=="M" else ["o","o"]
				CatEngine.finalize_cat(candidate)
				if not seen.has(shop_design_key(candidate)): break
		seen[shop_design_key(candidate)] = true
		add_cat(candidate)
		shop[duplicates.pop_back()] = candidate["id"]


func refresh_shop(t: float = -1) -> bool:
	if t < 0:
		t = now()
	if shop_refresh_at == 0:
		shop_refresh_at = t + Params.SHOP_REFRESH_MS
		return false
	if t < shop_refresh_at:
		return false
	shop = shop.filter(func(id): return cats.has(id) and (cat(id).get("sarangbangGuest",false) or CatEngine.breed_cooldown_remaining(cat(id),t)>0))
	refill_shop()
	shop_refresh_at = t + Params.SHOP_REFRESH_MS
	save()
	return true


func save() -> bool:
	if load_issue != null:
		save_error = "기존 저장을 보호하고 있어요. 복구 화면에서 진행 방법을 선택해 주세요."
		return false
	_write_hall()
	if storage.set_item(save_key(), export_save()):
		save_error = ""
		return true
	save_error = "저장 공간에 기록하지 못했어요. 진행 백업을 내려받아 주세요."
	return false


func snapshot() -> Dictionary:
	return {"playerName":player_name,"coins": coins, "incomeRemainder": income_remainder, "penLevel": pen_level, "penBonus": pen_bonus, "cats": cats, "mine": mine, "shop": shop,
		"npcs": npcs, "dex": dex, "lastCollect": last_collect, "shopRefreshAt": shop_refresh_at, "offset": offset, "seq": seq,
		"villageBallot": _ballot_for_save(), "log": event_log, "version": 2, "npcAllGrades": true, "npcFourCats": true, "exhibition": Params.exhibition, "savedAt": clock.call()}


func export_save() -> String:
	return JSON.stringify(snapshot(), "  ")


## JSON 숫자는 float로 읽히므로 정수 필드를 되돌린다.
static func _normalize_cat(c: Dictionary) -> Dictionary:
	var out := c.duplicate(true)
	if out.get("personality") != null:
		out["personality"] = int(out["personality"])
	if out.get("lastBreedAt") == null:
		out["lastBreedAt"] = -1e15
	if out.get("care") is Dictionary:
		var scores := []
		for s in out["care"]["scores"]:
			scores.append(float(s))
		out["care"]["scores"] = scores
	var rng := Rng.new(str(out["seed"])+":migration")
	if not out["genome"].has("O"):
		out["genome"]["O"] = [CatEngine.draw_allele(rng,Params.FREQ["O"])]
		if out["sex"] == "F": out["genome"]["O"].append(CatEngine.draw_allele(rng,Params.FREQ["O"]))
	out["genome"] = Genetics.normalize(out["genome"],out["sex"])
	if not out.has("chubby"): out["chubby"] = rng.chance(0.2)
	if not out.has("calicoPattern"): out["calicoPattern"] = rng.int_below(3)
	out["calicoPattern"] = int(out["calicoPattern"])
	var old_special := ["sphynx","manx","curl","singapura"].find(str(out.get("special")))
	var old_fantasy := ["mint","aurora","galaxy","holo"].find(str(out.get("fantasy")))
	if old_special >= 0: out["special"] = CatEngine.SPECIAL_KEYS[old_special]
	elif old_fantasy >= 0: out["special"] = CatEngine.SPECIAL_KEYS[old_fantasy]
	if out.get("costume") == "captain": out["costume"] = "navy"
	if out.get("costume") == "explorer": out["costume"] = "detective"
	return CatEngine.finalize_cat(out)


## 실패하면 오류 메시지, 성공하면 ""
func import_save(raw) -> String:
	if not (raw is String):
		return SaveData.ERR
	var json := JSON.new()
	if json.parse(raw) != OK:
		return SaveData.ERR
	var data = json.data
	var err := SaveData.validate(data)
	if err != "":
		return err
	if bool(data.get("exhibition",false)) != Params.exhibition: return "기본 저장과 전시 저장은 분리해서 사용해 주세요"
	if float(data.get("version",1)) == 1 and storage.get_item(save_key()+"-before-stage1") == null:
		if not storage.set_item(save_key()+"-before-stage1",raw): return "기존 원본 백업을 저장하지 못해 이전을 중단했어요"
	var new_cats := {}
	for id in data["cats"]:
		new_cats[id] = _normalize_cat(data["cats"][id])
	rebuild_generations(new_cats)
	# 검사·재계산이 모두 끝난 뒤에만 교체한다
	cancel_breed_challenge()
	coins = float(data["coins"])
	player_name = str(data.get("playerName",""))
	income_remainder = float(data.get("incomeRemainder", 0) if data.get("incomeRemainder") != null else 0)
	pen_level = int(data["penLevel"]) if data.get("penLevel") != null else 1
	pen_bonus = maxi(0, int(data.get("penBonus", 0)) if SaveData._num(data.get("penBonus")) else 0)
	cats = new_cats
	mine = data["mine"].duplicate()
	shop = data["shop"].duplicate()
	npcs = data["npcs"].duplicate(true)
	# Stable NPC identities keep their cats and IDs across the name update.
	for i in mini(NPC_DEF.size(),npcs.size()): npcs[i]["name"] = NPC_DEF[i]["name"]
	dex = {}
	for old_key in data["dex"]:
		var e: Dictionary = data["dex"][old_key]
		var key: String = old_key if str(old_key).begins_with("costume:") else cats[e["catId"]]["catalogId"]
		if not dex.has(key) or e["first"] < dex[key]["first"]: dex[key] = e.duplicate(true)
	for record in dex.values().duplicate():
		var recorded: Dictionary = cats[record["catId"]]
		if recorded.get("costume") != null and not dex.has("costume:"+recorded["costume"]): dex["costume:"+recorded["costume"]] = record.duplicate()
	for id in mine:
		var owned_cat: Dictionary = cats[id]
		if owned_cat.get("costume") != null and not dex.has("costume:"+owned_cat["costume"]):
			dex["costume:"+owned_cat["costume"]] = {"first":float(data.get("savedAt",0)),"catId":id}
	last_collect = float(data["lastCollect"])
	offset = float(data["offset"])
	var sra = data.get("shopRefreshAt")
	shop_refresh_at = float(sra) if SaveData._num(sra) else clock.call() + offset + Params.SHOP_REFRESH_MS
	seq = int(data.get("seq", 0) if data.get("seq") != null else 0)
	event_log = data["log"] if data.get("log") is Array else []
	village_ballot = data.get("villageBallot",{}).duplicate(true)
	for entry in village_ballot.get("entries",[]):
		entry["votes"] = int(entry["votes"])
		for who in entry.get("supporters",{}): entry["supporters"][who] = int(entry["supporters"][who])
	for neighbor in npcs:
		while neighbor["cats"].size()<4:
			neighbor["cats"].append(make_founder("npc"+neighbor["id"],{})["id"])
	if not bool(data.get("npcFourCats", false)): ensure_npc_all_grades()
	load_issue = null
	ensure_shop_variety()
	hall_sync()
	save()
	return ""


static func rebuild_generations(lineage: Dictionary) -> void:
	# Resolve ancestors before descendants without recursion or dictionary-order dependence.
	var pending := {}; var children := {}; var ready := []
	for id in lineage:
		lineage[id]["generation"] = 1
		var parents := []
		for key in ["fatherId","motherId"]:
			var parent = lineage[id].get(key)
			if parent != null and lineage.has(parent) and not parents.has(parent): parents.append(parent)
		pending[id] = parents.size()
		if parents.is_empty(): ready.append(id)
		for parent in parents:
			if not children.has(parent): children[parent] = []
			children[parent].append(id)
	var at := 0
	while at < ready.size():
		var parent = ready[at]; at += 1
		for child in children.get(parent,[]):
			lineage[child]["generation"] = maxi(lineage[child]["generation"],lineage[parent]["generation"]+1)
			pending[child] -= 1
			if pending[child] == 0: ready.append(child)


func load_game() -> bool:
	load_issue = null
	var raw = storage.get_item(save_key())
	# Preserve an existing public save when entering the exhibition release for the first time.
	if raw == null and Params.exhibition:
		var legacy = storage.get_item(KEY)
		if legacy is String:
			var data = JSON.parse_string(legacy)
			if data is Dictionary and SaveData.validate(data)=="":
				data["exhibition"] = true
				raw = JSON.stringify(data)
	if raw == null:
		return false
	var err := import_save(raw)
	if err != "":
		load_issue = {"raw": raw, "message": "기존 저장 파일을 읽지 못했어요. 원본을 덮어쓰지 않고 보호하고 있습니다."}
		return false
	return true


func reset() -> void:
	load_issue = null
	storage.remove_item(save_key())
	new_game()


func cat(id) -> Variant:
	if id == null: return null
	return cats[id] if cats.has(id) else hall_cats.get(id)


# ───── 전시(아케이드) 순위 저장소 ─────

## 앞사람 차례를 끝낸다: 게시한 고양이를 순위에 남기고, 나머지 진행은 지우고 새 게임으로
func arcade_finish() -> void:
	load_issue = null
	save()
	storage.remove_item(save_key())
	new_game()


func load_hall() -> Array:
	var raw = storage.get_item(HALL_KEY)
	if raw == null: return []
	var data = JSON.parse_string(str(raw))
	if not data is Dictionary or not data.get("entries") is Array: return []
	var out := []
	for e in data["entries"]:
		if e is Dictionary and e.get("catId") is String and e.get("cat") is Dictionary and str(e["cat"].get("id","")) == e["catId"]:
			out.append(e)
	return out


## 게시판에 앞사람들 고양이를 붙인다 (게임 저장에는 넣지 않고, 매번 순위 저장소에서 다시 붙인다)
## 순위가 비어 있으면(처음 시작·순위 파일 삭제) 마을 주민 지우·하은·아형의 고양이를 1~3위(5·3·2표)로 넣어 둔다
const HALL_SEED := [["지우", 5], ["하은", 3], ["아형", 2]]

func hall_sync() -> void:
	if not arcade: return
	if village_ballot.is_empty(): village_ballot = {"entries": [], "voted": []}
	# 전시 모드 게시판 = 순위 저장소 고양이 + 지금 사람이 올린 고양이. 예전 기본 게시물(이웃 17·12·9표)은 쓰지 않는다
	village_ballot["entries"] = village_ballot["entries"].filter(func(e): return e.get("owner","") == "나" and not e.get("hall",false))
	hall_cats = {}
	var hall := load_hall()
	if hall.is_empty():
		hall = _hall_seed()
		storage.set_item(HALL_KEY, JSON.stringify({"version":1,"entries":hall}))
	var present := {}
	for e in village_ballot["entries"]: present[e["catId"]] = true
	for h in hall:
		var id: String = h["catId"]
		if present.has(id): continue
		if not cats.has(id):
			var c: Dictionary = _normalize_cat(h["cat"].duplicate(true))
			c["fatherId"] = null
			c["motherId"] = null
			hall_cats[id] = c
		var supporters := {}
		var raw_sup = h.get("supporters",{})
		if raw_sup is Dictionary:
			for who in raw_sup: supporters[str(who)] = int(raw_sup[who])
		village_ballot["entries"].append({"catId":id,"votes":maxi(0,int(h.get("votes",0))),"owner":str(h.get("owner","")),"supporters":supporters,"hall":true})
		present[id] = true


func _hall_seed() -> Array:
	var out := []
	for i in HALL_SEED.size():
		var who: String = HALL_SEED[i][0]
		for n in npcs:
			if n["name"] == who and not n["cats"].is_empty() and cats.has(n["cats"][0]):
				var c: Dictionary = cats[n["cats"][0]]
				out.append({"catId":c["id"],"cat":c.duplicate(true),"owner":who,"votes":HALL_SEED[i][1],"supporters":{},"at":now()-HALL_SEED.size()+i})
				break
	return out


func _ballot_for_save() -> Dictionary:
	if village_ballot.is_empty() or not village_ballot.get("entries",[]).any(func(e): return e.get("hall",false)): return village_ballot
	var out := village_ballot.duplicate(true)
	out["entries"] = out.get("entries",[]).filter(func(e): return not e.get("hall",false))
	var hall_ids := {}
	for e in village_ballot["entries"]:
		if e.get("hall",false): hall_ids[e["catId"]] = true
	out["voted"] = out.get("voted",[]).filter(func(id): return not hall_ids.has(id))
	return out


## 게시판 상태를 순위 저장소에 기록: 앞사람 고양이는 표 수만 갱신, 지금 사람이 올린 고양이는 이름과 함께 추가
func _write_hall() -> void:
	if not arcade or village_ballot.is_empty(): return
	var list := load_hall()
	var index := {}
	for i in list.size(): index[list[i]["catId"]] = i
	for e in village_ballot.get("entries",[]):
		var id: String = e["catId"]
		if e.get("hall",false):
			if index.has(id):
				list[index[id]]["votes"] = int(e["votes"])
				list[index[id]]["supporters"] = e.get("supporters",{}).duplicate()
		elif e.get("owner","") == "나" and cats.has(id):
			var rec := {"catId":id,"cat":cats[id].duplicate(true),"owner":player_display_name(),"votes":int(e["votes"]),
				"supporters":e.get("supporters",{}).duplicate(),"at":now()}
			if index.has(id):
				rec["at"] = list[index[id]].get("at",now())
				list[index[id]] = rec
			else:
				index[id] = list.size()
				list.append(rec)
	if list.size() > HALL_MAX:
		list.sort_custom(func(a,b): return float(a.get("at",0)) > float(b.get("at",0)) if int(a.get("votes",0)) == int(b.get("votes",0)) else int(a.get("votes",0)) > int(b.get("votes",0)))
		list = list.slice(0,HALL_MAX)
	# 바뀐 게 없으면 순위 파일을 다시 쓰지 않음 (예전엔 저장할 때마다 덮어씀)
	var out := JSON.stringify({"version":1,"entries":list})
	if out != str(storage.get_item(HALL_KEY)): storage.set_item(HALL_KEY, out)


## 전시 방명록: 게시판 포스트잇을 누르면 남긴다. 게임이 바뀌어도 남는 별도 파일(user://exhibition-guestbook.json)
const GUESTBOOK_KEY := "exhibition-guestbook"
const GUESTBOOK_MAX := 500
const GUESTBOOK_TEXT_MAX := 80

func guestbook_entries() -> Array:
	var raw = storage.get_item(GUESTBOOK_KEY)
	if raw == null: return []
	var data = JSON.parse_string(str(raw))
	if not data is Dictionary or not data.get("entries") is Array: return []
	return data["entries"].filter(func(e): return e is Dictionary and e.get("text") is String and e.get("name") is String)


## 방명록 남기기. 실패하면 이유를 돌려준다 ("" = 성공)
func guestbook_add(text: String) -> String:
	var body := text.strip_edges().replace("\r","").replace("\n"," ")
	if body == "": return "내용을 적어 주세요"
	body = body.left(GUESTBOOK_TEXT_MAX)
	var list := guestbook_entries()
	list.append({"name":player_display_name(),"text":body,"at":now()})
	if list.size() > GUESTBOOK_MAX: list = list.slice(list.size()-GUESTBOOK_MAX)
	if not storage.set_item(GUESTBOOK_KEY, JSON.stringify({"version":1,"entries":list})): return "저장하지 못했어요"
	return ""


func guestbook_clear() -> void:
	storage.remove_item(GUESTBOOK_KEY)


## 운영자용: 순위 저장소 비우기
func hall_clear() -> void:
	storage.remove_item(HALL_KEY)
	hall_sync()
	save()


## 운영자용: 순위 저장소를 날짜 붙은 파일로 복사. 만든 파일의 실제 경로를 돌려준다 ("" = 실패·비어 있음)
func hall_backup() -> String:
	var raw = storage.get_item(HALL_KEY)
	if raw == null: return ""
	var d := Time.get_datetime_dict_from_system()
	var key := "%s-backup-%04d%02d%02d-%02d%02d%02d" % [HALL_KEY, d["year"], d["month"], d["day"], d["hour"], d["minute"], d["second"]]
	if not storage.set_item(key, str(raw)): return ""
	return ProjectSettings.globalize_path("user://%s.json" % key)


func my_cats() -> Array:
	return mine.map(func(id): return cats.get(id)).filter(func(c): return c != null)


func shop_cats() -> Array:
	return shop.map(func(id): return cats.get(id)).filter(func(c): return c != null)


func pen_status() -> Dictionary:
	var levels := Params.pen_levels()
	var cur: Dictionary = levels[mini(pen_level, levels.size()) - 1]
	var nxt = levels[pen_level].duplicate() if pen_level < levels.size() else null
	if nxt != null: nxt["capacity"] += pen_bonus
	var capacity: int = cur["capacity"] + pen_bonus
	return {"level": pen_level, "capacity": capacity, "count": mine.size(), "over": maxi(0, mine.size() - capacity), "next": nxt}


func upgrade_pen(expected_level: int = -1) -> Dictionary:
	if expected_level < 0:
		expected_level = pen_level
	var status := pen_status()
	if expected_level != pen_level:
		return {"ok": false, "msg": "우리 레벨이 바뀌었어요. 다시 확인해 주세요"}
	if status["next"] == null:
		return {"ok": false, "msg": "이미 가장 넓은 우리예요"}
	var cost: int = status["next"]["cost"]
	if coins < cost:
		return {"ok": false, "msg": "냥이 부족해요 (필요 %d냥, 부족 %d냥)" % [cost, cost - int(coins)]}
	coins -= cost
	pen_level += 1
	save()
	var r := pen_status()
	r["ok"] = true
	r["cost"] = cost
	return r


# ───── 도감 ─────
func dex_totals() -> Dictionary:
	var keys := dex.keys()
	return {"found": keys.size(),
		"normal": keys.filter(func(k): return not k.begins_with("special_") and not k.begins_with("costume:")).size(),
		"costumes": keys.filter(func(k): return k.begins_with("costume:")).size(),
		"special": keys.filter(func(k): return k.begins_with("special_")).size(),
		"fantasy": keys.filter(func(k): return k.begins_with("fantasy:")).size()}


func register_dex(c: Dictionary, silent := false) -> int:
	if c.get("costume") != null and not dex.has("costume:"+c["costume"]):
		dex["costume:"+c["costume"]] = {"first":now(),"catId":c["id"]}
	if dex.has(c["catalogId"]):
		return 0
	var before := dex.keys().filter(func(key): return not key.begins_with("costume:")).size()
	dex[c["catalogId"]] = {"first": now(), "catId": c["id"]}
	var reward: int = Params.dex_reward(c["grade"], CatEngine.is_special(c))
	if c.get("fantasy") != null:
		reward += 500
	if (before + 1) % Params.DEX_MILESTONE_EVERY == 0:
		reward += Params.DEX_MILESTONE_REWARD
	if not silent:
		coins += reward
	return 0 if silent else reward


# ───── 수입 ─────
## true면 수입을 단위시간마다 한꺼번에 받음 (데스크톱 화면에서 game_ui가 켬)
static var batch_income := false

static func income_unit_ms() -> float:
	return 60e3 if Params.exhibition else 3600e3

func _income_total(t: float) -> float:
	var total := income_remainder
	for c in my_cats():
		var since: float = c.get("incomeSince", c["birthTime"]) if c.get("incomeSince") != null else float(c["birthTime"])
		var start := maxf(maxf(float(c["birthTime"]), since), last_collect)
		var hours := minf(Params.INCOME_CAP_HOURS, maxf(0.0, (t - start) / 3600e3))
		total += CatEngine.income_per_hour(c) * hours
	return total


static func _whole(total: float) -> int:
	return int(floor(total + 2.220446049250313e-16 * maxf(1.0, total) * 4.0))


## 지금 키우는 고양이 전체가 1시간에 버는 냥 (수입은 매 틱 자동 적립)
func income_per_hour_total() -> float:
	var total := 0.0
	for c in my_cats():
		total += CatEngine.income_per_hour(c)
	return total


func pending_income() -> int:
	return _whole(_income_total(now()))


func collect_income() -> int:
	var t := now()
	var total := _income_total(t)
	var n := _whole(total)
	income_remainder = maxf(0.0, total - n)
	coins += n
	last_collect = t
	save()
	return n


# ───── 시간 / 성격 확정 ─────
func tick() -> Array:
	# 데스크톱: 모든 고양이 수입을 합쳐 단위시간(전시 1분 / 게임 1시간)마다 한 번에. 모바일은 예전처럼 매 틱
	if pending_income()>0 and (not batch_income or now() - last_collect >= income_unit_ms()): collect_income()
	var t := now()
	var done := []
	refresh_shop(t)
	for c in my_cats():
		if Personality.finalize_personality(c, t):
			done.append(c)
	if not done.is_empty():
		save()
	return done


# ───── 개발자 패널 ─────
func dev_reset_breeding() -> void:
	for c in cats.values(): c["lastBreedAt"] = -1e15
	save()


func dev_add_pen(amount: int) -> void:
	pen_bonus += amount
	save()


func dev_set_coins(amount: int) -> void:
	coins = amount
	income_remainder = 0
	save()


## 아기 고양이를 모두 바로 성체로 (성격도 확정)
func dev_grow_all() -> Array:
	var t := now()
	var done := []
	for c in cats.values():
		if Personality.is_baby(c):
			c["birthTime"] = t - Params.growth_ms() - 1
			if Personality.finalize_personality(c, t): done.append(c)
	save()
	return done


func skip_time(ms: float) -> void:
	offset += ms
	save()


func care(id: String, action_id: String) -> Dictionary:
	if not mine.has(id):
		return {"ok": false, "msg": "내 고양이만 돌볼 수 있어요"}
	var c = cat(id)
	var r := Personality.apply_care(c, action_id, now())
	if r["ok"]:
		Wellbeing.daily_care(c, action_id, now())
		save()
	return r


func care_daily(id: String, action_id: String) -> Dictionary:
	if not mine.has(id):
		return {"ok": false, "msg": "내 고양이만 돌볼 수 있어요"}
	var r := Wellbeing.daily_care(cat(id), action_id, now())
	if r["ok"]:
		save()
	return r


func sell(id: String):
	return send_to_sarangbang(id)


func send_to_sarangbang(id: String):
	var c = cat(id)
	if c == null or not mine.has(id):
		return null
	collect_income()
	var price := CatEngine.sell_price(c)
	coins += price
	mine.erase(id)
	c["sarangbangGuest"] = true
	if not shop.has(id): shop.push_front(id)
	save()
	return price


func source_of(id) -> String:
	if mine.has(id):
		return "mine"
	if shop.has(id):
		return "shop"
	for n in npcs:
		if n["cats"].has(id):
			return "npc:" + n["id"]
	return ""


func player_display_name() -> String:
	return player_name if player_name != "" else Params.PLAYER_NAME


static func display_player_name() -> String:
	return current.player_display_name() if current != null else Params.PLAYER_NAME


static func name_error(proposed: String) -> String:
	var value := proposed.strip_edges()
	if value.is_empty() or value.length()>12: return "이름은 1~12자로 입력해 주세요"
	for character in value:
		if "<>&\"'".contains(character) or character.unicode_at(0)<32 or character.unicode_at(0)==127:
			return "이름에 사용할 수 없는 문자가 있어요"
	return ""


func set_player_name(proposed: String) -> String:
	var error := name_error(proposed)
	if error != "": return error
	var previous := player_name
	player_name = proposed.strip_edges()
	if not save():
		player_name = previous
		return save_error
	return ""


func rename_cat(id: String, proposed: String) -> String:
	if not mine.has(id) or cat(id) == null: return "내 고양이만 이름을 지을 수 있어요"
	var name := proposed.strip_edges()
	var error := name_error(name)
	if error != "": return error
	cat(id)["name"] = name
	save()
	return ""


func breed_cost(a: Dictionary, b: Dictionary) -> int:
	var cost := 0
	for c in [a, b]:
		if source_of(c["id"]) == "shop":
			cost += CatEngine.shop_breed_price(c)
	return cost


func check_breed(father, mother, cost_override := -1) -> String:
	var pen := pen_status()
	if pen["over"] > 0:
		return "우리 정원보다 %d마리 많아요. 사랑방에서 보내거나 우리를 확장해 주세요" % pen["over"]
	if pen["count"] >= pen["capacity"]:
		return "우리 정원이 가득 찼어요. 새끼가 지낼 빈자리를 마련한 뒤 교배해 주세요"
	if father == null or mother == null or source_of(father["id"]) == "" or source_of(mother["id"]) == "":
		return "현재 교배할 수 있는 고양이를 골라 주세요"
	var msg := CatEngine.can_breed(father, mother, now())
	if msg != "":
		return msg
	var owned := [father, mother].filter(func(c): return source_of(c["id"]) == "mine").size()
	if owned == 0:
		return "내 고양이가 한 마리는 있어야 해요"
	var shop_count := [father, mother].filter(func(c): return source_of(c["id"]) == "shop").size()
	if shop_count == 2:
		return "사랑방 고양이끼리는 교배할 수 없어요"
	var cost := breed_cost(father,mother) if cost_override<0 else cost_override
	if cost > coins:
		return "냥이 부족해요 (필요 %d냥)" % cost
	return ""


func requires_breed_challenge(father_id: String,mother_id: String) -> bool:
	if tutorial_skip_challenge and (source_of(father_id).begins_with("npc:") or source_of(mother_id).begins_with("npc:")): return false
	return mine.has(father_id) != mine.has(mother_id)


func begin_breed_challenge(father_id: String,mother_id: String,retry := false) -> Dictionary:
	var f = cat(father_id)
	var m = cat(mother_id)
	var fee := breed_cost(f,m) if f != null and m != null else 0
	if retry:
		if _breed_attempt.is_empty() or _breed_attempt["father"]!=father_id or _breed_attempt["mother"]!=mother_id or _breed_attempt["sim"].state!=BreedChallengeSim.State.FAILED: return {"error":"재시도할 교배가 없어요"}
		fee = ceili(fee/2.0)
	var error := check_breed(f,m,fee)
	if error != "": return {"error":error}
	cancel_breed_challenge()
	if not requires_breed_challenge(father_id,mother_id): return {"error":"내 고양이끼리는 바로 교배할 수 있어요"}
	var own: Dictionary = f if mine.has(father_id) else m
	var other: Dictionary = m if mine.has(father_id) else f
	var attempt_id := _uid()
	_breed_attempt = {"id":attempt_id,"father":father_id,"mother":mother_id,"own":own["id"],"target":other["id"],
		"sim":BreedChallengeSim.new(own["grade"],other["grade"],attempt_id),"paid":true,"fee":fee}
	coins -= fee
	if fee>0: save()
	return _breed_attempt.duplicate()


func breed_challenge_passed(father_id: String,mother_id: String) -> bool:
	return not _breed_attempt.is_empty() and _breed_attempt["father"]==father_id and _breed_attempt["mother"]==mother_id and _breed_attempt["sim"].state==BreedChallengeSim.State.SUCCESS


func cancel_breed_challenge() -> void:
	if not _breed_attempt.is_empty(): _breed_attempt["sim"].cancel()
	_breed_attempt = {}


## 교배: 새끼는 신청자가 데려가며, 소속에 관계없이 두 부모에게 같은 대기시간 적용.
func do_breed(father_id: String, mother_id: String) -> Dictionary:
	var f = cat(father_id)
	var m = cat(mother_id)
	var prepaid: bool = breed_challenge_passed(father_id,mother_id) and _breed_attempt.get("paid",false)
	var err := check_breed(f,m,0 if prepaid else -1)
	if err != "":
		cancel_breed_challenge()
		return {"error": err}
	if requires_breed_challenge(father_id,mother_id) and not breed_challenge_passed(father_id,mother_id):
		return {"error":"상대 고양이와의 미니게임을 먼저 성공해 주세요"}
	cancel_breed_challenge()
	var cost := 0 if prepaid else breed_cost(f,m)
	var kitten := CatEngine.breed(f, m, "k-" + _uid(), now())
	if tutorial_next != "":
		kitten = _tutorial_kitten(f, m, kitten)
	add_cat(kitten)
	coins -= cost
	var t := now()
	for p in [f, m]:
		p["lastBreedAt"] = t
	mine.append(kitten["id"])
	var reward := register_dex(kitten)
	refill_shop()
	save()
	return {"kitten": kitten, "cost": cost, "reward": reward, "father": f, "mother": m}


## 튜토리얼 연출: 실제 유전 규칙 안에서 원하는 결과가 나올 때까지 다시 뽑고, 끝내 안 나오면 모습만 맞춰 줌
func _tutorial_kitten(f: Dictionary, m: Dictionary, kitten: Dictionary) -> Dictionary:
	var want := tutorial_next
	tutorial_next = ""
	tutorial_skip_challenge = false
	if want.begins_with("grade:"):
		# 등급 고정(첫 아기 언커먼 등): 유전 규칙 안에서 그 등급이 나올 때까지 다시 뽑고, 끝내 없으면 가장 가까운 등급
		var goal := int(want.get_slice(":", 1))
		var best := kitten
		best["special"] = null
		best["costume"] = null
		CatEngine.finalize_cat(best)
		for attempt in 96:
			if int(best["grade"]) == goal: break
			var k := CatEngine.breed(f, m, "tut-%d-%s" % [attempt, _uid()], now())
			k["special"] = null
			k["costume"] = null
			CatEngine.finalize_cat(k)
			if absi(int(k["grade"]) - goal) < absi(int(best["grade"]) - goal):
				best = k
		# 부모 조합으로는 그 등급이 안 나올 때(예: 시작 검은 고양이 BBDD): 다른 튜토리얼 연출처럼 모습만 맞춰 줌
		var tweaks := [{"D": ["d", "d"]}, {"B": ["b", "b"]}, {"D": ["d", "d"], "B": ["b", "b"]}, {"S": ["S", "s"]}]
		for tw in tweaks:
			if int(best["grade"]) == goal: break
			var k: Dictionary = best.duplicate(true)
			for locus in tw: k["genome"][locus] = tw[locus]
			CatEngine.finalize_cat(k)
			if int(k["grade"]) == goal:
				best = k
		return best
	if want == "plain":
		kitten["special"] = null
		kitten["costume"] = null
		return CatEngine.finalize_cat(kitten)
	for attempt in 64:
		var k := CatEngine.breed(f, m, "tut-%d-%s" % [attempt, _uid()], now())
		k["special"] = null
		k["costume"] = null
		CatEngine.finalize_cat(k)
		if (want.begins_with("calico:") and k["catalogId"] == want) or k["ph"]["id"] == want.trim_prefix("phenotype:") or k["catalogId"] == want:
			return k
	if want.begins_with("calico:"):
		kitten["sex"] = "F"
		kitten["genome"]["O"] = ["O","o"]
		kitten["genome"]["C"] = ["C","C"]
		kitten["calicoPattern"] = int(want.get_slice(":",1))
	kitten["special"] = null
	kitten["costume"] = null
	return CatEngine.finalize_cat(kitten)


## 전시 튜토리얼 첫 사랑방 교배: 엄마가 될 손님을 늘 커먼 성묘 암컷으로 (미니게임 난이도가 관람객마다 같게).
## 사랑방에 이미 있으면 그 손님, 없으면 손님 한 마리를 초콜릿(커먼) 암컷으로 바꾼다. 손님 id를 돌려준다
func seed_tutorial_guest(father: Dictionary) -> String:
	var pick := ""
	for cid in shop:
		var c = cat(cid)
		if c == null or c["sex"] != "F" or int(c["grade"]) != 0 or c.get("special") != null or c.get("costume") != null: continue
		if c.get("personality") != null and check_breed(father, c) == "": return cid
		if pick == "": pick = cid
	if pick == "":
		for cid in shop:
			if cat(cid) != null and (pick == "" or cat(cid)["sex"] == "F"): pick = cid
			if pick != "" and cat(pick)["sex"] == "F": break
	if pick == "": return ""
	var c: Dictionary = cat(pick)
	c["sex"] = "F"
	if int(c.get("grade", -1)) != 0 or c.get("special") != null or c.get("costume") != null:
		c["genome"] = Genetics.normalize(Genetics.parse_genotype("bbDDss"), "F")
	c["special"] = null
	c["costume"] = null
	c["lastBreedAt"] = -1e15   # 바로 교배할 수 있게 (오래전에 한 것으로)
	c["birthTime"] = now() - 2 * Params.growth_ms()
	CatEngine.finalize_cat(c)
	Personality.finalize_personality(c, now())
	return pick


## 전시 튜토리얼: 풍차 옆 3번 집 이웃(n3 하은)의 첫 고양이를 삼색(레어) 암컷으로 — 할머니 추천 → 이웃 방문 장면용
func seed_tutorial_neighbor() -> String:
	for n in npcs:
		if n["id"] != "n3": continue
		var c = cat(n["cats"][1])
		c["sex"] = "F"
		c["genome"] = Genetics.normalize(Genetics.parse_genotype("BbDdss"), "F")
		c["genome"]["O"] = ["O","o"]
		c["calicoPattern"] = 0
		c["birthTime"] = now() - 2 * Params.growth_ms()
		CatEngine.finalize_cat(c)
		return c["id"]
	return ""


func save_key() -> String:
	return KEY+"-exhibition" if Params.exhibition else KEY
