extends "res://tests/test_case.gd"
const Lab = preload("res://scripts/ui/genetics_lab.gd")

func test_dex_catalogue_has_all_graded_silhouettes_and_costumes() -> void:
	var game := GameState.new(GameState.MemoryStorage.new())
	game.new_game()
	var entries := DexCatalogue.entries(game)
	check_eq(entries.size(),39,"일반 15 + 미시컬 4 + 의상 20")
	for grade in 5:
		var count := entries.filter(func(e): return not e["costume"] and e["grade"] == grade).size()
		check_eq(count,[5,4,4,2,4][grade],"등급별 전체 가능한 수")
	check(entries.any(func(e): return not e["known"]),"미발견 후보도 실제 목록에 포함")
	check_eq(entries.filter(func(e): return e["costume"]).size(),20,"스페셜은 등급과 별도 의상 분류")

func test_costume_dex_is_recorded_and_survives_old_and_new_saves() -> void:
	var game := GameState.new(GameState.MemoryStorage.new())
	game.new_game()
	var cat: Dictionary = game.cat(game.mine[0])
	cat["costume"] = "chef"
	CatEngine.finalize_cat(cat)
	game.register_dex(cat,true)
	check(game.dex.has("costume:chef"),"새 의상 발견 기록")
	var restored := GameState.new(GameState.MemoryStorage.new())
	check_eq(restored.import_save(game.export_save()),"")
	check(restored.dex.has("costume:chef"),"의상 도감 키를 기본 털색 키로 덮어쓰지 않음")
	var old := game.snapshot()
	old["dex"].erase("costume:chef")
	check_eq(restored.import_save(JSON.stringify(old)),"")
	check(restored.dex.has("costume:chef"),"기존 발견 기록의 의상도 보상 중복 없이 복구")

func test_matchmaker_exact_probabilities_and_no_remote_breeding_side_effect() -> void:
	var game := GameState.new(GameState.MemoryStorage.new())
	game.new_game()
	var own: Dictionary = game.cat(game.mine[0])
	own["sex"] = "M"
	own["genome"] = Genetics.normalize(Genetics.parse_genotype("BBDDss"),"M")
	own["special"] = null
	CatEngine.finalize_cat(own)
	var partner := CatEngine.create_founder("grandma-test",{"sex":"F","personality":0})
	partner["genome"] = Genetics.normalize(Genetics.parse_genotype("BBDDss"),"F")
	CatEngine.finalize_cat(partner)
	game.add_cat(partner)
	game.shop = [partner["id"]]
	game.npcs = []
	var before := game.snapshot().duplicate(true)
	before.erase("savedAt")
	var choices := Matchmaker.options(game,own["id"])
	check_near(choices["black"][0]["chance"],.97,1e-9,"검정 고정 유전 × 미시컬 제외 확률")
	check_near(choices["special_1"][0]["chance"],.03/4,1e-9,"4종 스페셜 털 분배")
	check(not choices.has("white"),"불가능한 흰색을 제시하지 않음")
	var after := game.snapshot().duplicate(true)
	after.erase("savedAt")
	check_eq(after,before,"추천은 교배·재화·쿨다운·난수를 변경하지 않음")
	partner["genome"]["C"] = ["cs","cs"]
	CatEngine.finalize_cat(partner)
	choices = Matchmaker.options(game,own["id"])
	check(not choices.has("special_1"),"서로 다른 등급에서 보너스를 제시하지 않음")
	check_near(choices["black"][0]["chance"],1.0,1e-9)

func test_legacy_migration_is_backed_up_and_repeatable() -> void:
	var mem := GameState.MemoryStorage.new(); var g := GameState.new(mem); g.new_game()
	var data := g.snapshot(); data["version"] = 1
	for c in data["cats"].values():
		c["genome"].erase("C"); c["genome"].erase("O"); c.erase("calicoPattern"); c.erase("chubby")
	var raw := JSON.stringify(data)
	check_eq(g.import_save(raw),"")
	check_eq(mem.get_item(g.save_key()+"-before-stage1"),raw)
	var before := g.cats.duplicate(true)
	check_eq(g.import_save(raw),"")
	check_eq(g.cats,before,"같은 원본은 같은 이전 결과")
	for c in g.cats.values(): check_eq(c["genome"]["C"],["C","C"])
	var save := g.export_save()
	check_eq(g.import_save(save),"")
	for id in before:
		for key in ["genome","catalogId","calicoPattern","chubby","special","costume"]:
			check_eq(g.cats[id][key],before[id][key],"저장 복원: "+key)

func test_failed_backup_cannot_replace_current_game() -> void:
	var mem := GameState.MemoryStorage.new(); var g := GameState.new(mem); g.new_game()
	var data := g.snapshot(); data["version"] = 1
	var before := g.export_save(); mem.fail_writes = true
	check(g.import_save(JSON.stringify(data)) != "","백업 실패 시 중단")
	check_eq(g.export_save().get_slice('"savedAt"',0),before.get_slice('"savedAt"',0))

