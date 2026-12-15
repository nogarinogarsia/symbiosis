extends "res://tests/test_case.gd"

func _play(sim: BreedChallengeSim) -> bool:
	for tick in 1900:
		var held := sim.bar+sim.bar_velocity*.25 < sim.face+sim.face_velocity*.15
		sim.advance(1.0/60,held)
		if sim.state == BreedChallengeSim.State.SUCCESS: return true
		if sim.state == BreedChallengeSim.State.FAILED: return false
	return false

func test_all_grades_motion_bounds_and_feasible_control() -> void:
	for own in 5:
		for other in 5:
			for seed_value in 4:
				var sim := BreedChallengeSim.new(own,other,"test-%d-%d-%d"%[own,other,seed_value])
				check_near(sim.bar_length,[.24,.28,.32,.36,.40][own],.00001)
				var success := false
				for tick in 1900:
					var previous := sim.face
					var announced := sim.teleport_to >= 0
					var landing := sim.teleport_to
					sim.advance(1.0/60,sim.bar+sim.bar_velocity*.25<sim.face+sim.face_velocity*.15)
					check(sim.face>=.05 and sim.face<=.95,"target stays inside track")
					if absf(sim.face-previous) > 1.15/60+.00001:
						check(announced and absf(sim.face-landing)<=1.15/60+.00001,"only announced teleports jump, and they land where shown")
					check(sim.bar>=sim.bar_length/2-.00001 and sim.bar<=1-sim.bar_length/2+.00001,"bar stays within track")
					if sim.state == BreedChallengeSim.State.SUCCESS: success = true; break
					if sim.state == BreedChallengeSim.State.FAILED: break
				# A broad bar must remain practical even against the fastest profile.
				if own==4: check(success,"mythical applicant can track target grade %d"%other)

func test_fixed_step_frame_rate_independence() -> void:
	var results := []
	for fps in [30,60,120]:
		var sim := BreedChallengeSim.new(2,4,"same-input")
		for frame in fps*10:
			sim.advance(1.0/fps,int(frame/(fps/2))%2==0)
		results.append([sim.bar,sim.face,sim.progress,sim.state,sim.rng.s])
	for result in results.slice(1):
		for i in 3: check_near(result[i],results[0][i],.000001)
		check_eq(result[3],results[0][3])
		check_eq(result[4],results[0][4])

func test_pause_cancel_and_no_input_failure() -> void:
	var sim := BreedChallengeSim.new(0,4,"pause")
	for tick in 100: sim.advance(1.0/60,true)
	sim.pause()
	var before := [sim.bar,sim.face,sim.progress,sim.elapsed,sim.rng.s]
	for tick in 600: sim.advance(1.0/60,true)
	check_eq([sim.bar,sim.face,sim.progress,sim.elapsed,sim.rng.s],before)
	sim.resume()
	check_eq(sim.state,BreedChallengeSim.State.READY)
	sim.cancel()
	sim.advance(1,false)
	check_eq(sim.state,BreedChallengeSim.State.CANCELLED)
	var idle := BreedChallengeSim.new(0,4,"no-input")
	for tick in 1900: idle.advance(1.0/60,false)
	check_eq(idle.state,BreedChallengeSim.State.FAILED)

func test_external_pair_gate_cancel_success_and_single_commit() -> void:
	var g := GameState.new(GameState.MemoryStorage.new())
	g.clock = func(): return 2000000000000.0
	g.new_game()
	var own: Dictionary = g.cat(g.mine[0])
	var target := g.make_founder("challenge-target",{"sex":"F"})
	g.npcs[0]["cats"].append(target["id"])
	g.save()
	var before := g.export_save()
	check(g.do_breed(own["id"],target["id"]).has("error"),"direct external breeding is blocked")
	var attempt := g.begin_breed_challenge(own["id"],target["id"])
	check(attempt.has("sim"),"eligible external pair starts challenge")
	g.cancel_breed_challenge()
	check_eq(g.export_save(),before,"cancel spends nothing and changes no cooldowns")
	attempt = g.begin_breed_challenge(own["id"],target["id"])
	check(_play(attempt["sim"]),"real simulation can authorize breeding")
	check(not g.breed_challenge_passed(g.mine[2],target["id"]),"success is bound to its exact pair")
	check(g.do_breed(own["id"],target["id"]).has("kitten"),"success creates kitten")
	var count := g.mine.size()
	check(g.do_breed(own["id"],target["id"]).has("error"),"replayed success cannot breed twice")
	check_eq(g.mine.size(),count)

