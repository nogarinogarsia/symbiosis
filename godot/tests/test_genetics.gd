extends "res://tests/test_case.gd"
const G = preload("res://scripts/genetics/genetics.gd")

func genome(bds := "BbDdSs", c := ["C","C"], o := ["o","o"]) -> Dictionary:
	var g := G.parse_genotype(bds)
	g["C"] = c.duplicate(); g["O"] = o.duplicate()
	return g

func test_basic_coats_and_stage1_grades() -> void:
	var cases := {"BBDDss":"black","BBDDSs":"black_bicolor","bbDDss":"chocolate","BBddss":"blue","bbDDSs":"chocolate_bicolor","BBddSs":"blue_bicolor","bbddss":"lilac","bbddSs":"lilac_bicolor"}
	for key in cases: check_eq(G.phenotype_id(genome(key)),cases[key])
	for id in ["black","black_bicolor","chocolate","blue","chocolate_bicolor"]: check_eq(G.PHENOTYPES[id]["grade"],"common")
	check_eq(G.PHENOTYPES["lilac"]["grade"],"uncommon")
	check_eq(G.PHENOTYPES["lilac_bicolor"]["grade"],"rare")

func test_incomplete_dominance_distribution() -> void:
	var d := G.offspring_distribution(genome("BBDDSs"),genome("BBDDSs"))
	check_near(d["white"],0.25,1e-9)
	check_near(d["black_bicolor"],0.5,1e-9)
	check_near(d["black"],0.25,1e-9)

func test_x_linked_paternal_orange_never_goes_to_sons() -> void:
	var f := genome("BBDDss",["C","C"],["O"])
	var m := genome("BBDDss")
	var rng := RandomNumberGenerator.new(); rng.seed = 17
	for i in 2000:
		var sex := "M" if i%2 else "F"
		var kid := G.cross(f,m,rng,sex)
		check_eq(kid["O"],["o"] if sex == "M" else ["O","o"])
	var d := G.offspring_distribution(f,m)
	check_near(d["calico"],0.5,1e-9)
	check_near(d["black"],0.5,1e-9)

func test_point_and_epistasis_order() -> void:
	check_eq(G.phenotype_id(genome("BBDDSS",["cs","cs"],["O","o"])),"ragdoll")
	check_eq(G.phenotype_id(genome("BBDDss",["cs","cs"],["O","o"])),"siamese")
	check_eq(G.phenotype_id(genome("BBDDSS",["C","C"],["O","o"])),"calico")
	check_eq(G.phenotype_id(genome("BBDDSS",["C","C"],["O"])),"cheese")
	var d := G.offspring_distribution(genome("BBDDss",["C","cs"]),genome("BBDDss",["C","cs"]))
	check_near(d["siamese"],0.25,1e-9)

func test_exact_distribution_matches_samples() -> void:
	var f := genome("BbDdSs",["C","cs"],["O"])
	var m := genome("BbDdSs",["C","cs"],["O","o"])
	var d := G.offspring_distribution(f,m)
	var counts := {}; var rng := RandomNumberGenerator.new(); rng.seed = 43
	for i in 15000:
		var id := G.phenotype_id(G.cross(f,m,rng)); counts[id] = counts.get(id,0)+1
	var total := 0.0
	for id in d:
		total += d[id]
		check_near(float(counts.get(id,0))/15000,d[id],0.014,id)
	check_near(total,1.0,1e-9)

