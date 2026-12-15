extends "res://tests/test_case.gd"
## 맵 배치(map-layout.json)·지형·배경 에셋·모델 고양이 털색 (웹 map-layout.js · terrain.js · props.js · model-cat.js)


func test_pen_upgrade_requires_home_sign_proximity() -> void:
	var world := WorldView.new()
	world.player = Node3D.new()
	world.pens["mine"] = {"maxX": 25.4, "gate": Vector2(21.3, 8.3)}
	world.pen_upgrade_anchor = Vector3(19.43, 1.296, 8.58)
	world.player.position = Vector3(19.43, 0, 9.58)
	check(world.at_gate(), "집 팻말 앞에서 확장 가능")
	world.player.position = Vector3(25.4, 0, 9.3)
	check(not world.at_gate(), "기존 수풀 위치에서는 표시하지 않음")
	world.player.position = Vector3(19.43, 0, 12)
	check(not world.at_gate(), "팻말에서 멀어지면 숨김")
	world.player.free()
	world.free()


func test_layout_file_loads() -> void:
	var L := MapLayout.current()
	for id in MapLayout.PLACE_IDS:
		check(L["places"].has(id), "장소 누락: " + id)
	check(L["props"].size() > 300, "배경 에셋 배치 수")
	check(not L["roads"].is_empty(), "곡선 흙길")
	check(L.has("terrain") and L["terrain"]["lines"].size() == 3, "계단식 지형 경계선 3개")
	check_eq(L["places"]["home"].get("style"), "garden", "우리집 둥근 마당")
	check_eq(L["places"]["neighbors"]["slots"].size(), 5, "이웃 집 5자리")
	check_eq(L["places"]["dex"].get("model"), "book_library_hut", "도서관 에셋")
	check_eq(L.get("ground", {}).get("grass"), "grass_soft.png", "잔디 텍스처")


func test_layout_normalize_is_safe() -> void:
	var base := MapLayout.normalize(null)
	check_eq(base["places"]["home"], {"x": -9.0, "z": 2.0}, "기본 배치")
	var odd := MapLayout.normalize({"places": {"home": {"x": "5", "z": null, "style": "garden", "gw": 99}}, "props": [{"asset": 3}, {"asset": "fir_tree", "s": 50}],
		"plazas": [{"x": 1, "z": 2, "r": 0.1, "kind": "lava"}], "ground": {"grass": "../evil.png"}})
	check_eq(odd["places"]["home"]["x"], 5.0, "숫자 문자열")
	check_eq(odd["places"]["home"]["z"], 2.0, "빈 값은 기본값")
	check_eq(odd["places"]["home"]["gw"], 40.0, "마당 크기 상한")
	check_eq(odd["props"].size(), 1, "이름 없는 에셋은 버림")
	check_eq(odd["props"][0]["s"], 10.0, "크기 상한")
	check_eq(odd["plazas"][0]["kind"], "sand", "모르는 바닥 종류")
	check_eq(odd["plazas"][0]["r"], 0.5, "반지름 하한")
	check(not odd["ground"].has("grass"), "경로가 들어간 텍스처 이름은 버림")


func test_terrain_levels_and_stairs() -> void:
	var t := Terrain.make(MapLayout.current()["terrain"])
	check(t.enabled, "지형 켜짐")
	check_near(t.height(0, -33), 3.888, 0.001, "맨 위층")
	check_near(t.height(0, -20), 2.592, 0.001, "둘째 층")
	check_near(t.height(0, 0), 1.296, 0.001, "광장 층")
	check_near(t.height(0, 25), 0.0, 0.001, "맨 아래층")
	# 계단 자리(x=3)는 경계(z≈13.6)를 1.6 반폭 비탈로, 축대 자리(x=-20)는 0.28 반폭 절벽으로 이어짐
	var line_z := 13.6 + (14.2 - 13.6) * 3.0 / 8.0
	check(t.height(3, line_z - 1.0) < 1.296 - 0.05, "계단 비탈은 미리 내려감")
	check_near(t.height(-30, 9.6 - 1.0), 1.296, 0.001, "절벽 위는 평평")
	check_near(Terrain.make(null).height(5, 5), 0.0, 0.0, "지형 없음")