func test_new_save_rejects_invalid_sex_linked_alleles() -> void:
	var g := GameState.new(GameState.MemoryStorage.new()); g.new_game()
	var data := g.snapshot(); var c: Dictionary = data["cats"][data["mine"][0]]
	c["sex"] = "M"; c["genome"]["O"] = ["O","o"]
	check(SaveData.validate(data) != "","수컷 O는 한 개")
	c["genome"]["O"] = ["z"]
	check(SaveData.validate(data) != "","잘못된 O 거부")

func test_exhibition_timing_founders_and_storage_isolation() -> void:
	var mem := GameState.MemoryStorage.new(); var normal := GameState.new(mem); normal.new_game()
	var raw = mem.get_item(GameState.KEY)
	Params.exhibition = true
	check_eq(Params.growth_ms(),40000.0); check_eq(Params.cooldown_ms(),45000.0)
	var demo := GameState.new(mem); demo.new_game()
	check_eq(demo.my_cats().map(func(c): return c["grade"]),[0,0,1,1])
	check_eq(mem.get_item(GameState.KEY),raw)
	check(demo.import_save(raw) != "","서로 다른 모드 저장 교체 거부")
	Params.exhibition = false
	check_eq(Params.growth_ms(),3600000.0); check_eq(Params.cooldown_ms(),86400000.0)

func test_all_model_variants_and_coats_exist() -> void:
	var c := CatEngine.create_founder("asset-check")
	for skin in [null]+Genetics.COSTUMES:
		c["costume"] = skin
		for chubby in [false,true]:
			c["chubby"] = chubby
			for baby in [false,true]:
				c["personality"] = null if baby else 0
				check(ResourceLoader.exists(ModelCat.model_path(c)),ModelCat.model_path(c))
	c["costume"] = null
	for special in CatEngine.SPECIAL_KEYS:
		c["special"] = special
		for chubby in [false,true]:
			c["chubby"] = chubby
			for baby in [false,true]:
				c["personality"] = null if baby else 0
				check(ResourceLoader.exists(ModelCat.model_path(c)),ModelCat.model_path(c))
		check(ModelCat.coat_texture(special) != null,special)
	for id in Genetics.PHENOTYPE_ORDER:
		c["special"] = null; c["ph"]["id"] = id
		for pattern in 3:
			c["calicoPattern"] = pattern
			check(ModelCat.coat_texture(ModelCat.coat_name(c)) != null,id)
	for face in ["open","closed","smile"]: check(ResourceLoader.exists(ModelCat.COAT_DIR+"newcat4face"+face+".png"),face)

func test_lab_accepts_five_loci_and_male_single_x() -> void:
	var p := Lab.experiment_parent("lab","M")
	check_eq(p["genome"].size(),5)
	check_eq(p["genome"]["O"].size(),1)
	check(not Lab.experiment_parent("lab","M",p["genome"]).is_empty(),"실험 설정 복원")
	check(Lab.experiment_parent("lab","M",[]).is_empty(),"잘못된 설정 타입 거부")
	var bad: Dictionary = p["genome"].duplicate(true); bad["O"] = []
	check(Lab.experiment_parent("lab","M",bad).is_empty(),"빈 X 거부")

func test_legacy_specials_and_costumes_preserve_cats() -> void:
	var mem := GameState.MemoryStorage.new(); var g := GameState.new(mem); g.new_game()
	var data: Dictionary = g.snapshot().duplicate(true); data["version"] = 1
	var old := ["sphynx","manx","curl","singapura"]
	for i in 4:
		var c: Dictionary = data["cats"][data["mine"][i]]
		c["special"] = old[i]; c["costume"] = "explorer" if i == 0 else "captain"
	var ids := g.mine.duplicate(); var coins := g.coins
	check_eq(g.import_save(JSON.stringify(data)),"")
	check_eq(g.mine,ids); check_eq(g.coins,coins)
	for i in 4:
		check_eq(g.cats[ids[i]]["special"],CatEngine.SPECIAL_KEYS[i])
		check_eq(g.cats[ids[i]]["costume"],"detective" if i == 0 else "navy")

func test_mint_and_lime_are_separate_immutable_meshes() -> void:
	var a: PackedScene = load(ModelCat.MODEL_DIR+"newcat4alienantenna_mint.glb")
	var b: PackedScene = load(ModelCat.MODEL_DIR+"newcat4alienantenna.glb")
	var mint := a.instantiate(); var lime := b.instantiate()
	var am: MeshInstance3D = mint.find_children("*","MeshInstance3D",true,false)[0]
	var bm: MeshInstance3D = lime.find_children("*","MeshInstance3D",true,false)[0]
	check(am.mesh != bm.mesh,"개체 색이 다른 원본 메시로 분리")
	var different := false
	for i in am.mesh.get_surface_count():
		var ac: PackedColorArray = am.mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR]
		var bc: PackedColorArray = bm.mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR]
		if ac != bc: different = true
	check(different,"정점색 민트/라임 차이")
	mint.free(); lime.free()
