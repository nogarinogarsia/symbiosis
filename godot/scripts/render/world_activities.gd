class_name WorldActivities
extends Node3D
## Walking companions and bench seating. Resource props remain decorative.
var world: WorldView
var game: GameState
var separate_keys := false   # 컴퓨터 화면: 의자(F)와 장소(E) 버튼이 따로
var followers: Array[String] = []
var returning := {}
var benches: Array[Node3D] = []
var interaction := {}
var trail: Array[Vector3] = []
var routes := {}
var seated: Node3D
var seat_slot := 0
var seat_cooldown := 0.0
var pending_seat := {}
var tea_seat: Node3D
var tea_approaching := false
## 할머니 의자에서 막 일어났으면, 한 번 멀어질 때까지 의자 안내를 다시 띄우지 않음 (일어나자마자 다시 앉혀지던 문제)
var tea_rest := false
## 할머니 의자에 앉았을 때 고양이들이 기다릴 빈 자리 (앉을 때 한 번 계산)
var wait_spots: Array[Vector3] = []
## 산책 고양이가 막혀 있던 시간(초). 오래 막히거나 너무 멀어지면 집사 뒤로 순간 이동
var stuck := {}
const CATCH_UP_DISTANCE := 9.0
const STUCK_SECONDS := 2.0

func pick_tea_chair(origin: Vector3, direction: Vector3) -> bool:
	if tea_seat == null or seated or seat_cooldown>0: return false
	var hit = AABB(Vector3(-.15,-.03,-.15),Vector3(.30,.62,.30)).intersects_ray(tea_seat.to_local(origin),tea_seat.global_transform.basis.inverse()*direction)
	if hit == null: return false
	world.stop_watching()
	world.cancel_journey()
	# Try the open sides too: the nearest free grid point can be trapped beside the table.
	for offset in [Vector3(0,0,-.65),Vector3(-.5,0,-.65),Vector3(.5,0,-.65),Vector3(-.9,0,-.85),Vector3(.9,0,-.85)]:
		var approach := tea_seat.to_global(offset)
		var free = Navigation.free_point(Vector2(approach.x,approach.z),world.colliders,WorldView.BOUNDS)
		if free != null and (world.player_xz().distance_to(free)<.5 or world.set_route(free)):
			pending_seat = {"bench":tea_seat,"slot":0,"point":free,"tea":true}
			break
	return true

func pick_bench(origin: Vector3, direction: Vector3) -> bool:
	if seated or seat_cooldown>0: return false
	var chosen: Node3D
	var nearest := INF
	var hit_local := Vector3.ZERO
	for bench in benches:
		# A slightly padded local box covers seat, arms and backrest.
		var local_origin := bench.to_local(origin)
		var local_direction := bench.global_transform.basis.inverse()*direction
		var hit = AABB(Vector3(-1.10,-.10,-.80),Vector3(2.20,1.70,1.65)).intersects_ray(local_origin,local_direction)
		if hit == null: continue
		var distance: float = origin.distance_to(bench.to_global(hit))
		if distance<nearest:
			nearest = distance
			chosen = bench
			hit_local = hit
	if chosen == null: return false
	world.stop_watching()
	world.cancel_journey()
	world.keys.clear()
	world.stick = Vector2.ZERO
	var slot := 0 if hit_local.x<0 else 1
	var approach := chosen.to_global(Vector3(-.35 if slot==0 else .35,0,1.4))
	var free = Navigation.free_point(Vector2(approach.x,approach.z),world.colliders,WorldView.BOUNDS)
	if free != null and world.set_route(free):
		pending_seat = {"bench":chosen,"slot":slot,"point":free}
	return true

func setup(owner_world: WorldView) -> void:
	world = owner_world
	game = GameState.current
	for object in world.prop_objects:
		if object.get_meta("prop",{}).get("asset","") == "grandma_tea_set":
			tea_seat = object.find_child("chair_guest",true,false)
		if object.get_meta("prop",{}).get("asset","") == "wood_slat_bench": benches.append(object)

func toggle_follow(id: String) -> bool:
	world._hook("on_sound",["follow"])
	if not game.mine.has(id) or not world.cat_objs.has(id): return false
	if followers.has(id):
		followers.erase(id)
		returning[id] = true
		return false
	followers.append(id)
	returning.erase(id)
	if trail.is_empty(): trail.append(world.player.position)
	# 우리 안에서 걸어 나오느라 늦지 않게 바로 집사 뒤에 나타남
	_place_behind_player(id, followers.size()-1)
	return true