func test_prop_scale_and_colliders() -> void:
	check_near(Props.asset_scale("fir_tree"), 2.4 * 0.85, 1e-6, "나무 분류 배율")
	check_near(Props.asset_scale("red_hip_cottage"), 2.4, 1e-6, "건물 배율")
	var trunk = Props.collider({"asset": "apple_tree", "x": 1.0, "z": 2.0, "s": 1.0})
	check(trunk != null, "줄기 충돌")
	if trunk != null:
		check_near(trunk[1] - trunk[0], 2 * 0.16 * Props.asset_scale("apple_tree"), 1e-6, "줄기 폭")
	check_eq(Props.collider({"asset": "tall_grass_clump", "x": 0.0, "z": 0.0}), null, "풀은 통과")
	var house = Props.collider({"asset": "red_hip_cottage", "x": 0.0, "z": 0.0, "ry": PI / 2}, true)
	var e := Props.entry("red_hip_cottage")
	check_near(house[1] - house[0], (e["bbox"]["max"][2] - e["bbox"]["min"][2]) * 2.4, 1e-4, "90도 돌린 집 폭")


func test_map_point_covers_village() -> void:
	var b := MapLayout.MAP_BOUNDS
	for p in [Vector2(b["minX"], b["minZ"]), Vector2(b["maxX"], b["maxZ"])]:
		var m := Locations.map_point(p)
		check(m.x > 0 and m.x < 600 and m.y > 0 and m.y < 370, "지도 안: %s" % p)
	check_near(Locations.map_point(Vector2(-42, -36)).x, 0.0, 1e-4, "왼쪽 위 = 여백 2")


func test_model_cat_coat_names() -> void:
	check_eq(ModelCat.coat_name({"ph": {"base": "lilac", "bicolor": true}}), "lilac_bicolor", "바이컬러")
	check_eq(ModelCat.coat_name({"ph": {"base": "black", "bicolor": false}}), "black", "단색")
	for base in ["black", "blue", "chocolate", "lilac"]:
		for bi in [false, true]:
			check(ModelCat.coat_texture(ModelCat.coat_name({"ph": {"base": base, "bicolor": bi}})) != null, "털색 텍스처: %s %s" % [base, bi])


func test_navigation_index_matches_full_scan() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var obstacles := []
	for i in 120:
		var x := rng.randf_range(-35, 35)
		var z := rng.randf_range(-30, 22)
		obstacles.append([x, x + rng.randf_range(0.3, 4), z, z + rng.randf_range(0.3, 4)])
	var found := 0
	for i in 15:
		var a := Vector2(rng.randf_range(-38, 38), rng.randf_range(-32, 25))
		var b := Vector2(rng.randf_range(-38, 38), rng.randf_range(-32, 25))
		var path := Navigation.find_path(a, b, obstacles, MapLayout.MAP_BOUNDS)
		if path.is_empty():
			continue
		found += 1
		var prev := a
		for q in path:
			check(Navigation.segment_clear(prev, q, obstacles), "경로가 장애물을 지나감")
			prev = q
		check_eq(path[path.size() - 1], b, "도착점")
	check(found > 5, "대부분 길을 찾음")


func test_terrain_grid_matches_height() -> void:
	var t := Terrain.make(MapLayout.current()["terrain"])
	var grid := t.height_grid(-85.0, -65.0, 0.5, 340, 260)
	var worst := 0.0
	for iz in range(0, 261, 3):
		for ix in range(0, 341, 3):
			worst = maxf(worst, absf(grid[iz * 341 + ix] - t.height(-85.0 + ix * 0.5, -65.0 + iz * 0.5)))
	check(worst < 1e-5, "격자 높이 = height() (최대 차 %f)" % worst)