func test_recheck_capacity_and_female_applicant_role() -> void:
	var g := GameState.new(GameState.MemoryStorage.new())
	g.new_game()
	var own: Dictionary = g.cat(g.mine[1])
	var target := g.make_founder("external-male",{"sex":"M"})
	g.npcs[0]["cats"].append(target["id"])
	var attempt := g.begin_breed_challenge(target["id"],own["id"])
	check_eq(attempt.get("own"),own["id"],"applicant need not be father")
	check_eq(attempt.get("target"),target["id"])
	check(_play(attempt["sim"]),"female applicant can complete challenge")
	while g.mine.size()<6: g.mine.append(g.make_founder("extra")["id"])
	var count := g.mine.size()
	check(g.do_breed(target["id"],own["id"]).has("error"),"capacity is checked again after success")
	check_eq(g.mine.size(),count)
	check(not g.breed_challenge_passed(target["id"],own["id"]),"invalidated result is discarded")


func test_every_external_parent_keeps_full_cooldown_and_shop_presence() -> void:
	var previous := Params.exhibition
	Params.exhibition = false
	for source in ["shop","npc"]:
		var time := 2000000000000.0
		var g := GameState.new(GameState.MemoryStorage.new())
		g.clock = func(): return time
		g.new_game()
		g.coins = 100000
		var own: Dictionary = g.cat(g.mine[0])
		var target := g.make_founder("rest-test-"+source,{"sex":"F"})
		if source == "shop":
			# 사랑방은 암컷 SHOP_SIZE 마리로 꽉 차 있으니, 한 마리를 바꿔 넣어 실제 게임과 같은 크기로 둠
			var females := g.shop.filter(func(id): return g.cat(id)["sex"] == "F")
			g.shop.erase(females.back())
			g.shop.append(target["id"])
		else: g.npcs[0]["cats"].append(target["id"])
		var attempt := g.begin_breed_challenge(own["id"],target["id"])
		check(attempt.has("sim"),"eligible pair starts")
		check(_play(attempt["sim"]),"simulation succeeds")
		var result := g.do_breed(own["id"],target["id"])
		check(result.has("kitten"),"kitten is created")
		for cat in [own,target]:
			check_eq(CatEngine.breed_cooldown_remaining(cat,time),24.0*3600e3)
			check_eq(CatEngine.breed_cooldown_remaining(cat,time+24.0*3600e3),0.0)
		check(g.load_game(),"cooldown save loads")
		check_eq(CatEngine.breed_cooldown_remaining(g.cat(target["id"]),time),Params.BREED_COOLDOWN_MS)
		if source == "shop":
			g.refresh_shop(time+Params.SHOP_REFRESH_MS+1)
			check(g.shop.has(target["id"]),"resting shop parent remains visible after refresh")
	Params.exhibition = previous


