extends "res://tests/test_case.gd"
## 웹 tests/game, pen, income, litter, navigation, behavior, guidance, preferences, controls 테스트 이식.

var mem: GameState.MemoryStorage
var g: GameState
var time := 2000000000000.0


func _fresh() -> GameState:
	mem = GameState.MemoryStorage.new()
	g = GameState.new(mem)
	g.clock = func() -> float: return time
	g.new_game()
	return g


func _rate() -> float:
	var r := 0.0
	for id in g.mine:
		r += CatEngine.income_per_hour(g.cats[id])
	return r


func _state_without_save_time() -> String:
	return g.export_save().get_slice("\"savedAt\"", 0)


# ───── game.test.js ─────
func test_new_cats_do_not_repeat_existing_names() -> void:
	_fresh()
	var names := {}
	for i in 20:
		var c := g.make_founder("name-check")
		check(not names.has(c["name"]), "새 고양이 이름이 기존 고양이와 겹치지 않음: " + c["name"])
		names[c["name"]] = true
	check_eq(CatEngine.unique_name("모찌", {"모찌": true}, "s1"), CatEngine.unique_name("모찌", {"모찌": true}, "s1"))
	var all := {}
	for n in CatEngine.NAMES: all[n] = true
	check_eq(CatEngine.unique_name("모찌", all, "s1"), "모찌 2")   # 이름 리스트를 다 쓰면 숫자


func test_save_round_trip() -> void:
	_fresh()
	var before := g.export_save()
	var ids := g.mine.duplicate()
	g.coins = 0
	check_eq(g.import_save(before), "")
	check_eq(g.mine, ids)
	check(g.coins > 0, "재화 복원")
	check(g.load_game(), "load")


func test_newborn_name_validation_and_persistence() -> void:
	_fresh()
	var id: String = g.mine[0]
	check_eq(g.rename_cat(id,"  보리  "),"")
	check_eq(g.cat(id)["name"],"보리")
	check(g.load_game(),"renamed save loads")
	check_eq(g.cat(id)["name"],"보리")
	for invalid in ["", "   ", "1234567890123", "<고양이>", "냥\n냥"]:
		check(g.rename_cat(id,invalid)!="","invalid name rejected")
	check_eq(g.cat(id)["name"],"보리")
	check(g.rename_cat(g.shop[0],"남의 고양이")!="","shop identity protected")
	check_eq(g.rename_cat(id,"MAX 고양이"),"")


func test_player_name_save_migration_and_failed_write() -> void:
	_fresh()
	check_eq(g.player_name,"")
	check_eq(g.set_player_name("  별이  "),"")
	check(g.load_game(),"profile save loads")
	check_eq(g.player_name,"별이")
	check_eq(g.player_display_name(),"별이")
	var before := g.export_save()
	check(g.set_player_name("<script>")!="","unsafe player name rejected")
	check_eq(g.export_save(),before)
	mem.fail_writes = true
	check(g.set_player_name("다른 이름")!="","failed save reported")
	check_eq(g.player_name,"별이")
	mem.fail_writes = false
	var old: Dictionary = g.snapshot().duplicate(true)
	old.erase("playerName")
	var owned := g.mine.duplicate()
	check_eq(g.import_save(JSON.stringify(old)),"")
	check_eq(g.player_name,"")
	check_eq(g.mine,owned)
	old["playerName"] = 123
	check(g.import_save(JSON.stringify(old))!="","malformed player name rejected")


func test_neighbor_name_update_preserves_cats() -> void:
	_fresh()
	check_eq(g.npcs.slice(0,4).map(func(n): return n["name"]),["지우","지혜","하은","아형"])
	var original_cats: Array = g.npcs.map(func(n): return n["cats"].duplicate())
	var legacy: Dictionary = g.snapshot().duplicate(true)
	for i in 4: legacy["npcs"][i]["name"] = ["밤토리","하늘이","복순이","달고나"][i]
	check_eq(g.import_save(JSON.stringify(legacy)),"")
	check_eq(g.npcs.slice(0,4).map(func(n): return n["name"]),["지우","지혜","하은","아형"])
	check_eq(g.npcs.map(func(n): return n["cats"]),original_cats)


func test_shop_guarantees_three_actual_designs() -> void:
	_fresh()
	var owned := g.mine.duplicate()
	var before_coins := g.coins
	for id in g.shop:
		var c: Dictionary = g.cat(id)
		c["genome"] = Genetics.normalize(Genetics.parse_genotype("BBDDss"),c["sex"])
		c["genome"]["O"] = ["o"] if c["sex"]=="M" else ["o","o"]
		CatEngine.finalize_cat(c)
	var first: String = g.shop[0]
	check_eq(g.import_save(g.export_save()),"")
	var designs := {}
	for c in g.shop_cats(): designs[GameState.shop_design_key(c)] = true
	check(designs.size()>=3,"Three coat designs in the actual list, including old saves")
	check_eq(g.shop.size(),Params.SHOP_SIZE*2)
	check(g.shop.has(first),"First existing representative is preserved")
	check_eq(g.mine,owned)
	check_eq(g.coins,before_coins)


