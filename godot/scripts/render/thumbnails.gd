class_name Thumbnails
extends Node
## 웹 stage.js thumbnail(): 오프스크린에서 고양이를 찍어 카드·도감 이미지로 쓴다.
## 요청 즉시 빈 ImageTexture를 돌려주고, 렌더가 끝나면 같은 텍스처 내용을 채운다.

static var instance: Thumbnails

var _vp: SubViewport
var _cam: Camera3D
var _cache := {}
var _body_bounds := {}
var _hero_cam := {}
var _queue: Array = []
var _busy := false


func _ready() -> void:
	instance = self
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.size = Vector2i(180, 180)
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_cam = Camera3D.new()
	_cam.fov = 30
	_cam.near = 0.1
	_cam.far = 50
	_vp.add_child(_cam)
	_cam.look_at_from_position(Vector3(0, 1.6, 5.6), Vector3(0, 0.95, 0))


static func key_of(cat: Dictionary, size: int) -> String:
	return "%s|%s|%s|%s|%d" % [cat["seed"], cat["catalogId"], ModelCat.model_path(cat) + "|" + ModelCat.coat_name(cat), "b" if cat.get("personality") == null else str(cat["personality"]), size]


static func get_texture(cat: Dictionary, size := 180) -> Texture2D:
	return instance._request(cat, size)


static func get_showcase_texture(cat: Dictionary, size := 900) -> Texture2D:
	return instance._request(cat,size,false,"hero")


static func get_portrait(cat: Dictionary, size := 256) -> Texture2D:
	return instance._request(cat, size, true)


static func get_crowned_portrait(cat: Dictionary,size := 384,solid := false) -> Texture2D:
	return instance._request(CrownModel.winner_look(cat),size,true,"poster" if solid else "crowned")


static func get_bust_texture(cat: Dictionary, size := 384) -> Texture2D:
	return instance._request(cat,size,true,"bust")


## 상세보기 큰 사진(hero)을 찍은 최종 카메라 크기 — 아직 안 찍었으면 0
static func hero_camera_size(cat: Dictionary, size := 900) -> float:
	return float(instance._hero_cam.get(key_of(cat, size), 0.0))


static func body_bounds(cat: Dictionary, size := 900) -> Rect2:
	return instance._body_bounds.get(key_of(cat, size)+"|hero", Rect2(0.18, 0.1, 0.64, 0.82))


## Duplicate per-instance materials so previews never alter world cats.
static func studio_materials(model: Node3D, cat: Dictionary = {}) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		for surface in mi.mesh.get_surface_count():
			var src = mi.get_surface_override_material(surface)
			if not src is ShaderMaterial or src.resource_name == "outline": continue
			var mat := ShaderMaterial.new()
			# 월드에서 양면으로 그리는 스킨 부품(선글라스 알·망토·턱받침 등)은 상세보기에서도 양면으로: 한쪽 면이 사라지지 않게
			var double_sided: bool = src.shader != null and src.shader.code.contains("cull_disabled")
			mat.shader = preload("res://shaders/portrait_double.gdshader") if double_sided else preload("res://shaders/portrait.gdshader")
			mat.resource_name = src.resource_name
			for key in ["albedo", "use_map", "map", "use_vertex_color", "alpha_test"]:
				var value = src.get_shader_parameter(key)
				if value != null: mat.set_shader_parameter(key, value)
			mi.set_surface_override_material(surface, mat)


## 이웃 NPC 얼굴(상반신) 이미지: 실제 월드의 NPC 모델(HumanModel.build_npc(i))을 찍는다. 미소 짓는 얼굴로
static func get_npc_texture(index: int, size := 128) -> Texture2D:
	var key := "npc|%d|%d" % [index, size]
	if instance._cache.has(key):
		return instance._cache[key]
	var tex := ImageTexture.create_from_image(Image.create(size, size, false, Image.FORMAT_RGBA8))
	instance._cache[key] = tex
	instance._queue.append({"npc": index, "size": size, "tex": tex})
	if not instance._busy:
		instance._pump()
	return tex


func _request(cat: Dictionary, size: int, portrait := false, view := "body") -> Texture2D:
	var key := key_of(cat, size) + ("|face|"+view if portrait else "|"+view)
	if _cache.has(key):
		return _cache[key]
	var tex := ImageTexture.create_from_image(Image.create(size, size, false, Image.FORMAT_RGBA8))
	_cache[key] = tex
	_queue.append({"cat": cat.duplicate(true), "size": size, "tex": tex, "portrait": portrait, "view": view})
	if _cache.size() > 400:
		_cache.erase(_cache.keys()[0])
	if not _busy:
		_pump()
	return tex