func test_museum_signs_leave_the_front_corridor_open() -> void:
	var obstacles := []
	for prop in MapLayout.current()["props"]:
		if prop["asset"] in ["chalkboard_sign","signpost"]:
			var box = Props.collider(prop)
			if box != null: obstacles.append(box)
	check(Navigation.segment_clear(Vector2(-2,2),Vector2(-2,-1.2),obstacles,0.42),"Museum front corridor must not be blocked by signboards")
func test_ambient_named_pivots_survive_prop_loading() -> void:
	for pair in [["wooden_windmill","blades"],["sign_hanging","swing"],["cat_weathervane","vane"],["pastel_pinwheel","pinwheel"]]:
		var object := Props.make({"asset":pair[0]})
		check(object != null, "동적 배경 에셋 로드: "+pair[0])
		if object:
			check(object.find_child(pair[1],true,false) != null,"회전축 보존: "+pair[1])
			object.free()


func test_mushroom_proximity_spring_recovers_without_drift() -> void:
	var ambient := WorldAmbient.new()
	ambient.scan = 1000
	var mushroom := Node3D.new()
	mushroom.set_meta("prop",{"asset":"mushroom_red"})
	mushroom.scale = Vector3.ONE*2
	ambient.set_props([mushroom])
	for i in 120: ambient.update(1.0/60,i/60.0,Vector3.ZERO)
	check(absf(mushroom.scale.y-1.4)<.01,"근접 시 높이 30% 눌림")
	check(absf(mushroom.scale.x-2.32)<.01,"근접 시 너비 16% 증가")
	for i in 120: ambient.update(1.0/60,2+i/60.0,Vector3(10,0,10))
	check(mushroom.scale.distance_to(Vector3.ONE*2)<.01,"멀어지면 원래 크기로 복원")
	check_eq(mushroom.position,Vector3.ZERO,"상호작용이 배치 좌표를 바꾸지 않음")
	ambient.free()
	mushroom.free()


func test_chimney_scan_does_not_duplicate_nested_asset_roots() -> void:
	var scene := Node3D.new()
	var ambient := WorldAmbient.new()
	scene.add_child(ambient)
	var house := Node3D.new()
	house.name = "red_hip_cottage"
	var imported := Node3D.new()
	imported.name = "red_hip_cottage"
	house.add_child(imported)
	scene.add_child(house)
	ambient._scan_houses(scene)
	ambient._scan_houses(scene)
	check_eq(ambient.chimneys.size(),1,"중첩 루트와 반복 스캔에도 굴뚝은 하나")
	check_eq(ambient.chimneys[0]["puffs"].size(),7,"굴뚝마다 연기 일곱 덩이만 유지")
	scene.free()


func test_rotated_building_empty_corners_are_walkable() -> void:
	var box := [-3.0,3.0,-3.0,3.0,Vector2.ZERO,PI/4,[-3.0,3.0,-1.0,1.0]]
	check(Navigation.segment_clear(Vector2(2,2),Vector2(2.2,2),[box]),"회전 건물 바깥의 빈 모서리를 통과")
	check(not Navigation.segment_clear(Vector2(2,-2),Vector2(2,-2),[box]),"실제 건물 벽은 계속 막음")
	var world := WorldView.new()
	world.player = Node3D.new()
	world.player.position = Vector3(2,0,2)
	world.colliders = [box]
	world._try_move(.1,0)
	check(absf(world.player.position.x-2.1)<.001,"직접 이동과 길찾기에 같은 회전 충돌 적용")
	world.player.free()
	world.free()