func test_bonus_probabilities_and_independence_all_grades() -> void:
	for grade in 5:
		var row: Array = Params.BONUS[grade]
		var counts := [0,0,0,0]; var both := 0; var aliens := 0
		for i in 10000:
			var r := CatEngine.roll_bonus(grade,grade,"rate-%d-%d"%[grade,i],"christmas","all")
			if r["special"] != null: counts[0] += 1
			if r["special"] in CatEngine.ALIEN_KEYS:
				aliens += 1
				check_eq(r["costume"],"alienglasses","외계 민트·라임은 언제나 선글라스")
				continue
			check(r["costume"] != "alienglasses","선글라스는 외계냥에게만")
			if r["costume"] != null:
				var tier := 3 if r["costume"] == "santa" else (2 if r["costume"] in Params.skin_pool(1,"christmas","all") else 1)
				counts[tier] += 1
				if r["special"] != null: both += 1
		var rest := 10000.0-aliens
		check_near(counts[0]/10000.0,row[0],0.017,"grade %d fur"%grade)
		for k in [1,2,3]: check_near(counts[k]/rest,row[k],0.02,"grade %d tier %d"%[grade,k])
		var skin_rate: float = row[1]+row[2]+row[3]
		check_near(both/10000.0,row[0]/2*skin_rate,0.014,"오로라·우주는 스킨과 독립 추첨")
	for i in 1000: check_eq(CatEngine.roll_bonus(0,4,str(i)),{"special":null,"costume":null})

func test_all_six_skin_pool_combinations() -> void:
	for mode in ["all","split","christmas_all"]:
		for theme in ["normal","christmas"]:
			var pool := []
			for tier in 3: pool += Params.skin_pool(tier,theme,mode)
			check_eq(pool.size(),19 if mode == "all" or mode == "christmas_all" and theme == "christmas" else (10 if mode == "split" and theme == "christmas" else 9))
			for i in 2000:
				var r := CatEngine.roll_bonus(4,4,"pool"+str(i),theme,mode)
				check(r["costume"] == null or r["costume"] in pool or (r["costume"] == "alienglasses" and r["special"] in CatEngine.ALIEN_KEYS),"풀 외 스킨 금지")
	check_eq(Params.skin_pool(2,"normal","split"),[])

func test_mythic_uses_hidden_genome_and_skins_do_not_change_grade() -> void:
	var f := CatEngine.create_founder("mf",{"sex":"M"}); var m := CatEngine.create_founder("mm",{"sex":"F"})
	f["genome"] = G.normalize(G.parse_genotype("BBDDss"),"M"); m["genome"] = G.normalize(G.parse_genotype("BBDDss"),"F")
	f["special"] = "special_1"; m["special"] = "special_4"
	CatEngine.finalize_cat(f); CatEngine.finalize_cat(m)
	var normal := 0
	for i in 1000:
		var kid := CatEngine.breed(f,m,"mythic"+str(i))
		check_eq(kid["genome"]["B"],["B","B"])
		if kid["special"] == null:
			normal += 1; check_eq(kid["grade"],0)
	check_near(normal/1000.0,0.70,0.05)
	for special in [null,"special_1","special_4","special_2","special_3"]:
		var c := {"special":special,"costume":"alienglasses"}
		check_eq(CatEngine.skin_rarity(c),"초희귀" if special in ["special_1","special_4"] else "희귀")

func test_founders_no_special_or_skins_and_body_randomization() -> void:
	var chubby := 0
	for i in 2000:
		var c := CatEngine.create_founder("new-%d"%i)
		check_eq(c["special"],null); check_eq(c["costume"],null)
		check_eq(c["genome"]["O"].size(),1 if c["sex"] == "M" else 2)
		if c["chubby"]: chubby += 1
	check_near(chubby/2000.0,0.2,0.03)

func test_calico_patterns_are_seeded_and_not_inherited() -> void:
	var f := CatEngine.create_founder("cf",{"sex":"M"}); var m := CatEngine.create_founder("cm",{"sex":"F"})
	f["calicoPattern"] = 0; m["calicoPattern"] = 0
	var seen := {}
	for i in 100:
		var a := CatEngine.breed(f,m,"pattern"+str(i)); var b := CatEngine.breed(f,m,"pattern"+str(i))
		check_eq(a["calicoPattern"],b["calicoPattern"]); check_eq(a["genome"],b["genome"])
		seen[a["calicoPattern"]] = true
	check_eq(seen.size(),3)