func _pump() -> void:
	_busy = true
	while not _queue.is_empty():
		var job: Dictionary = _queue.pop_front()
		var model: Node3D
		if job.has("npc"):
			model = _npc_model(job["npc"])
			if model == null:
				continue
		else:
			model = CatModel.build(job["cat"])
			model.rotation.y = 0.0 if job.get("portrait",false) else (0.68 if job.get("view","")=="hero" else -0.55)
			if model is ModelCat and model.anim:
				model.anim.stop()
				model.anim.play(model._clip("idle"))
				model.anim.advance(0.15)
				if job.get("portrait",false):
					# 얼굴 사진에는 꼬리가 얼굴 뒤로 비치지 않게: 동작을 멈추고 꼬리 뿌리를 접어 몸 속에 숨긴다
					model.anim.pause()
					var tail_skeleton := model.find_child("Skeleton3D",true,false) as Skeleton3D
					var tail_bone := tail_skeleton.find_bone("tail1") if tail_skeleton else -1
					if tail_bone >= 0: tail_skeleton.set_bone_pose_scale(tail_bone, Vector3.ONE*0.001)
			studio_materials(model,job["cat"])
			_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			var baby: bool = job["cat"].get("personality") == null
			var face: bool = job.get("portrait", false)
			# Extra head room for ears, chubby heads, and accessories.
			var target := Vector3(0, (0.92 if baby else 1.30) if face else (0.66 if baby else 0.94), 0.1)
			if face and job.get("view","") == "bust": target.y -= 0.15
			_cam.size = (1.15 if baby else 1.5) if face else (1.75 if baby else 2.12)
			_cam.look_at_from_position(target + Vector3(0, 0.18 if face else 0.65, 6), target)
		_vp.add_child(model)
		if job.get("view","") in ["crowned","poster"]:
			var existing_crown := model.find_child("Royal_Crown",true,false)
			if existing_crown is MeshInstance3D: existing_crown.visible = false
			var crown := CrownModel.build()
			model.add_child(crown)
			var skeleton := model.find_child("Skeleton3D",true,false) as Skeleton3D
			var bone := skeleton.find_bone("head") if skeleton else -1
			crown.position = Vector3(0,1.3,.1)
			if bone>=0: crown.position = model.to_local(skeleton.to_global(skeleton.get_bone_global_pose(bone).origin))+Vector3(0,.24,.08)
		if job.get("portrait",false) and job.has("cat"):
			var head := _portrait_frame(model,job["cat"])
			if head.size.length()>0:
				var target := head.get_center()
				var span := maxf(head.size.x,head.size.y)*1.4
				if job.get("view","") in ["crowned","poster"]: target.y += head.size.y*(.08 if job.get("view","")=="poster" else .15)
				_cam.size = span
				_cam.look_at_from_position(target+Vector3(0,.08,6),target)
		_vp.size = Vector2i(job["size"], job["size"])
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var img := _vp.get_texture().get_image()
		if job.has("cat") and not job.get("portrait",false):
			for attempt in 3:
				if not _needs_margin(img, job.get("portrait", false)): break
				_cam.size *= 1.14
				_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
				await RenderingServer.frame_post_draw
				img = _vp.get_texture().get_image()
		if job.has("cat") and job.get("view","") == "hero": _hero_cam[key_of(job["cat"], job["size"])] = _cam.size
		model.queue_free()
		if img != null and not img.is_empty():
			img.convert(Image.FORMAT_RGBA8)
			if job.has("cat"):
				if job.get("portrait", false):
					if job.get("view","") != "poster": _soft_portrait_edge(img,job.get("view","") == "bust")
				else:
					if job.get("view", "body") == "body": img = _trim_portrait(img)
					var bounds := img.get_used_rect()
					_body_bounds[key_of(job["cat"], job["size"])+"|"+job.get("view","body")] = Rect2(Vector2(bounds.position) / Vector2(img.get_size()), Vector2(bounds.size) / Vector2(img.get_size()))
			var texture: ImageTexture = job["tex"]
			# Reuse the existing GPU allocation whenever the rendered size is unchanged.
			if texture.get_width()==img.get_width() and texture.get_height()==img.get_height() and texture.get_format()==img.get_format():
				texture.update(img)
			else:
				texture.set_image(img)
	_busy = false


static var _head_frames := {}


func _portrait_frame(model: Node3D,cat: Dictionary) -> AABB:
	var plain := cat.duplicate(true)
	plain["costume"] = null
	plain["special"] = null
	var key := ModelCat.model_path(plain)
	if _head_frames.has(key): return _head_frames[key]
	if ModelCat.model_path(cat)==key:
		_head_frames[key] = _head_bounds(model)
	else:
		var reference := CatModel.build(plain)
		_vp.add_child(reference)
		if reference is ModelCat and reference.anim:
			reference.anim.stop()
			reference.anim.play(reference._clip("idle"))
			reference.anim.advance(.15)
		_head_frames[key] = _head_bounds(reference)
		reference.visible = false
		reference.queue_free()
	return _head_frames[key]