func test_stationary_zone_cache_keeps_arrival_and_reentry_events() -> void:
	var world := WorldView.new()
	world.player = Node3D.new()
	world.zones = [{"id":"dex","x":0.0,"z":0.0,"r":1.9}]
	var events := []
	world.hooks = {"on_zone":func(id,_clicked): events.append("zone:"+id),"on_arrive":func(id): events.append("arrive:"+id)}
	world.check_zones()
	var first_count := events.size()
	for i in 10: world.check_zones()
	check_eq(events.size(),first_count,"정지 중 같은 장소 이벤트를 중복 발생시키지 않음")
	world.destination = "dex"
	world.check_zones()
	check(events.has("arrive:dex"),"정지 중 새 목적지 도착도 처리")
	world.player.position.x = 5
	world.check_zones()
	world.player.position.x = 0
	world.check_zones()
	check(events.size()>first_count+1,"장소에서 나갔다 재진입하면 다시 동작")
	world.player.free()
	world.free()


func test_ambient_house_registration_handles_rebuilds() -> void:
	var scene := Node3D.new()
	var ambient := WorldAmbient.new()
	scene.add_child(ambient)
	var old_house := Node3D.new()
	old_house.name = "red_hip_cottage"
	scene.add_child(old_house)
	ambient.register_house(old_house)
	ambient.register_house(old_house)
	check_eq(ambient.chimneys.size(),1,"등록이 중복돼도 굴뚝은 하나")
	old_house.free()
	ambient._prune_houses()
	check_eq(ambient.chimneys.size(),0,"사라진 집 연기를 먼저 제거")
	var new_house := Node3D.new()
	new_house.name = "red_hip_cottage"
	scene.add_child(new_house)
	ambient.register_house(new_house)
	check_eq(ambient.chimneys.size(),1,"우리 재건 후 사라진 집의 연기 제거")
	check_eq(ambient.chimneys[0]["mouth"].get_parent(),new_house,"새 집 굴뚝으로 교체")
	scene.free()


func test_optimized_mushroom_matches_original_spring_across_frame_rates() -> void:
	var ambient := WorldAmbient.new()
	var mushroom := Node3D.new()
	mushroom.set_meta("prop",{"asset":"mushroom_red"})
	ambient.set_props([mushroom])
	var x := 0.0
	var velocity := 0.0
	for frame in 900:
		var dt: float = [1.0/120,1.0/60,1.0/30,.1][frame%4]
		var near := 1.0 if frame%300 < 100 else 0.0
		var steps := maxi(1,int(ceil(dt*120)))
		for i in steps:
			velocity += (-60*(x-near)-9*velocity)*dt/steps
			x += velocity*dt/steps
		ambient.update(dt,frame/60.0,Vector3.ZERO if near == 1 else Vector3(10,0,10))
		var original := Vector3(1+.16*x,1-.3*x,1+.16*x)
		check(mushroom.scale.distance_to(original)<.00001,"30/60/120fps와 느린 프레임에서 버섯 반응 유지")
	ambient.free()
	mushroom.free()


func test_noticeboard_drag_does_not_vote_and_passive_posters_do_nothing() -> void:
	var pan := NoticeboardPan.new()
	pan.size = Vector2(390,700)
	var surface := Control.new()
	pan.setup(surface,.62)
	pan._initial_position()
	var clicks := []
	pan.popular_pressed.connect(func(): clicks.append(true))
	var at := surface.position+NoticeboardPan.POPULAR.get_center()*.62
	pan._begin(0,at)
	pan._end(0,at)
	check_eq(clicks.size(),1,"인기 포스터 탭으로만 투표 화면 열기")
	pan._begin(0,at)
	pan._move(at+Vector2(-200,0))
	pan._end(0,at+Vector2(-200,0))
	check_eq(clicks.size(),1,"드래그 끝에서 투표 화면을 잘못 열지 않음")
	check(surface.position.x<=0 and surface.position.x>=pan.size.x-surface.size.x,"드래그 경계 유지")
	var passive := surface.position+Vector2(1318,700)*.62
	pan._begin(0,passive)
	pan._end(0,passive)
	check_eq(clicks.size(),1,"크리스마스 포스터는 안내 이미지로만 사용")
	# 건의 05: 기울어진 포스터도 그 모양대로 눌러 크게 보기
	var tex := PlaceholderTexture2D.new()
	pan.posters.append({"rect":Rect2(1225,735,240,310),"angle":deg_to_rad(12.0),"texture":tex})
	var opened := []
	pan.poster_pressed.connect(func(t): opened.append(t))
	var on_poster := surface.position+Rect2(1225,735,240,310).get_center()*.62
	pan._begin(0,on_poster)
	pan._end(0,on_poster)
	check_eq(opened.size(),1,"포스터 탭 → 크게 보기")
	check(pan.poster_at(Vector2(1225,735)) == null,"기울어진 포스터의 빈 모서리는 포스터가 아님")
	check_eq(clicks.size(),1,"포스터 탭은 투표 화면을 열지 않음")
	pan.free()