func test_exhibition_both_parents_45s_and_kitten_40s() -> void:
	var previous := Params.exhibition
	Params.exhibition = true
	var time := 2000000000000.0
	var mem := GameState.MemoryStorage.new()
	var g := GameState.new(mem)
	g.clock = func(): return time
	g.new_game()
	check_eq(Params.cooldown_ms(),45000.0)
	check_eq(Params.growth_ms(),40000.0)
	var grades := []
	for cat in g.my_cats(): grades.append(cat["grade"])
	check_eq(grades,[0,0,1,1])
	check(g.save_key().ends_with("-exhibition"),"separate save")
	var a: Dictionary = g.cat(g.mine[0])
	var b: Dictionary = g.cat(g.mine[1])
	var result := g.do_breed(a["id"],b["id"])
	check(result.has("kitten"),"exhibition founders breed")
	for cat in [a,b]:
		check_eq(CatEngine.breed_cooldown_remaining(cat,time),45000.0)
		check_eq(CatEngine.breed_cooldown_remaining(cat,time+44999),1.0)
		check_eq(CatEngine.breed_cooldown_remaining(cat,time+45000),0.0)
	check(Personality.growth_remaining(result["kitten"],time+39999)>0,"baby stays immature until forty seconds")
	check_eq(Personality.growth_remaining(result["kitten"],time+40000),0.0)
	check(g.load_game(),"exhibition rest is saved")
	check_eq(CatEngine.breed_cooldown_remaining(g.cat(a["id"]),time),45000.0)
	Params.exhibition = previous

func test_shop_attempt_fee_failure_half_retry_and_no_double_charge() -> void:
	var g := GameState.new(GameState.MemoryStorage.new())
	g.new_game()
	g.coins = 10000
	var own: Dictionary = g.cat(g.mine[0])
	var target := g.make_founder("paid-partner",{"sex":"F"})
	g.shop.append(target["id"])
	var fee := g.breed_cost(own,target)
	var initial := g.coins
	var attempt := g.begin_breed_challenge(own["id"],target["id"])
	check(attempt.has("sim"),"shop uses minigame")
	check_eq(g.coins,initial-fee,"fee paid on entry")
	attempt["sim"].state = BreedChallengeSim.State.FAILED
	var retry := g.begin_breed_challenge(own["id"],target["id"],true)
	check(retry.has("sim"),"failed paid attempt can retry")
	check_eq(g.coins,initial-fee-ceili(fee/2.0),"retry is half rounded up")
	retry["sim"].state = BreedChallengeSim.State.SUCCESS
	var balance := g.coins
	var result := g.do_breed(own["id"],target["id"])
	check(result.has("kitten"),"paid success breeds")
	check_eq(g.coins,balance+result.get("reward",0),"success does not charge again")


func test_target_keeps_moving_and_rare_grades_use_their_patterns() -> void:
	for other in 5:
		var seen := {}
		for seed_value in 6:
			var sim := BreedChallengeSim.new(0,other,"motion-%d-%d"%[other,seed_value])
			var still := 0.0
			var longest := 0.0
			for tick in 1500:
				sim.advance(1.0/60,sim.bar<sim.face)
				if sim.state == BreedChallengeSim.State.READY: continue
				if sim.state != BreedChallengeSim.State.PLAYING: break
				if sim.skill != "": seen[sim.skill] = true
				still = still+1.0/60 if absf(sim.face_velocity)<.01 else 0.0
				longest = maxf(longest,still)
			check(longest<.25,"grade %d target never stands still (longest %.2fs)"%[other,longest])
		if other >= 2:
			for kind in BreedChallengeSim.SKILLS[other]:
				check(seen.has(kind),"grade %d uses its %s skill"%[other,kind])
		for kind in seen:
			check(kind in BreedChallengeSim.SKILLS[other],"grade %d only uses its own skills (%s)"%[other,kind])


func test_rarer_cats_chain_longer_combos() -> void:
	var longest := []
	for other in 5:
		var best := 0
		for seed_value in 12:
			var sim := BreedChallengeSim.new(0,other,"combo-%d-%d"%[other,seed_value])
			var run := 0
			var last := ""
			for tick in 1800:
				sim.advance(1.0/60,sim.bar<sim.face)
				if sim.state == BreedChallengeSim.State.READY: continue
				if sim.state != BreedChallengeSim.State.PLAYING: break
				if sim.skill != last:
					run = run+1 if sim.skill != "" and last != "" else (1 if sim.skill != "" else 0)
					best = maxi(best,run)
					last = sim.skill
		check(best <= BreedChallengeSim.COMBO_MAX[other],"grade %d combo stays within its limit"%other)
		longest.append(best)
	check(longest[4] >= 3,"mythical chains three skills (got %d)"%longest[4])
	check(longest[3] >= 2,"epic chains two skills (got %d)"%longest[3])
	check_eq(longest[0],0)   # 커먼: 기술 없음