static func _head_bounds(model: Node3D) -> AABB:
	var result := AABB(); var first := true
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		if not str(mesh.name).to_lower().contains("rigged"): continue
		var skeleton := mesh.get_node_or_null(mesh.skeleton) as Skeleton3D
		if skeleton == null or mesh.skin == null: continue
		var head := skeleton.find_bone("head")
		if head<0: continue
		var transforms := []; var belongs := []
		for bind in mesh.skin.get_bind_count():
			var bone: int = mesh.skin.get_bind_bone(bind)
			if bone<0: bone = skeleton.find_bone(mesh.skin.get_bind_name(bind))
			transforms.append(skeleton.global_transform*skeleton.get_bone_global_pose(bone)*mesh.skin.get_bind_pose(bind))
			var ancestor := bone
			while ancestor>=0 and ancestor!=head: ancestor = skeleton.get_bone_parent(ancestor)
			belongs.append(ancestor==head)
		for surface in mesh.mesh.get_surface_count():
			var arrays: Array = mesh.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones = arrays[Mesh.ARRAY_BONES]; var weights = arrays[Mesh.ARRAY_WEIGHTS]
			if bones == null or bones.is_empty(): continue
			var influence: int = bones.size()/vertices.size()
			for index in vertices.size():
				var head_weight := 0.0; var point := Vector3.ZERO
				for k in influence:
					var offset := index*influence+k
					var bind: int = bones[offset]; var weight: float = weights[offset]
					if weight<=0: continue
					point += (transforms[bind]*vertices[index])*weight
					if belongs[bind]: head_weight += weight
				if head_weight<.5: continue
				result = AABB(point,Vector3.ZERO) if first else result.expand(point)
				first = false
	return result


func _needs_margin(img: Image, portrait: bool) -> bool:
	if img == null or img.is_empty(): return false
	var bounds := img.get_used_rect()
	var padding := maxi(3, int(img.get_width() * 0.025))
	return bounds.position.x < padding or bounds.position.y < padding or bounds.end.x > img.get_width()-padding or (not portrait and bounds.end.y > img.get_height()-padding)


func _trim_portrait(img: Image) -> Image:
	var bounds := img.get_used_rect()
	if bounds.size.x == 0: return img
	var side := maxi(bounds.size.x, bounds.size.y)
	var pad := maxi(6, int(side * 0.08))
	var center := Vector2(bounds.position) + Vector2(bounds.size) / 2
	var region := Rect2i(Vector2i(center - Vector2.ONE * (side/2.0 + pad)), Vector2i.ONE * (side + pad*2))
	var framed := Image.create(region.size.x, region.size.y, false, Image.FORMAT_RGBA8)
	var clipped := region.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	framed.blit_rect(img, clipped, clipped.position - region.position)
	framed.resize(img.get_width(),img.get_height(),Image.INTERPOLATE_LANCZOS)
	if OS.get_environment("NYANG_CAPTURE") != "":
		assert(not _needs_margin(framed, true), "Portrait ears and face need a transparent safety margin")
	return framed


## Fade only the chest edge; eyes and ears stay inside a fully opaque safe area.
func _soft_portrait_edge(img: Image, bust := false) -> void:
	var w := img.get_width()
	var bounds := img.get_used_rect()
	var start := img.get_height()*.84
	var end := img.get_height()*.97
	for y in range(int(start),img.get_height()):
		var alpha := 1.0-smoothstep(start,end,float(y))
		for x in w:
			var pixel := img.get_pixel(x,y)
			pixel.a *= alpha
			img.set_pixel(x,y,pixel)



func _npc_model(i: int) -> Node3D:
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = 1.18
	var h := HumanModel.build_npc(i)
	if h == null:
		h = HumanModel.build_legacy_npc(2 + i)
	if h == null:
		return null
	h.rotation.y = -0.08
	h._set_face(true)
	studio_materials(h)
	if h.anim:
		h.anim.advance(0.5)
	# 머리 높이: 모델 키(게임 단위) 기준으로 얼굴~어깨를 찍음
	var top := 0.0
	for mi in h.find_children("*", "MeshInstance3D", true, false):
		var bb: AABB = mi.global_transform * mi.get_aabb() if mi.is_inside_tree() else mi.get_aabb()
		top = maxf(top, bb.end.y)
	var height: float = h.npc_info.get("gameHeight", HumanModel.BASE_HEIGHT)
	var head_y := height * 0.86
	_cam.fov = 26
	_cam.look_at_from_position(Vector3(0, head_y + 0.04, 3), Vector3(0, head_y - 0.07, 0))
	return h