## 집사 뒤 (i번째 자리) 가까운 빈 땅에 고양이를 놓음
func _place_behind_player(id: String, i: int) -> void:
	if not world.cat_objs.has(id): return
	var holder: Node3D = world.cat_objs[id]["holder"]
	var behind := world.player.position-Vector3(sin(world.player.rotation.y),0,cos(world.player.rotation.y))*(1.0+i*.8)
	var free = Navigation.free_point(Vector2(behind.x,behind.z),world.colliders,WorldView.BOUNDS)
	if free == null: return
	holder.position = Vector3(free.x,world.T(free.x,free.y),free.y)
	holder.rotation.y = world.player.rotation.y
	routes.erase(id)
	stuck.erase(id)

func interact() -> bool:
	if seated:
		stand_up()
		return true
	_scan_action()
	if interaction.get("kind","") != "bench": return false
	if interaction["bench"] == tea_seat:
		_walk_to_tea_seat(tea_seat)
	else:
		_sit_on(interaction["bench"],interaction["slot"])
	return true

func _scan_action() -> void:
	var next := {"action":"일어나기","kind":"seat"} if seated else {}
	if not seated and seat_cooldown <= 0:
		var nearest := 1.9
		for bench in benches:
			var local := bench.to_local(world.player.position)
			var distance := Vector2(local.x,local.z).distance_to(Vector2(clampf(local.x,-.7,.7),.5))
			if distance < nearest:
				nearest = distance
				next = {"action":"의자 앉기","kind":"bench","bench":bench,"slot":0 if local.x<0 else 1}
		if tea_seat != null and not tea_approaching:
			var front := tea_seat.to_global(Vector3(0,0,-.2))
			var tea_distance := Vector2(front.x,front.z).distance_to(world.player_xz())
			# 같은 버튼을 쓰던 때만: 일어난 뒤 멀어져야 다시 앉기. 컴퓨터는 앉기(F)·사랑방(E)이 따로라 바로 다시 앉을 수 있음
			if tea_rest and (separate_keys or tea_distance > 4.5): tea_rest = false
			# 컴퓨터: 할머니 의자(F)는 사랑방 열기(E)와 같은 범위에서만 → 두 버튼이 항상 같이 뜸
			var tea_near: bool = world.can_open("breed") if separate_keys else tea_distance<4.0
			if tea_near and not tea_rest:
				next = {"action":"의자 앉기","kind":"bench","bench":tea_seat,"slot":0}
	if next == interaction: return
	interaction = next
	world._hook("on_activity",[interaction])

func try_sit(at: Vector2) -> bool:
	if seated or seat_cooldown>0: return false
	for bench in benches:
		var local := bench.to_local(Vector3(at.x,bench.position.y,at.y))
		if absf(local.x)>1.08 or absf(local.z)>.82: continue
		_sit_on(bench,0 if local.x<0 else 1)
		return true
	return false

func _sit_on(bench: Node3D, slot: int) -> void:
	world._hook("on_sound",["sit"])
	seated = bench
	seat_slot = slot
	world.cancel_journey()
	world.keys.clear()
	world.stick = Vector2.ZERO
	world.player.position = seat_position(seat_slot)
	world.player.rotation.y = bench.global_rotation.y
	wait_spots = _find_wait_spots(maxi(1, followers.size())) if bench == tea_seat else []
	update_seated(0)
	_scan_action()

func seat_position(slot: int) -> Vector3:
	if seated == tea_seat: return seated.to_global(Vector3(0,.14,0))
	return seated.to_global(Vector3(-.35 if slot == 0 else .35,.42,.02))

func stand_up() -> void:
	world._hook("on_sound",["stand"])
	if not seated: return
	var exit_point := seated.to_global(Vector3(0,0,-.45) if seated == tea_seat else Vector3(-.35 if seat_slot == 0 else .35,0,.95))
	if seated != tea_seat and followers.size() == 1 and world.cat_objs.has(followers[0]):
		var cat_exit := seated.to_global(Vector3(.35 if seat_slot == 0 else -.35,0,1.25))
		var cat_free = Navigation.free_point(Vector2(cat_exit.x,cat_exit.z),world.colliders,WorldView.BOUNDS)
		if cat_free != null: world.cat_objs[followers[0]]["holder"].position = Vector3(cat_free.x,world.T(cat_free.x,cat_free.y),cat_free.y)
	var free = Navigation.free_point(Vector2(exit_point.x,exit_point.z),world.colliders,WorldView.BOUNDS)
	if free != null: world.player.position = Vector3(free.x,world.T(free.x,free.y),free.y)
	if world.player is HumanModel: world.player.leave_seat()
	if seated == tea_seat: tea_rest = true
	seated = null
	seat_cooldown = 1.0
	trail.clear()
	_scan_action()