func test_rock_rounded_footprint_preserves_walkable_corners() -> void:
	var rock = Props.collider({"asset":"large_boulder","x":0.0,"z":0.0,"ry":PI/4})
	check_eq(rock[7],"ellipse")
	check(not Navigation.segment_clear(Vector2.ZERO,Vector2.ZERO,[rock],.1),"rock center stays solid")
	var corner := Vector2(rock[1]-.03,rock[3]-.03)
	check(Navigation.segment_clear(corner,corner,[rock],.1),"empty rotated corner is walkable")
	check(not Navigation.segment_clear(Vector2(-3,0),Vector2(3,0),[rock],.1),"cannot cross the rock")

func test_cat_body_spacing_allows_small_parts_but_not_body_stacking() -> void:
	var world := WorldView.new()
	var holder := Node3D.new()
	world.cat_objs["one"] = {"id":"one","holder":holder}
	check(not world.cat_body_clear(Vector2(.3,0),"two"),"body overlap rejected")
	check(world.cat_body_clear(Vector2(WorldView.CAT_SPACING + .05,0),"two"),"nearby cats and tails remain free")
	check(world.cat_body_clear(Vector2.ZERO,"one"),"self ignored")
	holder.free(); world.free()

func test_grandma_tea_front_reaches_neighbor_houses() -> void:
	var props: Array = MapLayout.current()["props"]
	var obstacles := []
	for prop in props:
		var box = Props.collider(prop)
		if box != null: obstacles.append(box)
	var tea: Dictionary = props.filter(func(p): return p["asset"] == "grandma_tea_set")[0]
	var bounds := {"minX": -40.0, "maxX": 40.0, "minZ": -34.0, "maxZ": 27.0}
	for start in [Vector2(tea["x"]+1.2, tea["z"]+2.2), Vector2(tea["x"], tea["z"]+2.6)]:
		for slot in MapLayout.current()["places"]["neighbors"]["slots"]:
			var path := Navigation.find_path(start, Vector2(slot["x"], slot["z"]+6.0), obstacles, bounds)
			check(not path.is_empty(), "할머니 다과상 앞에서 이웃집까지 길이 막히지 않음")


func test_walking_cats_pass_through_each_other_but_not_pen_cats() -> void:
	var world := WorldView.new()
	var a := WorldActivities.new()
	a.world = world
	var h1 := Node3D.new()
	var h2 := Node3D.new()
	world.cat_objs["one"] = {"id":"one","holder":h1}
	world.cat_objs["two"] = {"id":"two","holder":h2}
	a.followers.assign(["one","two"])
	check(a._walker_body_clear(Vector2(.2,0),"one"),"산책 고양이끼리는 통과")
	a.followers.assign(["one"])
	check(not a._walker_body_clear(Vector2(.2,0),"one"),"우리 안 고양이와는 부딪힘")
	h1.free(); h2.free(); a.free(); world.free()


