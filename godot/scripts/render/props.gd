class_name Props
extends RefCounted
## 웹 props.js: 배경 에셋(assets/web/models/props/*.glb) 불러오기 · 툰 재질 교체 · 충돌 영역 계산

const BASE := "res://assets/web/models/props/"
## Blender 1m → 게임 단위. 게임 세계는 캐릭터·고양이가 크게 과장되어 있어(집사 키 ≈ 2.4) 실제 크기 그대로면 작아 보임.
const WORLD_SCALE := 2.4
## 분류별 기본 크기 배율 (Blender 파일은 그대로, 게임에서만)
const CATEGORY_SCALE := {"furniture": 0.6, "prop": 0.6, "nature": 0.85}

static var _catalog = null          # Array
static var _catalog_by_id := {}
static var _templates := {}         # id -> Node3D (툰 재질로 바꾼 원본, 복제해서 씀)


static func catalog() -> Array:
	if _catalog == null:
		_catalog = []
		var path := BASE + "catalog.json"
		if FileAccess.file_exists(path):
			var data = JSON.parse_string(FileAccess.get_file_as_string(path))
			if data is Dictionary:
				_catalog = data.get("assets", [])
		# theme 이 붙은 에셋(크리스마스 고양이 눈사람 등)은 그 테마 맵에서만 씀
		_catalog = _catalog.filter(func(a): return not a.has("theme") or a["theme"] == Params.MAP_THEME)
		for asset in _catalog: _catalog_by_id[asset["id"]] = asset
	return _catalog


static func entry(id) -> Dictionary:
	catalog()
	return _catalog_by_id.get(id,{})


## 에셋 1m → 게임 단위 (분류 배율 포함)
static func asset_scale(id) -> float:
	return WORLD_SCALE * CATEGORY_SCALE.get(entry(id).get("category"), 1.0)


## glTF 재질(Principled)을 게임 툰 재질로 교체: 색과 이미지 텍스처만 유지 (웹 toonify)
static func toonify(root: Node, mode := "toon") -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		for i in m.mesh.get_surface_count():
			var src: Material = m.get_surface_override_material(i)
			if src == null:
				src = m.mesh.surface_get_material(i)
			m.set_surface_override_material(i, ToonMat.from_gltf(src, mode, mode != "basic" and (m.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR) != 0))
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _template(id: String) -> Node3D:
	if _templates.has(id):
		return _templates[id]
	var e := entry(id)
	var t: Node3D = null
	if not e.is_empty():
		var path: String = ThemeAssets.path(BASE + e["file"])
		if ResourceLoader.exists(path):
			var scene = AssetPreload.get_resource(path)
			if scene is PackedScene:
				# Keep named pivots (blades/swing/vane/pinwheel) for ambient motion.
				t = scene.instantiate()
				if id in ["red_flower_bush","white_flower_bush"]: _dedupe_flower_faces(t)
				toonify(t)

		if t == null:
			push_warning("에셋을 불러오지 못했어요: " + id)
	_templates[id] = t
	return t


static func _dedupe_flower_faces(root: Node3D) -> void:
	for node in root.find_children("*","MeshInstance3D",true,false):
		if not str(node.name).to_lower().contains("flower"): continue
		var cleaned := ArrayMesh.new()
		for surface in node.mesh.get_surface_count():
			var arrays: Array = node.mesh.surface_get_arrays(surface)
			var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			if indices.is_empty():
				for i in positions.size(): indices.append(i)
			var seen := {}
			var unique := PackedInt32Array()
			for i in range(0,indices.size(),3):
				var triangle := []
				for k in 3: triangle.append(str(positions[indices[i+k]].snapped(Vector3.ONE*.00001)))
				triangle.sort()
				var key := "|".join(triangle)
				if seen.has(key): continue
				seen[key] = true
				unique.append_array(indices.slice(i,i+3))
			arrays[Mesh.ARRAY_INDEX] = unique
			cleaned.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			cleaned.surface_set_material(surface,node.mesh.surface_get_material(surface))
		node.mesh = cleaned