func update_seated(_dt: float) -> void:
	world.player.position = seat_position(seat_slot)
	if world.player is HumanModel: world.player.sit_at(seat_position(seat_slot))


func update(dt: float,time: float) -> void:
	seat_cooldown = maxf(0,seat_cooldown-dt)
	if not pending_seat.is_empty():
		var bench: Node3D = pending_seat["bench"]
		if not is_instance_valid(bench): pending_seat = {}
		elif world.player_xz().distance_to(pending_seat["point"])<(.12 if pending_seat.get("tea",false) else .5):
			pending_seat = {}
			_scan_action()
		elif world.target == null and world.waypoints.is_empty(): pending_seat = {}
	_scan_action()
	if trail.is_empty() or trail[0].distance_to(world.player.position)>.12:
		trail.push_front(world.player.position)
		if trail.size()>600: trail.pop_back()
	followers.assign(followers.filter(func(id): return game.mine.has(id) and world.cat_objs.has(id)))
	for i in followers.size():
		var id: String = followers[i]
		var object: Dictionary = world.cat_objs[id]
		if seated and seated != tea_seat and followers.size() == 1:
			object["holder"].position = seat_position(1-seat_slot)+Vector3(0,.025,0)
			var toward: Vector3 = world.player.position-object["holder"].position
			object["holder"].rotation.y = atan2(toward.x,toward.z)
			object["root"].reaction = null
			object["root"].tick(time,"hide",false,dt)
			continue
		var goal := _trail_point((i+1)*1.4)
		if seated: goal = _seated_wait_point(i)
		else: goal += _spread_from_walkers(id,object["holder"].position)
		var before: Vector3 = object["holder"].position
		_move_cat(id,goal,dt,time)
		# 나무·풀에 걸려 낙오하거나 너무 멀어지면 집사 뒤로 순간 이동
		# 줄 뒤쪽 고양이는 원래 자리가 멀다 (1.4m 간격, 6번째 8.4m) → 자기 자리보다 더 떨어졌을 때만 순간 이동
		var far: bool = before.distance_to(world.player.position) > maxf(CATCH_UP_DISTANCE, (i+1)*1.4 + 5.0)
		var blocked: bool = before.distance_to(goal) > 2.0 and object["holder"].position.distance_to(before) < dt*.2
		stuck[id] = float(stuck.get(id,0.0))+dt if blocked else 0.0
		if not seated and (far or float(stuck[id]) > STUCK_SECONDS): _place_behind_player(id,i)
	var back := 0
	for id in returning.keys():
		if not world.cat_objs.has(id): returning.erase(id); continue
		var gate: Vector2 = world.pens["mine"]["gate"]
		# 고양이마다 문 안쪽 도착 자리를 다르게 (문 앞 교통 정체 방지)
		var lane := float(back % 5 - 2) * .8
		var row := 1.8 + float(back / 5) * .8
		back += 1
		var goal := Vector3(gate.x+lane,world.T(gate.x+lane,gate.y-row),gate.y-row)
		var holder: Node3D = world.cat_objs[id]["holder"]
		# 문 가까이 왔으면 기다리지 않고 바로 우리 안 자리로
		if Vector2(holder.position.x,holder.position.z).distance_to(gate) < 2.2:
			holder.position = goal
		else:
			_move_cat(id,goal,dt,time)
		if holder.position.distance_to(goal)<.6:
			world.cat_objs[id]["root"].walk_speed_scale = 1.0
			returning.erase(id)
			stuck.erase(id)

## 앉아 있는 동안 따라온 고양이가 기다릴 자리. 할머니 의자는 앞쪽이 -z라서 의자 앞 양옆에 줄 세움
## (예전엔 의자 뒤(+z)로 보내서 사랑방을 돌아 나무 사이에 숨었음). 막힌 자리면 가까운 빈 곳으로
func _seated_wait_point(i: int) -> Vector3:
	if seated == tea_seat and i < wait_spots.size(): return wait_spots[i]
	return seated.to_global(Vector3(0,0,1.4+i*.7))


## 의자 둘레에서 가까운 빈 땅부터, 서로 떨어진 자리를 고름 (의자 앞은 다과상이라 막혀 있음)
func _find_wait_spots(count: int) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	var center := Vector2(seated.global_position.x, seated.global_position.z)
	for r in [1.2, 1.6, 2.0, 2.5, 3.0]:
		for k in 16:
			if spots.size() >= count: return spots
			var q: Vector2 = center + Vector2.from_angle(TAU * k / 16.0) * r
			if q.x < WorldView.BOUNDS["minX"] or q.x > WorldView.BOUNDS["maxX"] or q.y < WorldView.BOUNDS["minZ"] or q.y > WorldView.BOUNDS["maxZ"]: continue
			if not Navigation.segment_clear(q, q, world.colliders, .42): continue
			var spaced := true
			for o in spots:
				if Vector2(o.x, o.z).distance_to(q) < .8: spaced = false
			if spaced: spots.append(Vector3(q.x, world.T(q.x, q.y), q.y))
	return spots


