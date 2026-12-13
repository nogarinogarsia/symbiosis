extends "res://tests/test_case.gd"
## 전시(아케이드) 모드: 앞사람이 게시판에 올린 고양이가 다음 게임에도 순위에 남는지

var mem: GameState.MemoryStorage
var g: GameState
var time := 2000000000000.0


func _fresh(arcade := true) -> GameState:
	GameState.arcade = arcade
	mem = GameState.MemoryStorage.new()
	g = GameState.new(mem)
	g.clock = func() -> float: return time
	g.new_game()
	return g


func _entry(id: String) -> Dictionary:
	for e in g.village_ballot["entries"]:
		if e["catId"] == id: return e
	return {}


func test_posted_cat_stays_on_board_for_next_player() -> void:
	_fresh()
	g.set_player_name("첫손님")
	var posted: String = g.mine[0]
	check(VillageBallot.post(g.village_ballot, posted, g.mine), "post own cat")
	check(VillageBallot.vote(g.village_ballot, posted), "vote")
	g.save()
	check_eq(g.load_hall().size(), 4, "posting is saved to the hall right away (with the 3 starting NPC cats)")
	g.arcade_finish()
	check_eq(g.player_name, "", "next player starts with no name")
	check(not g.mine.has(posted), "previous cat is not in the new household")
	var e := _entry(posted)
	check(not e.is_empty() and e.get("hall", false), "previous cat is on the board")
	check_eq(e.get("owner"), "첫손님", "board shows previous player's name")
	check_eq(int(e.get("votes", -1)), 1, "votes carried over")
	check(g.cat(posted) != null and g.cat(posted)["name"] != "", "previous cat can be looked up for the board")
	check(not g.cats.has(posted), "previous cat is kept apart from village cats")
	GameState.arcade = false


func test_votes_for_previous_cats_persist_and_save_stays_valid() -> void:
	_fresh()
	g.set_player_name("A")
	var posted: String = g.mine[0]
	VillageBallot.post(g.village_ballot, posted, g.mine)
	g.arcade_finish()
	g.set_player_name("B")
	check(VillageBallot.vote(g.village_ballot, posted), "next player votes for previous cat")
	check(VillageBallot.vote(g.village_ballot, posted), "votes again")
	check(g.save(), "save works with previous cats on the board")
	var saved: Dictionary = JSON.parse_string(mem.data[g.save_key()])
	check(not saved["villageBallot"]["entries"].any(func(e): return e["catId"] == posted), "game save does not include previous players' cats")
	check(g.load_game(), "game save loads back")
	check_eq(int(_entry(posted).get("votes", -1)), 2, "board re-attaches previous cat with its votes after loading")
	g.arcade_finish()
	check_eq(int(_entry(posted).get("votes", -1)), 2, "votes still there for the third player")
	check_eq(_entry(posted).get("owner"), "A", "original owner name kept")
	GameState.arcade = false


func test_hall_is_capped_and_clearable() -> void:
	_fresh()
	var list := []
	for i in GameState.HALL_MAX + 5:
		var c: Dictionary = g.cats[g.mine[0]].duplicate(true)
		c["id"] = "hall%d" % i
		list.append({"catId": c["id"], "cat": c, "owner": "손님%d" % i, "votes": i % 3, "supporters": {}, "at": float(i)})
	mem.data[GameState.HALL_KEY] = JSON.stringify({"version": 1, "entries": list})
	g.hall_sync()
	g.save()
	check_eq(g.load_hall().size(), GameState.HALL_MAX, "hall keeps at most HALL_MAX cats")
	check(g.load_hall().any(func(e): return e["catId"] == "hall%d" % (GameState.HALL_MAX + 4)), "newest cat is kept")
	g.hall_clear()
	check_eq(g.load_hall().size(), 3, "cleared hall starts again with the 3 NPC cats")
	check(not g.village_ballot["entries"].any(func(e): return str(e["catId"]).begins_with("hall")), "board no longer shows previous cats")
	GameState.arcade = false


func test_regular_mode_never_writes_hall() -> void:
	_fresh(false)
	VillageBallot.post(g.village_ballot if not g.village_ballot.is_empty() else VillageBallot.seed_entries(g.npcs), g.mine[0], g.mine)
	g.save()
	check(not mem.data.has(GameState.HALL_KEY), "no hall file outside exhibition arcade")


func test_empty_hall_starts_with_npc_cats_ranked_1_to_3() -> void:
	_fresh()
	var ranked := VillageBallot.ranked(g.village_ballot)
	check_eq(ranked.size(), 3, "only the 3 starting cats on a fresh board")
	check_eq(ranked.map(func(e): return e["owner"]), ["지우", "하은", "아형"], "owners in rank order")
	check_eq(ranked.map(func(e): return int(e["votes"])), [5, 3, 2], "starting votes")
	for e in ranked: check(g.cat(e["catId"]) != null, "starting cat resolves")
	check(g.save() and g.load_game(), "save with starting cats loads back")
	g.arcade_finish()
	check_eq(VillageBallot.ranked(g.village_ballot).map(func(e): return int(e["votes"])), [5, 3, 2], "starting cats stay for the next player")
	mem.remove_item(GameState.HALL_KEY)
	g.arcade_finish()
	check_eq(VillageBallot.ranked(g.village_ballot).map(func(e): return e["owner"]), ["지우", "하은", "아형"], "deleting the hall file re-seeds them")
	GameState.arcade = false