static func _relative(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


static func ready(id) -> bool:
	return id is String and _template(id) != null


## 배치 1개 → Node3D (메시·재질은 같은 에셋끼리 공유). 없으면 null → 기본 모양 사용
static func make(item: Dictionary) -> Node3D:
	var t := _template(item.get("asset", ""))
	if t == null:
		return null
	var obj: Node3D = t.duplicate(0)   # 메시·재질은 공유
	obj.position = Vector3(item.get("x", 0.0), 0, item.get("z", 0.0))
	obj.rotation = Vector3(0, item.get("ry", 0.0), 0)
	obj.scale = Vector3.ONE * (item.get("s", 1.0) * asset_scale(item["asset"]))
	obj.name = str(item["asset"])
	obj.set_meta("prop", item)
	return obj


## 충돌 영역 [x0,x1,z0,z1]. solid=회전한 바운딩 박스, trunk=줄기 주변만, none=통과. force_solid: 건물처럼 항상 막기
static func oriented_collider(item: Dictionary) -> Array:
	var box: Array = collider(item,true)
	var entry_data := entry(item["asset"])
	var scale_factor: float = item.get("s",1.0)*asset_scale(item["asset"])
	var low: Array = entry_data["bbox"]["min"]
	var high: Array = entry_data["bbox"]["max"]
	box.append(Vector2(item.get("x",0),item.get("z",0)))
	box.append(float(item.get("ry",0)))
	box.append([low[0]*scale_factor,high[0]*scale_factor,low[2]*scale_factor,high[2]*scale_factor])
	return box


## 자기 방향 직사각형으로 막는 길쭉한 소품
const ORIENTED := ["wood_slat_bench", "stone_wall_straight", "stone_retaining_wall", "flower_planter_box"]

static func collider(item: Dictionary, force_solid := false):
	var e := entry(item["asset"])
	if e.is_empty() or (e.get("collider") == "none" and not force_solid):
		return null
	var s: float = item.get("s", 1.0) * asset_scale(item["asset"])
	var x: float = item.get("x", 0.0)
	var z: float = item.get("z", 0.0)
	if e.get("collider") == "trunk" and not force_solid:
		var r := 0.16 * s   # 줄기 굵기 정도 (기본 크기에서 반지름 약 0.4)
		return [x - r, x + r, z - r, z + r]
	var mn: Array = e["bbox"]["min"]
	var mx: Array = e["bbox"]["max"]
	var ry: float = item.get("ry", 0.0)
	var c := cos(ry)
	var sn := sin(ry)
	var x0 := INF
	var x1 := -INF
	var z0 := INF
	var z1 := -INF
	for bx in [mn[0], mx[0]]:
		for bz in [mn[2], mx[2]]:
			var rx: float = (bx * c + bz * sn) * s
			var rz: float = (-bx * sn + bz * c) * s
			x0 = minf(x0, rx)
			x1 = maxf(x1, rx)
			z0 = minf(z0, rz)
			z1 = maxf(z1, rz)
	var k: float = e.get("collider_scale", 1.0)   # 나무+화단처럼 위쪽만 넓은 에셋은 바닥(화단) 크기만 막음
	if k != 1.0:
		var cx := (x0 + x1) / 2
		var cz := (z0 + z1) / 2
		x0 = cx + (x0 - cx) * k
		x1 = cx + (x1 - cx) * k
		z0 = cz + (z0 - cz) * k
		z1 = cz + (z1 - cz) * k
	if item["asset"] in ["small_rock","large_boulder"] and not force_solid:
		# Rounded footprint avoids the large empty corners of rotated AABBs.
		var center := Vector2((mn[0]+mx[0])*.5,(mn[2]+mx[2])*.5)*s
		var radius := Vector2(mx[0]-mn[0],mx[2]-mn[2])*s*.43
		var local := [center.x-radius.x,center.x+radius.x,center.y-radius.y,center.y+radius.y]
		return [x+x0,x+x1,z+z0,z+z1,Vector2(x,z),ry,local,"ellipse"]
	if item["asset"] in ORIENTED and not force_solid and absf(sin(ry * 2.0)) > 0.05:
		# 비스듬히 놓인 벤치·돌담: 돌린 AABB는 실제보다 훨씬 넓어서 옆 통로까지 막음 → 자기 방향 직사각형으로 막음
		var cx: float = (mn[0] + mx[0]) * .5 * s
		var cz: float = (mn[2] + mx[2]) * .5 * s
		var hx: float = (mx[0] - mn[0]) * .5 * s * k
		var hz: float = (mx[2] - mn[2]) * .5 * s * k
		return [x + x0, x + x1, z + z0, z + z1, Vector2(x, z), ry, [cx - hx, cx + hx, cz - hz, cz + hz], "box"]
	return [x + x0, x + x1, z + z0, z + z1]