func test_invalid_import_is_atomic() -> void:
	_fresh()
	var coins := g.coins
	var ids := g.mine.duplicate()
	var data = JSON.parse_string(g.export_save())
	data["coins"] = 9999
	data["mine"].append("missing")
	check(g.import_save(JSON.stringify(data)) != "", "거부")
	check_eq(g.coins, coins)
	check_eq(g.mine, ids)


func test_empty_household_valid() -> void:
	_fresh()
	for id in g.mine.duplicate():
		g.sell(id)
	check(g.load_game(), "빈 우리도 유효")
	check_eq(g.mine.size(), 0)


func test_new_game_resets_time() -> void:
	_fresh()
	g.skip_time(86400e3)
	g.new_game()
	check_eq(g.offset, 0.0)


func test_sent_cat_becomes_external_partner() -> void:
	_fresh()
	var f = g.cats[g.mine[0]]
	var m = g.cats[g.mine[1]]
	g.sell(f["id"])
	check_eq(g.source_of(f["id"]),"shop","sent cat is an external partner")
	check_eq(g.check_breed(f,m),"","can request breeding from sarangbang")
	check(g.check_breed(null, m) != "", "없는 고양이")


func test_care_rejects_invalid() -> void:
	_fresh()
	check_eq(g.care(g.shop[0], "feed")["ok"], false)
	check_eq(Personality.apply_care(null, "feed", g.now())["ok"], false)
	check_eq(Personality.apply_care(g.cats[g.mine[0]], "bad", g.now())["ok"], false)


func test_daily_care_cooldown() -> void:
	_fresh()
	var c = g.cats[g.mine[0]]
	var p = c["personality"]
	var t := g.now()
	check_eq(Wellbeing.daily_care(c, "clean", t)["ok"], true)
	check_eq(Wellbeing.comfort(c, t).filter(func(x): return x["id"] == "clean")[0]["value"], 100)
	check_eq(Wellbeing.daily_care(c, "clean", t + 1)["ok"], false)
	check_eq(Wellbeing.daily_care(c, "clean", t + 60e3)["ok"], true)
	check_eq(c["personality"], p)


func test_personality_odds_finite() -> void:
	var c := {"birthTime": 0.0, "care": {"scores": [10000, 10000, 10000, 10000, 10000, 10000, 10000, 10000], "last": {}, "log": []}}
	var odds := Personality.personality_odds(c)
	var total := 0.0
	for o in odds:
		check(is_finite(o), "유한")
		total += o
	check_near(total, 1.0, 1e-10, "합 1")


func test_storage_failure_observable() -> void:
	_fresh()
	mem.fail_writes = true
	check_eq(g.save(), false)
	mem.fail_writes = false


func test_shop_refresh() -> void:
	_fresh()
	var previous := g.shop.duplicate()
	var deadline := g.shop_refresh_at
	check_eq(g.refresh_shop(deadline - 1), false)
	check_eq(g.refresh_shop(deadline), true)
	check_eq(g.shop.size(), Params.SHOP_SIZE * 2)   # 수컷·암컷 각각 SHOP_SIZE 마리
	for id in g.shop:
		check(not previous.has(id), "새 입고")
	for id in previous:
		check(g.cats.has(id), "기록 보존")
	check_eq(g.refresh_shop(deadline + 1), false)
	var f = g.cats[g.mine[0]]
	for id in previous:
		if g.cats[id]["sex"] == "F":
			check(g.check_breed(f, g.cats[id]) != "", "이전 재고는 부모 불가")
			break


func test_legacy_shop_deadline() -> void:
	_fresh()
	var data = JSON.parse_string(g.export_save())
	data.erase("shopRefreshAt")
	g.import_save(JSON.stringify(data))
	check(g.shop_refresh_at > g.now(), "기본 마감 설정")


func test_unsafe_names_rejected() -> void:
	_fresh()
	var data = JSON.parse_string(g.export_save())
	data["cats"][data["mine"][0]]["name"] = "<img onerror=alert(1)>"
	check(g.import_save(JSON.stringify(data)) != "", "이름 거부")
	data["cats"][data["mine"][0]]["name"] = "모찌"
	data["cats"][data["mine"][0]]["fatherId"] = "__proto__"
	check(g.import_save(JSON.stringify(data)) != "", "조상 거부")


func test_corrupt_save_preserved() -> void:
	_fresh()
	var valid := g.export_save()
	for invalid in ["", "{broken", JSON.stringify({"version": 99})]:
		mem.data[GameState.KEY] = invalid
		check_eq(g.load_game(), false)
		check_eq(g.load_issue["raw"], invalid)
		check_eq(g.save(), false)
		check_eq(mem.data[GameState.KEY], invalid)
		check(g.import_save("{invalid") != "", "깨진 JSON")
		check_eq(g.save(), false)
		g.import_save(valid)
		check_eq(g.load_issue, null)
		check(g.load_game(), "복구 후 로드")