func test_plaza_bench_back_path_is_walkable() -> void:
	var obstacles := []
	for prop in MapLayout.current()["props"]:
		var box = Props.collider(prop)
		if box != null: obstacles.append(box)
	var bounds := {"minX": -40.0, "maxX": 40.0, "minZ": -34.0, "maxZ": 27.0}
	# 맵 편집기 12/8 배치: 광장 반지름 10.5, 서쪽 벤치 (-4.74, 9.87) · 동쪽 화단 (5.2, 10.06) · 동쪽 벤치 (7.34, 8.28)
	var behind := Vector2(-6.54, 9.27)
	check(Navigation.segment_clear(behind, behind, obstacles), "광장 벤치 뒤 통로가 비어 있음")
	check(not Navigation.find_path(behind, Vector2(2.0, 9.0), obstacles, bounds).is_empty(), "벤치 뒤에서 광장으로 나갈 수 있음")
	# 벤치와 비스듬한 돌담 사이 틈: 돌린 AABB가 아니라 자기 방향 직사각형으로 막아서 지나갈 수 있음
	check(Navigation.segment_clear(behind, behind, obstacles, 0.4), "벤치와 돌담 사이 틈이 비어 있음")
	check(not Navigation.segment_clear(Vector2(-4.74, 9.87), Vector2(-4.74, 9.87), obstacles, 0.4), "벤치 자리는 여전히 막힘")
	# 동쪽 화분 아래 ~ 돌담 사이: 화분도 자기 방향 직사각형으로 막아서 사람·산책 고양이 모두 지나감
	var east := Vector2(5.6, 10.86)
	for r in [0.4, 0.42]:
		check(Navigation.segment_clear(east, east, obstacles, r), "동쪽 화분 아래 빈자리 (반지름 %.2f)" % r)
	check(not Navigation.find_path(east, Vector2(9.14, 8.08), obstacles, bounds).is_empty(), "화분 아래에서 벤치 옆으로 이어짐")
	check(not Navigation.segment_clear(Vector2(5.2, 10.06), Vector2(5.2, 10.06), obstacles, 0.4), "화분 자리는 여전히 막힘")


func test_map_house_names_and_explicit_bench_prompt() -> void:
	var map := VillageMapView.new()
	map.npcs = [{"id":"n1","name":"지우"}]
	check_eq(map._label_text("npc:n1"),"지우의 집")
	map.free()
	var world := WorldView.new()
	world.player = Node3D.new()
	world.player.position = Vector3(0,0,1.2)
	var a := WorldActivities.new()
	a.world = world
	var bench := Node3D.new()
	a.benches.append(bench)
	a._scan_action()
	check_eq(a.interaction.get("action"),"의자 앉기")
	check(a.seated == null,"proximity shows prompt without seating")
	world.player.free(); bench.free(); a.free(); world.free()


func test_flower_duplicate_faces_are_removed_without_losing_geometry() -> void:
	var root := Node3D.new()
	var flower := MeshInstance3D.new()
	flower.name = "Flowers"
	var mesh := ArrayMesh.new()
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO,Vector3.RIGHT,Vector3.UP])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,2,1,0])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	flower.mesh = mesh; root.add_child(flower)
	Props._dedupe_flower_faces(root)
	check_eq(flower.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size(),3,"only the coincident duplicate is removed")
	check_eq(flower.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size(),3,"petal vertices are preserved")
	root.free()


func test_winner_royal_presentation_preserves_owned_cat_data() -> void:
	var cat := CatEngine.create_founder("royal-look",{"birthTime":0.0})
	var original := cat.duplicate(true)
	var dressed := CrownModel.winner_look(cat)
	check_eq(dressed["costume"],"crown")
	check(ModelCat.model_path(dressed).contains("crown"),"winner uses the existing king skin")
	check_eq(dressed["genome"],original["genome"])
	check_eq(cat,original,"presentation cannot overwrite owned cat data")
	var crown := CrownModel.build()
	var metal := crown.get_child(0) as MeshInstance3D
	check_eq(metal.material_override.shading_mode,BaseMaterial3D.SHADING_MODE_UNSHADED)
	check_eq(metal.get_child_count(),1,"crown has an outline")
	crown.free()