func test_old_default_board_posts_are_dropped_in_arcade() -> void:
	_fresh(false)
	g.village_ballot = VillageBallot.seed_entries(g.npcs)
	VillageBallot.post(g.village_ballot, g.mine[0], g.mine)
	g.save()
	GameState.arcade = true
	check(g.load_game(), "old exhibition save loads")
	var ranked := VillageBallot.ranked(g.village_ballot)
	check_eq(ranked.map(func(e): return [e["owner"], int(e["votes"])]).slice(0, 3), [["지우", 5], ["하은", 3], ["아형", 2]], "only the 3 starting cats lead")
	check_eq(ranked.size(), 4, "old 17/12/9 posts are gone, own post kept")
	GameState.arcade = false


func test_guestbook_survives_new_players() -> void:
	_fresh()
	g.set_player_name("첫손님")
	check_eq(g.guestbook_add("   "), "내용을 적어 주세요", "empty message refused")
	check_eq(g.guestbook_add("고양이 귀여워요"), "", "first message saved")
	g.arcade_finish()
	g.set_player_name("둘째")
	check_eq(g.guestbook_add("x".repeat(200)), "", "long message saved")
	var list := g.guestbook_entries()
	check_eq(list.map(func(e): return e["name"]), ["첫손님", "둘째"], "listed in order, names kept across players")
	check_eq(list[0]["text"], "고양이 귀여워요", "text kept")
	check_eq(list[1]["text"].length(), GameState.GUESTBOOK_TEXT_MAX, "text trimmed to the limit")
	g.hall_clear()
	check_eq(g.guestbook_entries().size(), 2, "ranking reset leaves the guestbook alone")
	g.guestbook_clear()
	check_eq(g.guestbook_entries().size(), 0, "guestbook cleared")
	GameState.arcade = false


## 전시 튜토리얼: 첫 사랑방 교배 아기는 늘 언커먼, 이웃(하은) 교배 아기는 늘 레어 (프로토타입 규칙)
func test_tutorial_babies_have_fixed_grades() -> void:
	var was := Params.exhibition
	Params.exhibition = true
	for round in 6:
		_fresh()
		var black_m := ""
		var white_m := ""
		for id in g.mine:
			var c: Dictionary = g.cats[id]
			if c["sex"] == "M" and c["ph"]["id"] == "black": black_m = id
			if c["sex"] == "M" and c["ph"]["id"] == "white": white_m = id
		check(black_m != "" and white_m != "", "starting black and white males exist")
		var father: Dictionary = g.cats[black_m]
		for cid in g.shop:
			var mom: Dictionary = g.cats[cid]
			if mom["sex"] != "F": continue
			for i in 5:
				g.tutorial_next = "grade:1"
				var k: Dictionary = g._tutorial_kitten(father, mom, CatEngine.breed(father, mom, "t%d" % i, g.now()))
				check_eq(int(k["grade"]), 1, "first baby is uncommon (mother %s)" % mom["ph"]["id"])
				check(k.get("special") == null and k.get("costume") == null, "first baby has no special fur or skin")
		var partner: Dictionary = g.cat(g.seed_tutorial_neighbor())
		for want in ["calico:0", "grade:2"]:
			for i in 5:
				g.tutorial_next = want
				var k: Dictionary = g._tutorial_kitten(g.cats[white_m], partner, CatEngine.breed(g.cats[white_m], partner, "n%d" % i, g.now()))
				check_eq(int(k["grade"]), 2, "neighbor baby is rare (%s)" % want)
	Params.exhibition = was
	GameState.arcade = false


## 전시 튜토리얼: 첫 교배 엄마는 늘 커먼 성묘 암컷 손님 (사랑방 구성과 상관없이)
func test_tutorial_first_mother_is_common() -> void:
	var was := Params.exhibition
	Params.exhibition = true
	for round in 10:
		_fresh()
		var father: Dictionary = g.my_cats().filter(func(c): return c["sex"] == "M" and c["ph"]["id"] == "black")[0]
		if round % 2 == 1:
			for cid in g.shop:   # 커먼 암컷이 하나도 없는 사랑방
				var c: Dictionary = g.cats[cid]
				if int(c["grade"]) == 0:
					c["genome"] = Genetics.normalize(Genetics.parse_genotype("bbddss"), c["sex"])
					CatEngine.finalize_cat(c)
		var guest := g.seed_tutorial_guest(father)
		check(g.shop.has(guest), "guest is in the shop")
		var mom: Dictionary = g.cat(guest)
		check_eq(int(mom["grade"]), 0, "mother is common")
		check_eq(mom["sex"], "F", "mother is female")
		check(mom.get("personality") != null, "mother is grown up")
		check_eq(g.check_breed(father, mom), "", "pair can breed")
	Params.exhibition = was
	GameState.arcade = false