# ───── pen.test.js ─────
func test_pen_start() -> void:
	_fresh()
	check_eq(g.coins,999.0,"public starting balance")
	g.coins = 200
	check_eq(g.pen_status()["capacity"], 6)
	check_eq(g.pen_status()["count"], 4)
	for i in range(1, Params.PEN_LEVELS.size()):
		check(Params.PEN_LEVELS[i]["capacity"] - Params.PEN_LEVELS[i - 1]["capacity"] in [1, 2], "증가폭")
	check_eq(g.pen_status()["next"]["cost"], 240)
	check_eq(g.upgrade_pen()["ok"], false)
	check_eq(g.coins, 200.0)


func test_pen_upgrade_once() -> void:
	_fresh()
	g.coins = 1000
	check_eq(g.upgrade_pen(1)["ok"], true)
	check_eq(g.coins, 760.0)
	check_eq(g.pen_status()["capacity"], 7)
	check_eq(g.upgrade_pen(1)["ok"], false)
	var raw := g.export_save()
	g.pen_level = 1
	g.import_save(raw)
	check_eq(g.pen_level, 2)
	g.pen_level = Params.PEN_LEVELS.size()
	var before := g.coins
	check_eq(g.upgrade_pen()["ok"], false)
	check_eq(g.coins, before)


func _overfull_raw() -> Dictionary:
	var raw = JSON.parse_string(g.export_save())
	for npc in raw["npcs"]:
		raw["mine"].append(npc["cats"].pop_front())
	return raw


func test_pen_legacy_migration() -> void:
	_fresh()
	var raw := _overfull_raw()
	raw.erase("penLevel")
	g.import_save(JSON.stringify(raw))
	check_eq(g.pen_level, 1)
	check_eq(g.mine.size(), 9)
	check_eq(g.pen_status()["over"], 3)
	for level in [-1, 0, 1.5, 99, "2"]:
		var invalid: Dictionary = raw.duplicate(true)
		invalid["penLevel"] = level
		check(g.import_save(JSON.stringify(invalid)) != "", "레벨 거부 %s" % str(level))
		check_eq(g.mine.size(), 9)


func test_full_pen_blocks_birth() -> void:
	_fresh()
	var father: String = g.mine[0]
	var mother: String = g.mine[1]
	g.coins = 9999
	for i in 2:
		g.skip_time(86400e3)
		check(g.do_breed(father, mother).has("kitten"), "교배 %d" % i)
	check_eq(g.mine.size(), 6)
	g.skip_time(86400e3)
	var before := _state_without_save_time()
	check(str(g.do_breed(father, mother).get("error", "")).contains("정원"), "정원 오류")
	check_eq(_state_without_save_time(), before)
	check(g.sell(g.mine[-1]) > 0, "보내기")
	check(g.do_breed(father, mother).has("kitten"), "빈자리 후 교배")
	g.skip_time(86400e3)
	check_eq(g.upgrade_pen()["ok"], true)
	check(g.do_breed(father, mother).has("kitten"), "확장 후 교배")
	check_eq(g.mine.size(), 7)


func test_overcapacity_blocks_until_space() -> void:
	_fresh()
	g.import_save(JSON.stringify(_overfull_raw()))
	var father: String = g.mine[0]
	var mother: String = g.mine[1]
	check_eq(g.mine.size(), 9)
	var before := _state_without_save_time()
	check(str(g.do_breed(father, mother).get("error", "")).contains("정원"), "초과 차단")
	check_eq(_state_without_save_time(), before)
	while g.mine.size() > 6:
		g.sell(g.mine[-1])
	check(str(g.do_breed(father, mother).get("error", "")).contains("정원"), "가득 참")
	g.sell(g.mine[-1])
	check(g.do_breed(father, mother).has("kitten"), "자리 생김")
	check_eq(g.mine.size(), 6)


# ───── income.test.js ─────
func test_income_fraction_kept() -> void:
	_fresh()
	var rate := _rate()
	var start := g.coins
	for i in 10:
		time += 360000
		g.collect_income()
	check_near(g.coins - start, rate, 1e-9, "합계")
	check(g.income_remainder < 1e-10, "나머지 0")
	check_eq(g.collect_income(), 0)


func test_income_carry_saved() -> void:
	_fresh()
	time += 123456
	g.collect_income()
	var carry := g.income_remainder
	check(carry > 0 and carry < 1, "나머지")
	var snap := g.export_save()
	g.income_remainder = 0
	g.import_save(snap)
	check_near(g.income_remainder, carry, 1e-12, "복원")
	var legacy = JSON.parse_string(snap)
	legacy.erase("incomeRemainder")
	g.import_save(JSON.stringify(legacy))
	check_eq(g.income_remainder, 0.0)
	legacy["incomeRemainder"] = 1
	check(g.import_save(JSON.stringify(legacy)) != "", "1 이상 거부")