## 커먼·언커먼은 대시·순간이동 없음, 레어는 대시만, 에픽부터 전부
func test_skills_by_grade() -> void:
	var seen := [{},{},{},{},{}]
	for other in 5:
		for seed_value in 12:
			var sim := BreedChallengeSim.new(0,other,"skills-%d-%d"%[other,seed_value])
			for tick in 1800:
				sim.advance(1.0/60,sim.bar<sim.face)
				if sim.state not in [BreedChallengeSim.State.READY,BreedChallengeSim.State.PLAYING]: break
				if sim.skill != "": seen[other][sim.skill] = true
	for g in 2:
		check(not seen[g].has("dash") and not seen[g].has("teleport"),"grade %d never dashes or teleports"%g)
	check(seen[2].keys() == ["dash"] or seen[2].is_empty(),"rare only dashes (got %s)"%str(seen[2].keys()))
	check(seen[4].has("dash") and seen[4].has("teleport"),"mythical uses dash and teleport")


func test_every_neighbor_has_every_grade() -> void:
	var g := GameState.new(GameState.MemoryStorage.new())
	g.new_game()
	for round in 2:
		var seen := {}
		for i in g.npcs.size():
			var list: Array = g.npcs[i]["cats"]
			# 이웃마다 4마리: 이웃마다 한 등급씩 빠지고, 빠진 등급은 다른 이웃이 가짐
			check_eq(list.map(func(id): return g.cat(id)["grade"]), GameState.npc_grades(i), "neighbor %d has its grades" % i)
			for id in list: seen["%d%s" % [g.cat(id)["grade"], g.cat(id)["sex"]]] = true
		for grade in 5:
			for sex in ["M", "F"]: check(seen.has("%d%s" % [grade, sex]), "grade %d %s is in the village" % [grade, sex])
		var old := g.snapshot().duplicate(true)
		old.erase("npcAllGrades")
		old.erase("npcFourCats")
		for n in old["npcs"]: n["cats"] = n["cats"].slice(0, 2)
		check_eq(g.import_save(JSON.stringify(old)), "", "old save loads")


func test_exhibition_economy_numbers() -> void:
	var previous := Params.exhibition
	Params.exhibition = true
	var mem := GameState.MemoryStorage.new()
	var g := GameState.new(mem)
	g.new_game()
	check_eq(g.coins, 500.0)
	check_eq(g.pen_status()["capacity"], 10)
	check_eq(Params.pen_levels().size(), 8)
	check_eq(Params.pen_levels()[7]["capacity"], 32)
	check_eq(Params.income_per_hour_base(0), 600.0)
	check_eq(Params.sell_base(2, false), 240.0)
	check_eq(Params.sell_base(0, true), 960.0)
	check_eq(Params.shop_breed_mult(), 0.4)
	check_eq(Params.dex_reward(3, false), 80)
	check_eq(Params.care_cooldown_ms(), 20000.0)
	check_eq(Params.shop_reroll_cost(), 100)
	check_eq(Params.bonus_row(4)[0], 0.269)
	check_eq(Params.income_text(360.0), "6냥 / 분")
	Params.exhibition = false
	check_eq(Params.start_coins(), Params.START_COINS)
	check_eq(Params.pen_levels()[0]["capacity"], 6)
	check_eq(Params.shop_reroll_cost(), 5)
	check_eq(Params.income_text(4.0), "4냥 / 시간")
	Params.exhibition = previous