func _trail_point(distance: float) -> Vector3:
	for i in range(1,trail.size()):
		var length := trail[i-1].distance_to(trail[i])
		if length>=distance: return trail[i-1].lerp(trail[i],distance/maxf(length,.001))
		distance -= length
	return trail.back()-Vector3(sin(world.player.rotation.y),0,cos(world.player.rotation.y))*distance

func _move_cat(id: String,goal: Vector3,dt: float,time: float) -> void:
	var object: Dictionary = world.cat_objs[id]
	var holder: Node3D = object["holder"]
	var start := Vector2(holder.position.x,holder.position.z)
	# Pen AI can rest cats inside the navigation padding of a prop. A* frees
	# its start internally; apply that same correction to the actual holder.
	if not Navigation.segment_clear(start,start,world.colliders,.3):
		var free = Navigation.free_point(start,world.colliders,WorldView.BOUNDS)
		if free != null:
			start = free
			holder.position = Vector3(start.x,world.stand_y(start.x,start.y),start.y)
	var end := Vector2(goal.x,goal.z)
	if not Navigation.segment_clear(start,end,world.colliders,.3):
		var route: Dictionary = routes.get(id,{"at":-100.0,"points":[]})
		if time-route["at"]>1.2:
			route = {"at":time,"points":Navigation.find_path(start,end,world.colliders,WorldView.BOUNDS)}
			routes[id] = route
		while not route["points"].is_empty() and start.distance_to(route["points"][0])<.2: route["points"].pop_front()
		if not route["points"].is_empty(): end = route["points"][0]
		else: end = start
	var direction := end-start
	var moving := direction.length()>.16
	if moving:
		var pace := WorldView.PLAYER_SPEED+clampf(direction.length()-.5,0,2.0)*.5
		var point := start.move_toward(end,dt*pace)
		if Navigation.segment_clear(start,point,world.colliders,.3) and _walker_body_clear(point,id):
			var cy: float = world.stand_y(point.x,point.y)
			holder.position = Vector3(point.x,lerpf(holder.position.y,cy,minf(1,dt*14)) if world.near_stair(point.x,point.y) else cy,point.y)
			holder.rotation.y = lerp_angle(holder.rotation.y,atan2(direction.x,direction.y),minf(1,dt*10))
	var actual_speed := Vector2(holder.position.x,holder.position.z).distance_to(start)/maxf(dt,.001)
	moving = actual_speed>.05
	object["root"].walk_speed_scale = clampf(actual_speed/WorldView.PLAYER_SPEED*1.8,1.0,2.4) if moving else 1.0
	object["root"].tick(time,"idle",moving,dt)

## 다른 산책 고양이와 겹쳐 있으면 살짝 옆으로 비킬 만큼의 목표 보정
func _spread_from_walkers(id: String, at: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for other_id in followers:
		if other_id == id or not world.cat_objs.has(other_id): continue
		var d: Vector3 = at-world.cat_objs[other_id]["holder"].position
		d.y = 0
		if d.length() < .6: push += (d.normalized() if d.length() > .01 else Vector3.RIGHT)*(.6-d.length())
	return push

## 산책·귀가 중인 고양이끼리는 서로 통과 (180도 돌 때 앞 고양이에 막혀 끌려가던 문제). 우리 안 고양이와만 부딪힘
func _walker_body_clear(point: Vector2, id: String) -> bool:
	for other in world.cat_objs.values():
		var other_id: String = other["id"]
		if other_id == id or followers.has(other_id) or returning.has(other_id): continue
		var h: Node3D = other["holder"]
		if point.distance_squared_to(Vector2(h.position.x,h.position.z)) < .68*.68: return false
	return true

func _open_seated_menu(chair: Node3D) -> void:
	await get_tree().create_timer(.4).timeout
	if seated == chair: world._hook("on_matchmaker_seated",[])

func _walk_to_tea_seat(chair: Node3D) -> void:
	tea_approaching = true
	world.cancel_journey()
	var front := chair.to_global(Vector3(0,0,-.20))
	front.y = world.T(front.x,front.z)
	var direction := front-world.player.position
	world.player.rotation.y = atan2(direction.x,direction.z)
	var approach := create_tween()
	approach.tween_property(world.player,"position",front,.35)
	await approach.finished
	_sit_on(chair,0)
	tea_approaching = false
	_open_seated_menu(chair)