func test_income_cap() -> void:
	_fresh()
	var rate := _rate()
	time += 72 * 3600e3
	check_eq(g.pending_income(), int(rate * 24))
	check_eq(g.collect_income(), int(rate * 24))


func test_sell_settles_income() -> void:
	_fresh()
	var rate := _rate()
	var id: String = g.mine[0]
	var price := CatEngine.sell_price(g.cats[id])
	var start := g.coins
	time += 123456
	g.sell(id)
	check_near(g.coins - start - price + g.income_remainder, rate * 123456 / 3600e3, 1e-9, "정산")


# ───── litter.test.js ─────
func test_litter_boundaries() -> void:
	var c := {"id": "a", "seed": "a", "birthTime": 0.0}
	var L := Wellbeing.LITTER_INTERVAL_MS
	check_eq(Wellbeing.litter_state([c], L - 1)["total"], 0)
	check_eq(Wellbeing.litter_state([c], L)["total"], 1)
	check_eq(Wellbeing.litter_state([c], L * 2)["total"], 2)
	check_eq(Wellbeing.litter_state([c], L * 1000)["total"], 3)
	check_eq(Wellbeing.litter_state([c], -1)["total"], 0)


func test_litter_clean_one_cat() -> void:
	var a := {"id": "a", "seed": "a", "birthTime": 0.0}
	var b := {"id": "b", "seed": "b", "birthTime": 0.0}
	var t := Wellbeing.LITTER_INTERVAL_MS * 3
	check_eq(Wellbeing.litter_state([a, b], t)["total"], 6)
	check_eq(Wellbeing.daily_care(a, "clean", t)["ok"], true)
	var restored = JSON.parse_string(JSON.stringify([a, b]))
	check_eq(Wellbeing.litter_state(restored, t)["total"], 3)
	for item in Wellbeing.litter_state(restored, t)["items"]:
		check_eq(item["catId"], "b")
	check_eq(Wellbeing.litter_state(restored, t + Wellbeing.LITTER_INTERVAL_MS)["total"], 4)


func test_litter_bounded() -> void:
	var many := []
	for i in 500:
		many.append({"id": "c%d" % i, "seed": "seed%d" % i, "birthTime": 0.0})
	var state := Wellbeing.litter_state(many, Wellbeing.LITTER_INTERVAL_MS * 3)
	check_eq(state["total"], 1500)
	check_eq(state["items"].size(), 12)
	check_eq(Wellbeing.litter_state([], 0)["total"], 0)


# ───── navigation.test.js ─────
const NB := {"minX": -10.0, "maxX": 10.0, "minZ": -10.0, "maxZ": 10.0}


func test_location_menus() -> void:
	var zones := [{"id": "shop", "x": 0.0, "z": 0.0, "r": 2.0}, {"id": "npc:n1", "x": 8.0, "z": 0.0, "r": 2.0}]
	check_eq(Locations.can_open_at("home", Vector2(50, 50), zones), true)
	check_eq(Locations.can_open_at("shop", Vector2(5, 5), zones), false)
	check_eq(Locations.can_open_at("shop", Vector2(1, 1), zones), true)
	check_eq(Locations.can_open_at("npc", Vector2(8, 0), zones), true)
	check_eq(Locations.can_open_at("breed", Vector2(0, 0), zones), false)
	check_eq(Locations.nearby_zones(Vector2(0, 0), zones).size(), 1)


func _path_ok(start: Vector2, path: Array, walls: Array) -> bool:
	var prev := start
	for p in path:
		if not Navigation.segment_clear(prev, p, walls):
			return false
		prev = p
	return true


func test_navigation_around_walls() -> void:
	var start := Vector2(-7, 0)
	var end := Vector2(7, 0)
	var walls := [[-1.0, 1.0, -5.0, 5.0]]
	check_eq(Navigation.segment_clear(start, end, walls), false)
	var path := Navigation.find_path(start, end, walls, NB)
	check(path.size() >= 3, "우회 경로")
	check(_path_ok(start, path, walls), "선분 여유")
	check_eq(path[-1], end)


func test_navigation_thin_fence_and_enclosed() -> void:
	var start := Vector2(-5, 0)
	var end := Vector2(5, 0)
	check_eq(Navigation.segment_clear(start, end, [[0.0, .1, -10.0, 10.0]]), false)
	check_eq(Navigation.find_path(start, end, [[0.0, .1, -10.0, 10.0]], NB), [])
	check_eq(Navigation.find_path(start, Vector2(30, 0), [], NB), [])
	check_eq(Navigation.find_path(start, Vector2(0, 0), [[-1.0, 1.0, -1.0, 1.0]], NB), [])


func test_navigation_gate() -> void:
	var walls := [[-5.0, 5.0, -5.1, -4.9], [-5.1, -4.9, -5.0, 5.0], [4.9, 5.1, -5.0, 5.0], [-5.0, -.9, 4.9, 5.1], [.9, 5.0, 4.9, 5.1]]
	var path := Navigation.find_path(Vector2.ZERO, Vector2(0, 9), walls, NB)
	check(path.size() > 0, "문 통과")
	check(_path_ok(Vector2.ZERO, path, walls), "울타리 관통 없음")


# ───── behavior.test.js ─────
const PEN := {"minX": -4.0, "maxX": 4.0, "minZ": -3.0, "maxZ": 3.0}


func test_behavior_bounds() -> void:
	var rng := Rng.new("behavior-bounds")
	var rnd := func() -> float: return rng.next()
	for p in [null, 0, 1, 2, 3, 4, 5, 6, 7]:
		for i in 300:
			var plan := Behavior.choose_activity(p, Vector2.ZERO, [{"id": "x", "pos": Vector2(3, 2)}], PEN, rnd)
			check(is_finite(plan["duration"]) and plan["duration"] > 0, "기간")
			if plan.has("target"):
				var t: Vector2 = plan["target"]
				check(t.x >= -4 and t.x <= 4 and t.y >= -3 and t.y <= 3, "우리 안")


func test_behavior_shy_corner() -> void:
	var plan := Behavior.choose_activity(1, Vector2.ZERO, [{"id": "x", "pos": Vector2(3, 2)}], PEN, func(): return .1)
	check_eq(plan["kind"], "hide")
	check_eq(plan["target"], Vector2(-4, -3))


func test_behavior_affectionate() -> void:
	var plan := Behavior.choose_activity(2, Vector2.ZERO, [{"id": "f", "pos": Vector2(2, 0)}], PEN, func(): return .1)
	check_eq(plan["kind"], "rub")
	check_near(plan["target"].distance_to(Vector2(2, 0)), .8, 1e-6, "0.8 거리")
	var vertical := Behavior.choose_activity(2, Vector2.ZERO, [{"id": "f", "pos": Vector2(0, .2)}], PEN, func(): return .1)
	check_near(vertical["target"].x, 0, 1e-6, "x")
	check_near(vertical["target"].y, -.6, 1e-6, "z")


func test_behavior_nap_alert() -> void:
	check_eq(Behavior.choose_activity(5, Vector2.ZERO, [], PEN, func(): return .9)["kind"], "nap")
	check_eq(Behavior.choose_activity(7, Vector2.ZERO, [{"id": "f", "pos": Vector2(.5, 0)}], PEN, func(): return .1)["kind"], "alert")


func test_behavior_social_alone() -> void:
	for p in [2, 6]:
		check_eq(Behavior.choose_activity(p, Vector2.ZERO, [], PEN, func(): return .1)["kind"], "roam")
		var together := Behavior.choose_activity(p, Vector2.ZERO, [{"id": "f", "pos": Vector2.ZERO}], PEN, func(): return .1)
		check(is_finite(together["target"].x) and is_finite(together["target"].y), "겹침 처리")


func test_behavior_shelter() -> void:
	var shelters := [{"id": "near", "pos": Vector2(3, 2)}, {"id": "far", "pos": Vector2(-3, -2)}]
	var plan := Behavior.choose_activity(1, Vector2.ZERO, [{"id": "x", "pos": Vector2(3, 2)}], PEN, func(): return .9, shelters)
	check_eq(plan["kind"], "shelter")
	check_eq(plan["shelterId"], "far")
	check_eq(plan["target"], Vector2(-3, -2))
	check_eq(shelters[0]["id"], "near")
	check_eq(Behavior.choose_activity(1, Vector2.ZERO, [], PEN, func(): return .9, [])["kind"], "hide")


func test_behavior_social_target() -> void:
	check_eq(Behavior.choose_activity(2, Vector2.ZERO, [{"id": "friend", "pos": Vector2(2, 0)}], PEN, func(): return .1)["partnerId"], "friend")
	check(Behavior.social_target(Vector2.ZERO, Vector2(2, 0), PEN).is_equal_approx(Vector2(1.2, 0)), "추적 지점")
	check(Behavior.social_target(Vector2(10, 3), Vector2(4, 3), PEN).is_equal_approx(Vector2(4, 3)), "울타리에서 멈춤")
	for a in ["nap", "hide", "shelter", "care", "rub", "pounce", "greet"]:
		check_eq(Behavior.can_receive_greeting(a), false)
	check_eq(Behavior.can_receive_greeting("roam"), true)


# ───── guidance.test.js ─────
func _step(o: Dictionary) -> Dictionary:
	var base := {"pen": {"count": 4, "capacity": 6, "over": 0, "next": {"capacity": 7, "cost": 240}}, "coins": 200, "pending": 0, "babyId": null, "ready": true}
	base.merge(o, true)
	return Locations.next_step(base["pen"], base["coins"], base["pending"], base["babyId"], base["ready"])


func test_guidance_overcrowding() -> void:
	var full := {"pen": {"count": 7, "capacity": 6, "over": 1, "next": {"capacity": 7, "cost": 240}}, "babyId": "baby"}
	check_eq(_step(full).get("zone"), "shop")
	var rich := full.duplicate(true)
	rich["coins"] = 300
	check_eq(_step(rich)["act"], "upgradepen")
	var maxed := full.duplicate(true)
	maxed["pen"]["next"] = null
	check_eq(_step(maxed).get("zone"), "shop")
	check_eq(_step({"pen": {"count": 19, "capacity": 19, "over": 0, "next": null}}).get("zone"), "shop")


func test_guidance_order() -> void:
	check_eq(_step({"coins": 240})["act"], "upgradepen")
	check_eq(_step({"pending": 40})["act"], "income")
	check_eq(_step({"babyId": "first"})["id"], "first")
	check_eq(_step({}).get("zone"), "breed")
	check_eq(_step({"ready": false, "pending": 10})["act"], "income")
	check_eq(_step({"ready": false}).get("zone"), "npc:n1")
	check_eq(_step({"pen": {"count": 0, "capacity": 6, "over": 0, "next": {"capacity": 7, "cost": 240}}})["act"], "backup")


func test_map_names() -> void:
	for p in [Vector2(-36, -26), Vector2(36, 22)]:
		var m := Locations.map_point(p)
		check(m.x > 0 and m.x < 600 and m.y > 0 and m.y < 370, "지도 안")
	check_eq(Locations.destination_name("npc:n2", [{"id": "n2", "name": "하늘이", "icon": "☁️"}]), "☁️ 하늘이의 집")
	check(Locations.destination_name("shop", []).contains("사랑방"), "사랑방")
	check_eq(Locations.destination_name("unknown", []), "마을")


# ───── preferences / controls ─────
func test_volume_preferences() -> void:
	var store := GameState.MemoryStorage.new()
	store.data[GameState.KEY] = "original game"
	check_eq(Preferences.load_audio(store), Preferences.DEFAULT_AUDIO)
	check_eq(Preferences.save_audio(store, {"music": 0, "effects": .27}), true)
	check_eq(Preferences.load_audio(store), {"music": 0.0, "effects": .27})
	check_eq(store.data[GameState.KEY], "original game")
	for music in [NAN, INF, -1, 1.1, "0", null]:
		check_eq(Preferences.audio_preferences({"music": music})["music"], Preferences.DEFAULT_AUDIO["music"])
	store.data[Preferences.AUDIO_KEY] = "{broken"
	check_eq(Preferences.load_audio(store), Preferences.DEFAULT_AUDIO)
	store.fail_writes = true
	check_eq(Preferences.save_audio(store, {"music": .2, "effects": .4}), false)


func test_touch_stick() -> void:
	check_eq(Preferences.stick_vector(2, 2), {"x": 0.0, "y": 0.0, "knobX": 0.0, "knobY": 0.0})
	var v := Preferences.stick_vector(100, -100)
	check_near(sqrt(v["x"] * v["x"] + v["y"] * v["y"]), 1, 1e-12, "최대 1")
	check_near(Vector2(v["knobX"], v["knobY"]).length(), 42, 1e-9, "손잡이 반지름")
	check(Preferences.stick_vector(20, 0)["x"] > 0 and Preferences.stick_vector(20, 0)["x"] < 1, "중간 세기")


# ───── 유전 규칙과 게임 연결 ─────
func test_costume_only_same_grade() -> void:
	var f := CatEngine.create_founder("f", {"sex": "M", "specialChance": 0.0})
	var m := CatEngine.create_founder("m", {"sex": "F", "specialChance": 0.0})
	f["genome"] = Genetics.parse_genotype("BBDDss")   # 언커먼 블랙
	m["genome"] = Genetics.parse_genotype("bbddss")   # 에픽 라일락
	CatEngine.finalize_cat(f)
	CatEngine.finalize_cat(m)
	var any := false
	for i in 2000:
		if CatEngine.breed(f, m, "x%d" % i)["costume"] != null:
			any = true
	check(not any, "등급이 다르면 의상 없음")


func test_costume_same_grade_rate() -> void:
	var f := CatEngine.create_founder("f", {"sex": "M", "specialChance": 0.0})
	var m := CatEngine.create_founder("m", {"sex": "F", "specialChance": 0.0})
	f["genome"] = Genetics.parse_genotype("bbddss")
	m["genome"] = Genetics.parse_genotype("bbddss")
	CatEngine.finalize_cat(f)
	CatEngine.finalize_cat(m)
	var n := 0
	for i in 4000:
		if CatEngine.breed(f, m, "y%d" % i)["costume"] != null:
			n += 1
	check_near(n / 4000.0, 0.04 + 0.96 * 0.27, 0.025, "언커먼 일반맵: 외계냥 4%는 언제나 선글라스 + 나머지 20%+7%, 산타 3%는 없음")


func test_founders_follow_genetics() -> void:
	for i in 200:
		var c := CatEngine.create_founder("seed%d" % i)
		check(c["ph"]["id"] in Genetics.PHENOTYPE_ORDER, "8종 중 하나")
		check(c["grade"] >= 0 and c["grade"] < 5, "5등급")
func test_village_ballot_unlimited_votes_and_save_roundtrip() -> void:
	var state := _fresh()
	state.village_ballot = VillageBallot.seed_entries(state.npcs)
	var id: String = state.mine[0]
	var coins := state.coins
	check(VillageBallot.post(state.village_ballot,id,state.mine),"내 고양이를 등록")
	check(not VillageBallot.post(state.village_ballot,id,state.mine),"중복 등록 방지")
	check(not VillageBallot.post(state.village_ballot,state.npcs[0]["cats"][1],state.mine),"남의 고양이는 등록 불가")
	check(VillageBallot.vote(state.village_ballot,id),"등록된 고양이에 투표")
	check_eq(state.village_ballot["entries"].back()["votes"],1,"한 표 증가")
	check(VillageBallot.vote(state.village_ballot,id),"다시 눌러도 추가 투표")
	check_eq(state.village_ballot["entries"].back()["votes"],2,"연속 투표도 묘 수를 누적")
	VillageBallot.vote(state.village_ballot,id)
	check_eq(state.village_ballot["entries"].back()["supporters"]["나"],3,"투표자별 묘 누적 기록")
	var raw := state.export_save()
	var restored := GameState.new(GameState.MemoryStorage.new())
	check_eq(restored.import_save(raw),"","게시판 포함 저장 불러오기")
	check_eq(restored.village_ballot,state.village_ballot,"등록과 투표 상태 유지")
	check_eq(state.coins,coins,"투표가 게임 재화를 변경하지 않음")
	var old: Dictionary = JSON.parse_string(raw)
	old.erase("villageBallot")
	check_eq(restored.import_save(JSON.stringify(old)),"","게시판 없는 기존 저장도 호환")
	check(restored.village_ballot.is_empty(),"기존 저장은 빈 게시판으로 시작")


func test_invalid_ballot_import_preserves_game() -> void:
	var state := _fresh()
	var snapshot := state.export_save()
	var bad: Dictionary = JSON.parse_string(snapshot)
	bad["villageBallot"] = {"entries":[{"catId":"missing","votes":-1}],"voted":[]}
	check(state.import_save(JSON.stringify(bad)) != "","잘못된 후보와 음수 투표 거부")
	check_eq(state.export_save(),snapshot,"오류 시 기존 진행 보존")
func test_noticeboard_leader_follows_votes_with_stable_ties() -> void:
	var ballot := {"entries":[{"catId":"a","votes":2},{"catId":"b","votes":3}],"voted":[]}
	check_eq(VillageBallot.leader(ballot)["catId"],"b","최다 득표 후보 선택")
	ballot["entries"][0]["votes"] = 4
	check_eq(VillageBallot.leader(ballot)["catId"],"a","표수가 바뀌면 선두 갱신")
	ballot["entries"][1]["votes"] = 4
	check_eq(VillageBallot.leader(ballot)["catId"],"a","동률이면 기존 등록 순서 유지")
	check_eq(VillageBallot.ranked(ballot)[0]["catId"],"a","시상대의 동률 순위와 왕관 주인이 일치")
	check_eq(VillageBallot.ranked(ballot).size(),ballot["entries"].size(),"등록된 후보를 누락하지 않고 정렬")
	check(VillageBallot.leader({"entries":[]}).is_empty(),"빈 후보 목록 처리")

func test_retired_resource_save_fields_are_ignored() -> void:
	_fresh()
	var ids := g.mine.duplicate()
	var data: Dictionary = g.snapshot().duplicate(true)
	data["apples"] = 20; data["mushrooms"] = 5
	data["orchard"] = {"crate:old":{"kind":"crate","count":12,"mushrooms":4,"readyAt":0}}
	check_eq(g.import_save(JSON.stringify(data)),"")
	check_eq(g.mine,ids)
	var clean := g.snapshot()
	for key in ["apples","mushrooms","orchard"]: check(not clean.has(key),"retired resource field removed")

func test_npc_breeding_no_longer_requires_harvested_items() -> void:
	_fresh()
	var f := CatEngine.create_founder("free-f", {"sex":"M","specialChance":0.0})
	var m := CatEngine.create_founder("free-m", {"sex":"F","specialChance":0.0})
	f["personality"] = 0; m["personality"] = 0
	f["birthTime"] = time-Params.growth_ms()-1; m["birthTime"] = f["birthTime"]
	g.cats[f["id"]] = f; g.cats[m["id"]] = m
	g.mine = [f["id"]]
	g.npcs[2]["cats"].append(m["id"])
	check_eq(g.check_breed(f,m),"")
	var attempt := g.begin_breed_challenge(f["id"],m["id"])
	var sim: BreedChallengeSim = attempt["sim"]
	for tick in 1900:
		sim.advance(1.0/60,sim.bar+sim.bar_velocity*.25<sim.face+sim.face_velocity*.15)
		if sim.state in [BreedChallengeSim.State.SUCCESS,BreedChallengeSim.State.FAILED]: break
	check(g.do_breed(f["id"],m["id"]).has("kitten"),"NPC breeding works after challenge without resources")


func test_send_to_sarangbang_persists_without_duplicate_reward() -> void:
	_fresh()
	var id: String = g.mine[0]
	var original: Dictionary = g.cat(id).duplicate(true)
	var expected := CatEngine.sell_price(original)
	check_eq(g.send_to_sarangbang(id),expected)
	check(not g.mine.has(id),"leaves home")
	check(g.shop.has(id),"same cat moves to sarangbang")
	check_eq(g.cat(id)["genome"],original["genome"])
	var balance := g.coins
	check_eq(g.send_to_sarangbang(id),null)
	check_eq(g.coins,balance,"reward only once")
	g.refresh_shop(g.shop_refresh_at+1)
	check(g.shop.has(id),"guest survives refresh")
	check(g.load_game(),"transfer save loads")
	check(g.shop.has(id) and not g.mine.has(id),"transfer persists")


func test_generations_follow_older_parent_and_repair_existing_saves() -> void:
	_fresh()
	var father: Dictionary = g.cat(g.mine[0])
	var mother: Dictionary = g.cat(g.mine[1])
	check_eq(father["generation"],1)
	var kitten := {}
	for seed_number in 32:
		kitten = CatEngine.breed(father,mother,"gen-two-"+str(seed_number),time)
		if kitten["sex"] == "M": break
	check_eq(kitten["generation"],2)
	g.add_cat(kitten)
	var third := {}
	for seed_number in 32:
		third = CatEngine.breed(kitten,mother,"gen-three-"+str(seed_number),time)
		if third["sex"] == "F": break
	check_eq(third["generation"],3)
	g.add_cat(third)
	var fourth := CatEngine.breed(father,third,"gen-four",time)
	check_eq(fourth["generation"],4)
	g.add_cat(fourth)
	var saved := g.snapshot().duplicate(true)
	for cat in saved["cats"].values(): cat["generation"] = 1
	var reversed := {}; var ids: Array = saved["cats"].keys(); ids.reverse()
	for id in ids: reversed[id] = saved["cats"][id]
	saved["cats"] = reversed
	check_eq(g.import_save(JSON.stringify(saved)),"")
	check_eq(g.cat(kitten["id"])["generation"],2)
	check_eq(g.cat(third["id"])["generation"],3)
	check_eq(g.cat(fourth["id"])["generation"],4)
	check(g.load_game(),"repaired lineage persists")
	check_eq(g.cat(fourth["id"])["generation"],4)


func test_special_outfits_earn_more_than_the_same_grade() -> void:
	for grade in 5:
		var base := CatEngine.create_founder("income-tier-"+str(grade))
		base["grade"] = grade; base["special"] = null; base["costume"] = null
		var dressed := base.duplicate(true); dressed["costume"] = "chef"
		check(CatEngine.income_per_hour(dressed)>CatEngine.income_per_hour(base),"special outfit earns more at every grade")
		check_eq(dressed["grade"],base["grade"])

func test_income_automatically_credits_without_double_collection() -> void:
	_fresh()
	var before := g.coins
	time += 3600e3
	var due := g.pending_income()
	g.tick()
	check(due>0,"income accrued")
	check_eq(g.coins,before+due)
	g.tick()
	check_eq(g.coins,before+due)
	check_eq(g.pending_income(),0)

func test_legacy_neighbors_expand_to_four_without_losing_cats() -> void:
	_fresh()
	var data: Dictionary = JSON.parse_string(g.export_save())
	for neighbor in data["npcs"]: neighbor["cats"].pop_back()
	var original: Array = data["npcs"][0]["cats"].duplicate()
	check_eq(g.import_save(JSON.stringify(data)),"")
	check_eq(g.npcs[0]["cats"].size(),4)
	for id in original: check(g.npcs[0]["cats"].has(id),"original neighbor cat preserved")

func test_exhibition_first_load_preserves_existing_public_save() -> void:
	var previous := Params.exhibition
	Params.exhibition = false
	_fresh()
	g.coins = 1234
	g.save()
	var owned := g.mine.duplicate()
	Params.exhibition = true
	var imported := GameState.new(mem)
	check(imported.load_game(),"existing public save imports into exhibition")
	check_eq(imported.coins,1234.0)
	check_eq(imported.mine,owned)
	check(mem.get_item(GameState.KEY)!=null,"old source save is retained")
	check(mem.get_item(imported.save_key())!=null,"exhibition save is written separately")
	Params.exhibition = previous


func test_income_per_hour_total_matches_cat_rates() -> void:
	_fresh()
	check(g.income_per_hour_total() > 0, "새 게임 고양이도 수입이 있음")
	check(absf(g.income_per_hour_total() - _rate()) < 1e-6, "냥 팝업의 시간당 수입 = 고양이별 수입 합")
