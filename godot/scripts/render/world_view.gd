class_name WorldView
extends Node3D
## 웹 world.js: 맵 배치 데이터(assets/web/map-layout.json)대로 계단식 지형·흙길·광장·배경 에셋을 놓고,
## 우리집·이웃 마당 + 사랑방·사랑방·도서관을 만든다. 플레이어가 걸어 다니며 다가가면 메뉴가 열림.
## hooks: on_pen_anchor(dict), on_zone(id, clicked), on_location(zones), on_journey(id), on_cat(id), on_focus(id), on_clean(id), on_cat_hold(phase lift|carry|drop, id)

const CAT_SCALE := 0.7
const CAT_SPACING := 0.9   # 고양이 중심 사이 최소 거리 (예전 0.68은 몸이 많이 겹쳤다)
## 집사 이동 속도(게임 단위/초). 예전 6.2 → Blender 캐릭터 걷기 동작과 어울리게 줄임
const PLAYER_SPEED := 3.8
const LAWN := 0.0   # 둥근 마당 잔디 바닥 두께 (0 = 바닥 없음, 마을 잔디 그대로)
const BOUNDS := MapLayout.MAP_BOUNDS
const SLOPE_UV := 0.7   # 경사면 텍스처 펼침 비율
## 바닥(잔디·흙길·광장) 텍스처 색 조절: 채도를 조금 낮추고 살짝 밝게 (웹 softenTexture)
const GROUND_SATURATION := 0.75
const GROUND_BRIGHTNESS := 1.05
const TEXTURE_DIR := "res://assets/web/textures/"
## 바닥 무늬를 월드 좌표에 고정 (tile = 그림 한 장이 덮는 칸 수)
const PATH_TILE := 3.2
const PLAZA_TILE := 5.0
const GRASS_TILE := 7.0
const ROAD_BIAS := 0.03   # three polygonOffset(-2, -4) 대신: 길·광장을 지형 위에 그림

var hooks := {}
var camera: Camera3D
var colliders: Array = []
var zones: Array = []
var pens := {}
var cat_objs := {}
var shop_display := {}
var npc_avatars: Array = []
var matchmaker_grandma: GrandmaModel
var pulsers: Array = []
var near_items: Array = []
var fx: WorldFx   # 클릭·이동·도착·돌봄 이펙트   # 도착했을 때만 보이는 이름표·바닥 표시 [{node, zone, dist}]
var clickables: Array = []
var keys := {}
var target = null              # Vector2 또는 null
var waypoints: Array = []
var destination = null
var route_active := false
var route_suppressed_zones := {}
var enabled := true
var suspended := false
var inside := {}
var stick := Vector2.ZERO
var player: Node3D
var cinema := false   # 전시 튜토리얼 프롤로그: 카메라를 연출 스크립트가 직접 움직임
var cam_pos := Vector3.ZERO
var view_distance := 13.5
## 마우스 휠 확대·축소: 기본 시야(13.5)가 가운데, 한 칸에 ZOOM_STEP씩 ZOOM_MIN~ZOOM_MAX 배율
const ZOOM_MIN := 0.8
const ZOOM_MAX := 1.2
const ZOOM_STEP := 0.1
var zoom := 1.0
var orbit := 0.0
var follow_cat_id = null
var location_key := ""
var _checked_position := Vector2(INF,INF)
var _checked_zone_count := -1
var _checked_destination = null
var npc_positions: Array = []
var npc_slots: Array = []
var npc_row_z := -14.0
var npcs_built := false
var pen_level := 1
var litter_tray: Node3D
const LITTER_SCALE := 1.5   # 화장실 전체(모델·밟는 높이·클릭 범위·배설물) 크기 배율
const LITTER_MODEL := "res://assets/web/models/props/cat_litter_sandbox.glb"
const LITTER_MODEL_SIZE := Vector2(1.249, 1.228)   # 모델 가로·세로 (m)
const LITTER_SAND := Vector3(0.39, 0.202, 0.39)     # 모델 모래: 가로 반폭·윗면 높이·세로 반폭 (m)
var litter_piles: Node3D
var litter_label: LabelSprite
var litter_key = null
var pen_sign: LabelSprite
var pen_sign_key = null
var pen_upgrade_anchor := Vector3.ZERO
var ground_size := Vector2(170, 130)
var elapsed := 0.0
var layout: Dictionary
var terrain: Terrain
var ambient: WorldAmbient
var snow: SnowFall   # 크리스마스 맵: 내리는 눈
var prop_objects: Array = []
var prop_colliders: Array = []
var pen_house := {}
var pen_house_ry := {}
var road_mats := {}
var _hgrid := PackedFloat32Array()   # 바닥 격자(0.5칸) 꼭짓점 높이: 341×261
var _down = null
## 고양이 꾹 눌러 들기: 누른 고양이 id, 누른 시각(초), 들고 있는 고양이 id, 들기 전 자리
## 고양이를 누른 채 이만큼(px) 끌면 바로 들어 올림 (그 전에 떼면 클릭 → 돌봄 UI)
const DRAG_START_PX := 6.0
const HOLD_FX_EVERY := 0.2
var _press_cat := ""
var _hold_fx_t := 0.0
var held_cat := ""
## 들어 올린 고양이 높이: 발이 주변 다 큰 고양이 머리(약 1.25)보다 위에 오게
const HOLD_LIFT := 1.5
var _held_from := Vector3.ZERO
var _pointer_at := Vector2.ZERO
## 애니메이션 갱신 줄이기(최적화): 화면 밖 캐릭터는 뼈대를 갱신하지 않고, 화면 안 캐릭터는
## 화면 주사율(60Hz) 이상으로만 갱신. 따라가며 보는 고양이·집사는 매 프레임
const ANIM_TARGET_HZ := 60.0
const ANIM_FAR := 30.0          # 카메라에서 이보다 멀면 최소 2프레임에 한 번
var _frustum: Array = []
var _frame_no := 0
var _fps_est := 60.0
var _last_x := 0.0


var activities: WorldActivities

func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("c9dceb") if Params.MAP_THEME == "christmas" else Color("bfe6f5")
	env.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	add_child(env)
	camera = Camera3D.new()
	camera.fov = 36
	camera.near = 1.2   # 0.1 → 1.2: 깊이 정밀도 ↑ (일부 그래픽카드에서 바닥끼리 깜빡이는 문제). 카메라는 늘 7m 넘게 떨어져 있음
	camera.far = 200
	add_child(camera)
	camera.current = true
	layout = MapLayout.current()
	terrain = Terrain.make(layout.get("terrain"))
	ambient = WorldAmbient.new()
	add_child(ambient)
	_build_ground()
	_build_decor()
	_build_buildings()
	_build_pens()
	# 집사: Blender 캐릭터(main_human_garden.glb)가 있으면 그걸로, 없으면 코드 아바타
	player = HumanModel.build_main()
	if player == null:
		player = make_avatar(0xf1e3c8, 0xffffff, 0x3a4a63, 0x4a5f8a, 0xf3c9a6)
	var start: Dictionary = layout["places"]["player"]
	player.position = Vector3(start["x"], T(start["x"], start["z"]), start["z"])
	add_child(player)
	_load_props(layout["props"])
	activities = WorldActivities.new()
	add_child(activities)
	activities.setup(self)
	fx = WorldFx.new().setup(self)
	add_child(fx)
	snap_camera()
	if Params.MAP_THEME == "christmas":
		snow = SnowFall.new()
		add_child(snow)
		snow.follow(camera)
		snow.restart()   # 옮긴 자리에서 미리 내린 눈으로 시작


func _hook(name: String, args := []) -> void:
	if hooks.has(name):
		hooks[name].callv(args)


## 지형 높이
func T(x: float, z: float) -> float:
	return terrain.height(x, z)


static func _box(w: float, h: float, d: float, color, x := 0.0, y := 0.0, z := 0.0, parent: Node3D = null) -> MeshInstance3D:
	var m := ToonMat.mesh_node(ThreeGeo.box(w, h, d), ToonMat.toon(color), Vector3(x, y + h / 2.0, z))
	if parent:
		parent.add_child(m)
	return m


## 웹 label(): 말풍선 스프라이트
static func _label(text: String, scale: float) -> LabelSprite:
	return LabelSprite.make(text, "#fffaf0", "#6b4f3a", scale)


## 웹 노란 장소 링
func _ring(x: float, z: float, inner: float, outer: float, seg: int, color, opacity: float) -> MeshInstance3D:
	var ring := WorldFx.halo_mesh(outer,opacity*0.82)
	ring.position = Vector3(x,T(x,z)+0.09,z)
	add_child(ring)
	pulsers.append(ring)
	return ring


# ───── 지형·장식 ─────
func _grass_texture() -> ImageTexture:
	var r := Raster.new(256, 256)
	r.fill(Color("#79c277"))
	var rng := Rng.new("grass")
	for i in 260:
		var x := rng.range_f(0, 256)
		var y := rng.range_f(0, 256)
		var s := rng.range_f(8, 16)
		var c := Color("#86cd80") if rng.chance(0.5) else Color("#6dba6c")
		r.fill_polygon(PackedVector2Array([Vector2(x, y), Vector2(x + s, y), Vector2(x + s / 2, y - s * 0.9)]), c)
	return r.texture()


## assets/web/textures/ 텍스처 (없으면 null → 단색)
func _ground_tex(name) -> Texture2D:
	if not (name is String) or name == "":
		return null
	var path: String = ThemeAssets.path(TEXTURE_DIR + name)
	if not ResourceLoader.exists(path):
		push_warning("바닥 텍스처를 불러오지 못했어요: " + name)
		return null
	return load(path)


func _soft(opts: Dictionary) -> Dictionary:
	opts["tex_saturation"] = GROUND_SATURATION
	opts["tex_brightness"] = GROUND_BRIGHTNESS
	return opts


## 바닥 덩어리 크기(격자 칸 수). 평평한 덩어리는 사각형 1장으로 합치고, 비탈·절벽이 있는 덩어리만 0.5칸 격자로 (보이는 모양은 같음)
const GROUND_CHUNK := 40


func _build_ground() -> void:
	# 지형이 있으면 바닥을 촘촘한 격자(0.5칸)로 만들어 높이를 줌 (계단식 층)
	var nx := 340 if terrain.enabled else 1
	var nz := 260 if terrain.enabled else 1
	if terrain.enabled:
		_hgrid = terrain.height_grid(-85.0, -65.0, 0.5, nx, nz)   # 최적화: 꼭짓점 높이를 한 번에
	else:
		_hgrid = PackedFloat32Array()
		_hgrid.resize((nx + 1) * (nz + 1))
	var vert := func(geo: ThreeGeo, ix: int, iy: int) -> void:
		var x := -85.0 + ix * 170.0 / nx
		var z := -65.0 + iy * 130.0 / nz
		var y: float = _hgrid[iy * (nx + 1) + ix]
		geo.positions.append(Vector3(x, y, z))
		geo.normals.append(Vector3.UP)
		# 비탈·절벽에서 잔디 무늬가 세로로 늘어나지 않게: 높이만큼 v 좌표를 더 펼침
		geo.uvs.append(Vector2(float(ix) / nx, (65.0 - z + SLOPE_UV * y) / 130.0))
	var flat := ThreeGeo.new()
	var parts: Array = [flat]
	var cs := GROUND_CHUNK if terrain.enabled else 1
	for cy in range(0, nz, cs):
		for cx in range(0, nx, cs):
			var ex := mini(cx + cs, nx)
			var ey := mini(cy + cs, nz)
			var h0: float = _hgrid[cy * (nx + 1) + cx]
			var is_flat := true
			for iy in range(cy, ey + 1):
				for ix in range(cx, ex + 1):
					if absf(_hgrid[iy * (nx + 1) + ix] - h0) > 1e-6:
						is_flat = false
						break
				if not is_flat:
					break
			if is_flat:
				# 높이가 같으면 u·v가 위치에 대해 선형이라 사각형 1장과 격자가 똑같이 보임
				var b := flat.positions.size()
				vert.call(flat, cx, cy)
				vert.call(flat, cx, ey)
				vert.call(flat, ex, ey)
				vert.call(flat, ex, cy)
				flat.indices.append_array([b, b + 1, b + 3, b + 1, b + 2, b + 3])
				continue
			var geo := ThreeGeo.new()
			var w := ex - cx + 1
			for iy in range(cy, ey + 1):
				for ix in range(cx, ex + 1):
					vert.call(geo, ix, iy)
			for iy in ey - cy:
				for ix in ex - cx:
					var a := ix + w * iy
					var bb := ix + w * (iy + 1)
					var c := (ix + 1) + w * (iy + 1)
					var d := (ix + 1) + w * iy
					geo.indices.append_array([a, bb, d, bb, c, d])
			parts.append(geo)
	var grass := _ground_tex(layout.get("ground", {}).get("grass"))
	var path_tex := _ground_tex(layout.get("ground", {}).get("path"))
	var mat: Material
	splat_on = false
	if grass and path_tex and Params.MAP_THEME != "christmas":
		# 맵 편집기와 같은 바닥: 잔디 위에 흙길을 마스크로 섞어 그림 (길·광장 테두리가 부드럽게 번짐)
		mat = _splat_material(grass, path_tex, layout.get("roads", []), layout.get("plazas", []))
		splat_on = mat != null
	if mat == null and grass:
		# 배치 파일에 잔디 텍스처가 있으면 그것으로 (약 7칸마다 반복)
		mat = ToonMat.basic(Color(1, 1, 1), _soft({"map": grass, "map_repeat": Vector2(170.0 / 7, 130.0 / 7)}))
	elif mat == null:
		mat = ToonMat.basic(Color(1, 1, 1), {"map": _grass_texture(), "map_repeat": Vector2(26, 20)})
	for part in parts:
		if not part.positions.is_empty():
			add_child(ToonMat.mesh_node(part, mat))   # 크리스마스 맵은 눈밭 텍스처(테마 grass_soft.png)로 바뀜
	_build_paths(layout["paths"])
	_build_roads(layout.get("roads", []), layout.get("plazas", []))


## 지형 바닥 메시(170×130, 0.5칸 격자)가 실제로 그려지는 높이: 격자 칸의 두 삼각형(대각선 왼아래-오른위)을 그대로 보간
func ground_mesh_y(x: float, z: float) -> float:
	if not terrain.enabled:
		return 0.0
	var S := 0.5
	var fx := (x + 85) / S
	var fz := (z + 65) / S
	var i := floori(fx)
	var j := floori(fz)
	var u := fx - i
	var v := fz - j
	var H := func(ix: int, iz: int) -> float:
		if ix >= 0 and iz >= 0 and ix <= 340 and iz <= 260 and _hgrid.size() == 341 * 261:
			return _hgrid[iz * 341 + ix]
		return T(-85 + ix * S, -65 + iz * S)
	var a: float = H.call(i, j)
	var b: float = H.call(i, j + 1)
	var c: float = H.call(i + 1, j + 1)
	var d: float = H.call(i + 1, j)
	return a + (d - a) * u + (b - a) * v if u + v <= 1 else c + (b - c) * (1 - u) + (d - c) * (1 - v)


static func _compute_normals(g: ThreeGeo) -> void:
	g.normals = PackedVector3Array()
	g.normals.resize(g.positions.size())
	for i in range(0, g.indices.size(), 3):
		var a := g.indices[i]
		var b := g.indices[i + 1]
		var c := g.indices[i + 2]
		var n := (g.positions[b] - g.positions[a]).cross(g.positions[c] - g.positions[a])
		g.normals[a] += n
		g.normals[b] += n
		g.normals[c] += n


## 곡선 흙길(부드러운 띠)과 둥근 바닥(광장 돌바닥·잔디 섬·모래 마당)
## 흙길 마스크 바닥 (맵 편집기 12/8 빌드와 같은 값)
const SPLAT_MIN := Vector2(-45.0, -40.0)
const SPLAT_MAX := Vector2(45.0, 35.0)
const SPLAT_PPM := 6           # 마스크 1m당 화소 수
const SPLAT_FEATHER := 0.9     # 길 가장자리가 잔디로 번지는 폭 (m)
var splat_on := false


func _splat_material(grass: Texture2D, dirt: Texture2D, roads: Array, plazas: Array) -> ShaderMaterial:
	var mask := _road_mask(roads, plazas)
	if mask == null:
		return null
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/ground_splat.gdshader")
	m.set_shader_parameter("grass", grass)
	m.set_shader_parameter("dirt", dirt)
	m.set_shader_parameter("mask", mask)
	m.set_shader_parameter("grass_tile", GRASS_TILE)
	m.set_shader_parameter("dirt_tile", PATH_TILE)
	m.set_shader_parameter("mask_min", SPLAT_MIN)
	m.set_shader_parameter("mask_max", SPLAT_MAX)
	m.set_shader_parameter("slope_uv", SLOPE_UV)
	m.set_shader_parameter("tex_saturation", GROUND_SATURATION)
	m.set_shader_parameter("tex_brightness", GROUND_BRIGHTNESS)
	m.set_shader_parameter("edge", 0.6)
	return m


## 길·돌 광장 테두리를 흑백 마스크로 (1 = 흙, 0 = 잔디, 가장자리는 SPLAT_FEATHER만큼 점점 옅어짐)
func _road_mask(roads: Array, plazas: Array) -> ImageTexture:
	var size := SPLAT_MAX - SPLAT_MIN
	var W := int(size.x) * SPLAT_PPM
	var H := int(size.y) * SPLAT_PPM
	var buf := PackedFloat32Array()
	buf.resize(W * H)
	buf.fill(0.0)
	var stamp := func(cx: float, cz: float, r_in: float, r_out: float) -> void:
		var px := (cx - SPLAT_MIN.x) * SPLAT_PPM
		var pz := (cz - SPLAT_MIN.y) * SPLAT_PPM
		var pr := r_out * SPLAT_PPM
		var x0 := maxi(0, floori(px - pr))
		var x1 := mini(W - 1, ceili(px + pr))
		var z0 := maxi(0, floori(pz - pr))
		var z1 := mini(H - 1, ceili(pz + pr))
		var ri := r_in * SPLAT_PPM
		var span := maxf(pr - ri, 0.001)
		for iz in range(z0, z1 + 1):
			var dz := (iz + 0.5) - pz
			for ix in range(x0, x1 + 1):
				var dx := (ix + 0.5) - px
				var d := sqrt(dx * dx + dz * dz)
				if d >= pr:
					continue
				var v := 1.0 if d <= ri else 1.0 - (d - ri) / span
				var k := iz * W + ix
				if v > buf[k]:
					buf[k] = v
	for road in roads:
		var pts := []
		for p in road["pts"]:
			pts.append(Vector3(p[0], 0, p[1]))
		if pts.size() < 2:
			continue
		var curve := ThreeGeo.CatmullRom.new(pts)
		var lens: Array = curve._lengths()
		var w: float = road["w"]
		var step := 1.0 / SPLAT_PPM
		var n := maxi(2, ceili(lens[lens.size() - 1] / step))
		for i in n + 1:
			var p := curve.get_point_at(float(i) / n)
			stamp.call(p.x, p.z, w / 2 - 0.15, w / 2 + SPLAT_FEATHER)
	for q in plazas:
		if q["kind"] == "stone":
			stamp.call(q["x"], q["z"], q["r"] + 1.0, q["r"] + 1.2 + SPLAT_FEATHER)
	var bytes := PackedByteArray()
	bytes.resize(W * H)
	for i in W * H:
		bytes[i] = int(clampf(buf[i], 0.0, 1.0) * 255.0)
	var img := Image.create_from_data(W, H, false, Image.FORMAT_L8, bytes)
	return ImageTexture.create_from_image(img)


func _build_roads(roads: Array, plazas: Array) -> void:
	var mk := func(c) -> ShaderMaterial: return ToonMat.toon(c, {"double_sided": true, "view_bias": ROAD_BIAS})
	road_mats = {"sand": mk.call(0xe8d3a2), "stone": mk.call(0xeee3cf), "stoneRim": mk.call(0xd9c6a3), "grass": mk.call(0xa9cf6c)}
	var G: Dictionary = layout.get("ground", {})
	var path_tex := _ground_tex(G.get("path"))
	if path_tex:   # 흙길 텍스처: 반복 크기는 UV(월드 좌표)에서 정함. 크리스마스는 가장자리를 눈이 불규칙하게 덮으며 옅어짐 (웹 softEdge)
		road_mats["road"] = ToonMat.toon(Color(1, 1, 1), _soft({"double_sided": true, "view_bias": ROAD_BIAS, "map": path_tex, "soft_edge": Params.MAP_THEME == "christmas"}))
	var M := road_mats
	var road_mat: Material = M.get("road", M["sand"])
	# 텍스처를 쓰는 둥근 바닥은 재질을 따로 만듦
	var tex_mat := func(base: ShaderMaterial, name) -> ShaderMaterial:
		var tex := _ground_tex(name)
		if tex == null:
			return base
		return ToonMat.toon(Color(1, 1, 1), _soft({"double_sided": true, "view_bias": ROAD_BIAS, "map": tex}))
	var disc := func(r: float, mat: Material, x: float, y: float, z: float, tile: float) -> void:
		var g := ThreeGeo.circle(r, 48).rotate_x(-PI / 2)
		for i in g.positions.size():   # 가장자리까지 거리 (크리스마스 길 재질만 씀)
			g.uv2s.append(Vector2(r - Vector2(g.positions[i].x, g.positions[i].z).length(), 0))
		if tile > 0:
			for i in g.positions.size():
				g.uvs[i] = Vector2((g.positions[i].x + x) / tile, -(g.positions[i].z + z) / tile)
		add_child(ToonMat.mesh_node(g, mat, Vector3(x, y + T(x, z), z)))
	for q in plazas:
		var x: float = q["x"]
		var z: float = q["z"]
		var r: float = q["r"]
		match q["kind"]:
			"grass":
				disc.call(r, tex_mat.call(M["grass"], G.get("grass")), x, 0.012, z, GRASS_TILE)
			"lawn":
				disc.call(r + 0.3, M["stoneRim"], x, 0.04, z, 0.0)
				disc.call(r, tex_mat.call(M["grass"], G.get("grass")), x, 0.044, z, GRASS_TILE)
			"stone":   # 테두리는 흙길로 (키아트: 돌바닥이 고리 길로 이어짐). 마스크 바닥이면 테두리는 바닥에 이미 그려져 있음
				if not splat_on:
					disc.call(r + (1.2 if M.has("road") else 0.45), M.get("road", M["stoneRim"]), x, 0.03, z, PATH_TILE)
				disc.call(r, tex_mat.call(M["stone"], G.get("plaza")), x, 0.034, z, PLAZA_TILE)
			"paw":   # 발바닥 돌 타일 (둥근 그림 한 장, 반복 없음)
				var paw := _ground_tex(G.get("paw"))
				var m := ToonMat.toon(Color(1, 1, 1), _soft({"double_sided": true, "view_bias": ROAD_BIAS * 1.5, "alpha_test": 0.5, "map": paw}) if paw else {"double_sided": true})
				disc.call(r, m, x, 0.05, z, 0.0)
			_:
				disc.call(r, M["sand"], x, 0.022, z, 0.0)
	if splat_on:   # 흙길은 바닥 마스크로 그렸으니 따로 띠를 깔지 않음
		return
	var h_at := func(x: float, z: float) -> float:
		return maxf(T(x, z), maxf(maxf(ground_mesh_y(x, z), ground_mesh_y(x + 0.18, z)), maxf(maxf(ground_mesh_y(x - 0.18, z), ground_mesh_y(x, z + 0.18)), ground_mesh_y(x, z - 0.18))))
	for road_index in roads.size():
		var road: Dictionary = roads[road_index]
		var road_lift := .02+road_index*.0005
		var pts := []
		for p in road["pts"]:
			pts.append(Vector3(p[0], 0, p[1]))
		var curve := ThreeGeo.CatmullRom.new(pts)
		var lens: Array = curve._lengths()
		var w: float = road["w"]
		# 길 띠를 가로로도 촘촘히 나누고, 바닥 격자 사이 높이 중 가장 높은 값에 맞춤 → 절벽·비탈에서 잔디가 길을 뚫고 올라오지 않음
		var n := maxi(8, ceili(lens[lens.size() - 1] / 0.3))
		var C := maxi(4, ceili(w / 0.25))
		var g := ThreeGeo.new()
		for i in n + 1:
			var p := curve.get_point_at(float(i) / n)
			var t := curve.get_tangent_at(float(i) / n)
			var nx := -t.z * w / 2
			var nz := t.x * w / 2
			for j in C + 1:
				var f := 1.0 - 2.0 * j / C
				var x := p.x + nx * f
				var z := p.z + nz * f
				var y: float = h_at.call(x, z)
				g.positions.append(Vector3(x, y, z))
				g.uvs.append(Vector2(x / PATH_TILE, (-z + SLOPE_UV * y) / PATH_TILE))   # 비탈에서 흙길 무늬 늘어남 방지
				g.uv2s.append(Vector2((1.0 - absf(f)) * w / 2, 0))   # 가장자리까지 거리
			if i > 0:
				for j in C:
					var a := (i - 1) * (C + 1) + j
					var b := a + C + 1
					g.indices.append_array([a, a + 1, b, a + 1, b + 1, b])
		_compute_normals(g)
		# 크리스마스 길은 가장자리가 반투명이라 카메라 거리로 그리는 순서가 바뀜 → 교차로에서 위에 보이는 길이 움직일 때마다 바뀌던 문제.
		# 길마다 그리는 순서(render_priority)를 고정: 띠 = 2i+1, 둥근 끝 = 2i (나중 길이 늘 위).
		# 맨 아래 순서(RENDER_PRIORITY_MIN)부터 써서, 길 위의 다른 반투명 표시(도착 고리 등)는 늘 길보다 나중에(위에) 그려짐
		var strip_mat: Material = road_mat
		var end_mat: Material = road_mat
		if Params.MAP_THEME == "christmas" and road_mat is ShaderMaterial:
			strip_mat = road_mat.duplicate()
			strip_mat.render_priority = mini(Material.RENDER_PRIORITY_MIN + road_index * 2 + 1, -1)
			end_mat = road_mat.duplicate()
			end_mat.render_priority = mini(Material.RENDER_PRIORITY_MIN + road_index * 2, -1)
		add_child(ToonMat.mesh_node(g, strip_mat, Vector3(0, road_lift, 0)))
		for e in [road["pts"][0], road["pts"][road["pts"].size() - 1]]:   # 둥근 끝
			disc.call(w / 2, end_mat, e[0], road_lift, e[1], PATH_TILE)


## 흙길: 배치 데이터의 사각형들
func _build_paths(paths: Array) -> void:
	var dirt := ToonMat.toon(0xe8d3a2)
	for i in paths.size():
		var p: Dictionary = paths[i]
		add_child(ToonMat.mesh_node(ThreeGeo.box(1, 0.04, 1), dirt, Vector3(p["x"], T(p["x"], p["z"]) + 0.02 + i * 0.0005, p["z"]), Vector3(p["w"], 1, p["d"])))


## 배경 에셋 배치. 파일이 없거나 실패한 에셋은 건너뜀(게임은 계속)
func _load_props(props: Array) -> void:
	props = ThemeAssets.apply_props(props)   # 크리스마스 맵: 눈사람 등 더하고, 떨어진 사과·풀 일부·나무 일부 뺌
	var home: Dictionary = pens["mine"]
	var gate: Vector2 = home["gate"]
	pen_upgrade_anchor = Vector3(gate.x, home.get("baseY", 0.0), gate.y)
	var nearest_sign := INF
	for item in props:
		if item["asset"] != "sign_hanging":
			continue
		var point := Vector2(item["x"], item["z"])
		var distance := point.distance_to(gate)
		if distance < nearest_sign:
			nearest_sign = distance
			pen_upgrade_anchor = Vector3(point.x, _prop_y(item), point.y)
	zones = zones.filter(func(zone): return zone["id"] != "board")
	clickables = clickables.filter(func(node): return is_instance_valid(node) and node.get_meta("zoneId","") != "board")
	_checked_zone_count = -1
	for o in prop_objects:
		o.queue_free()
	colliders = colliders.filter(func(c): return not prop_colliders.has(c))
	prop_objects = []
	prop_colliders = []
	for i in props.size():
		var item: Dictionary = props[i]
		var obj := Props.make(item)
		if obj == null:
			continue
		obj.position.y = _prop_y(item)
		add_child(obj)
		prop_objects.append(obj)
		ambient.register_house(obj)
		var box = Props.collider(item)
		if box != null:
			prop_colliders.append(box)
			colliders.append(box)

	for object in prop_objects:
		var item: Dictionary = object.get_meta("prop",{})
		if item.get("asset") == "village_notice_board":
			var entry_data := Props.entry("village_notice_board")
			var front: float = entry_data["bbox"]["max"][2]*Props.asset_scale("village_notice_board")*item.get("s",1.0)+1.2
			var point := Vector2(item["x"],item["z"])+Vector2(sin(item.get("ry",0)),cos(item.get("ry",0)))*front
			var clear_point = Navigation.free_point(point,colliders,BOUNDS)
			if clear_point != null: point = clear_point
			zones.append({"id":"board","x":point.x,"z":point.y,"r":1.8})
			_near(_ring(point.x, point.y, 1.1, 1.45, 28, 0xffe27a, 0.85), "board", NEAR_RING)   # 다른 장소처럼 다가가면 바닥 링
			object.set_meta("zoneId","board")
			clickables.append(object)
	ambient.set_props(prop_objects)
	_bake_pen_tops()
	_bake_stairs()
	for pen in pens.values():
		if pen.get("garden", false): _add_pen_props(pen)


## 마당 안에 놓인 소품(나무통·사과 상자·우체통 등 막히는 것)도 마당 고양이가 피하게 (예전엔 집 벽만 피해서 나무통에 겹침)
func _add_pen_props(pen: Dictionary) -> void:
	var obs: Array = pen["catObstacles"]
	for b in prop_colliders:
		var c := Vector2((b[0] + b[1]) / 2.0, (b[2] + b[3]) / 2.0)
		if absf(c.x - pen["cx"]) < pen["w"] / 2 and absf(c.y - pen["cz"]) < pen["d"] / 2 and not obs.has(b):
			obs.append(b)


## 에셋 높이: 지형 높이 + 마당 잔디 두께. 축대·계단은 경계에 걸치므로 아래층 높이에 세움
func _prop_y(item: Dictionary) -> float:
	if item.has("on"):   # 다른 에셋 위에 올린 것 (예: 돌담 위 미니 눈사람): 그 에셋 높이 + lift
		return _prop_y(item["on"]) + float(item.get("lift", 0.0))
	var x: float = item["x"]
	var z: float = item["z"]
	var low: bool = item["asset"] == "stone_retaining_wall" or item["asset"] == "stone_wood_steps"
	var base := minf(T(x, z - 2.2), T(x, z + 2.2)) if low else T(x, z)
	return base + _garden_y(x, z)


## 둥근 마당 위(잔디 바닥 두께)에 놓인 에셋은 그 위에 올림
func _garden_y(x: float, z: float) -> float:
	for pen in pens.values():
		if pen.get("garden", false) and absf(x - pen["cx"]) < pen["w"] / 2 and absf(z - pen["cz"]) < pen["d"] / 2:
			return LAWN
	return 0.0


func _build_decor() -> void:
	if not layout.get("randomDecor", true):
		return
	var rng := Rng.new("decor")
	# 장소 주변·흙길에는 나무를 심지 않음 (장소 위치가 바뀌어도 따라감)
	var P: Dictionary = layout["places"]
	var around := func(p: Dictionary, hw: float, hd: float) -> Array: return [p["x"] - hw, p["x"] + hw, p["z"] - hd, p["z"] + hd]
	var keep_out := [
		around.call(P["home"], MapLayout.PEN_MAX["w"] / 2 + 1, MapLayout.PEN_MAX["d"] / 2 + 3), around.call(P["breed"], 5, 6), around.call(P["shop"], 6, 6), around.call(P["dex"], 6, 6),
		[P["neighbors"]["x"] - 30, P["neighbors"]["x"] + 30, P["neighbors"]["z"] - 5, P["neighbors"]["z"] + 6],
	]
	for p in layout["paths"]:
		keep_out.append(around.call(p, p["w"] / 2, p["d"] / 2))
	for q in layout.get("plazas", []):
		keep_out.append(around.call(q, q["r"], q["r"]))
	for r in layout.get("roads", []):
		for i in range(1, r["pts"].size()):
			var a: Array = r["pts"][i - 1]
			var b: Array = r["pts"][i]
			keep_out.append([minf(a[0], b[0]) - r["w"], maxf(a[0], b[0]) + r["w"], minf(a[1], b[1]) - r["w"], maxf(a[1], b[1]) + r["w"]])
	var free := func(x: float, z: float) -> bool:
		if not (absf(x) > 27 or z < -20):
			return false
		for k in keep_out:
			if x > k[0] - 2 and x < k[1] + 2 and z > k[2] - 2 and z < k[3] + 2:
				return false
		return absf(x) > 3
	var green := [0x5faa5a, 0x74bd68, 0x6cb865]
	var trunk_geo := ThreeGeo.cylinder(0.3, 0.42, 2.2, 8)
	var orange := ThreeGeo.sphere(0.2, 8, 6)
	for i in 90:
		var x := rng.range_f(-40, 40)
		var z := rng.range_f(-30, 25)
		if not free.call(x, z) or absf(x) < 3:
			continue
		var g := ToonMat.group(Vector3(x, T(x, z), z))
		g.add_child(ToonMat.mesh_node(trunk_geo, ToonMat.toon(0xb07c4f), Vector3(0, 1.1, 0)))
		var c = rng.pick(green)
		var s := rng.range_f(0.9, 1.35)
		for blob in [[0, 3.1, 0, 1.5], [0.8, 2.6, 0.3, 1.05], [-0.7, 2.7, -0.2, 1.1]]:
			g.add_child(ToonMat.mesh_node(CatModel._cached("tree%f" % blob[3], func(): return ThreeGeo.sphere(blob[3], 14, 10)), ToonMat.toon(c), Vector3(blob[0], blob[1], blob[2])))
		if rng.chance(0.18):
			for k in 4:
				var ox := rng.range_f(-1, 1)
				var oy := rng.range_f(2.5, 3.5)
				var oz := 1.0 + rng.range_f(0, 0.5)
				g.add_child(ToonMat.mesh_node(orange, ToonMat.toon(0xf08a2c), Vector3(ox, oy, oz)))
		g.scale = Vector3.ONE * s
		add_child(g)
	var fc := [0xffd23f, 0xff8fa3, 0xffffff, 0xb28cff]
	var flower := ThreeGeo.sphere(0.14, 8, 6)
	for i in 160:
		var x2 := rng.range_f(-40, 40)
		var z2 := rng.range_f(-30, 24)
		if not free.call(x2, z2):
			continue
		add_child(ToonMat.mesh_node(flower, ToonMat.toon(rng.pick(fc)), Vector3(x2, 0.14, z2)))


# ───── 건물 ─────
func house(cx: float, cz: float, w: float, d: float, wall, roof_c, title: String, zone_id: String) -> Node3D:
	var g := ToonMat.group(Vector3(cx, T(cx, cz), cz))
	# 배치 파일에서 고른 에셋이 있으면 그 모양으로 (메뉴·도착 판정은 그 앞에)
	var look: Dictionary = layout["places"].get(zone_id, {})
	if look.get("model") and Props.ready(look["model"]):
		var item := {"asset": look["model"], "x": cx, "z": cz, "ry": look.get("ry", 0.0), "s": look.get("s", 1.0)}
		return _custom_house(g, item, title, zone_id)
	_box(w, 3.4, d, wall, 0, 0, 0, g)
	var roof := ToonMat.mesh_node(ThreeGeo.cone(maxf(w, d) * 0.78, 2.4, 4), ToonMat.toon(roof_c), Vector3(0, 4.6, 0),
		Vector3(w / maxf(w, d), 1, d / maxf(w, d)), Vector3(0, PI / 4, 0))
	g.add_child(roof)
	_box(1.4, 2.2, 0.15, 0x8a5a3c, 0, 0, d / 2 + 0.05, g)
	_box(1.1, 1.0, 0.12, 0xbfe4f5, -w / 2 + 1.3, 1.5, d / 2 + 0.05, g)
	_box(1.1, 1.0, 0.12, 0xbfe4f5, w / 2 - 1.3, 1.5, d / 2 + 0.05, g)
	g.add_child(ToonMat.mesh_node(ThreeGeo.box(w * 0.7, 0.14, 1.5), ToonMat.toon(0xf4a7a0), Vector3(0, 2.7, d / 2 + 0.6), Vector3.ONE, Vector3(0.28, 0, 0)))
	add_child(g)
	colliders.append([cx - w / 2, cx + w / 2, cz - d / 2, cz + d / 2])
	var zx := cx
	var zz := cz + d / 2 + 1.6
	zones.append({"id": zone_id, "x": zx, "z": zz, "r": 1.9})
	_near(_ring(zx, zz, 1.1, 1.45, 28, 0xffe27a, 0.85), zone_id, NEAR_RING)
	g.set_meta("zoneId", zone_id)
	clickables.append(g)
	return g


func _custom_house(g: Node3D, item: Dictionary, title: String, zone_id: String) -> Node3D:
	var model := Props.make({"asset": item["asset"], "x": 0.0, "z": 0.0, "ry": item["ry"], "s": item["s"]})
	g.add_child(model)
	colliders.append(Props.oriented_collider(item))
	var e := Props.entry(item["asset"])
	var S: float = item["s"] * Props.asset_scale(item["asset"])
	var front: float = maxf(0.5, e["bbox"]["max"][2] * S)
	var ry: float = item["ry"]
	var zx: float = item["x"] + sin(ry) * (front + 1.6)
	var zz: float = item["z"] + cos(ry) * (front + 1.6)
	add_child(g)
	zones.append({"id": zone_id, "x": zx, "z": zz, "r": 1.9})
	_near(_ring(zx, zz, 1.1, 1.45, 28, 0xffe27a, 0.85), zone_id, NEAR_RING)
	g.set_meta("zoneId", zone_id)
	clickables.append(g)
	return g


func _build_buildings() -> void:
	var P: Dictionary = layout["places"]
	house(P["dex"]["x"], P["dex"]["z"], 5.8, 4, 0xf1ead5, 0x8daf9c, "📖 유전 도서관", "dex")
	# The deployed village replaces the shop building with the animated prop windmill.
	house(P["breed"]["x"], P["breed"]["z"], 5.4, 4, 0xffe0e6, 0xf08a9b, "💞 사랑방", "breed")
	var entrance: Vector2 = zone_pos("breed")
	matchmaker_grandma = GrandmaModel.new()
	var tea: Dictionary = {}
	for prop in layout["props"]:
		if prop["asset"] == "grandma_tea_set": tea = prop; break
	var tea_rotation: float = tea.get("ry",.25)
	var spot: Vector2 = entrance+Vector2(-2.4,.1) if tea.is_empty() else Vector2(tea["x"],tea["z"])+Vector2(sin(tea_rotation),cos(tea_rotation))*(-.874)
	matchmaker_grandma.position = Vector3(spot.x,T(spot.x,spot.y),spot.y)
	matchmaker_grandma.set_meta("zoneId","matchmaker")
	matchmaker_grandma.rotation.y = tea_rotation
	add_child(matchmaker_grandma)
	clickables.append(matchmaker_grandma)
	zones.append({"id":"matchmaker","x":spot.x,"z":spot.y+1.7,"r":1.7})
	colliders.append([spot.x-.40,spot.x+.40,spot.y-.35,spot.y+.35])


# ───── 우리(울타리) ─────
func build_pen(id: String, cx: float, cz: float, w: float, d: float, title: String, color = 0xf2e2b6) -> void:
	var key := "home" if id == "mine" else "neighbors"
	var look: Dictionary = layout["places"][key]
	if MapLayout.is_garden(look):
		_build_garden_pen(id, cx, cz, title, key)
		return
	var by := T(cx, cz)
	var g := ToonMat.group(Vector3(0, by, 0))
	add_child(g)
	var fence_id = look.get("fence") if look.get("fence") and Props.ready(look.get("fence")) else null
	var obstacles := []
	g.add_child(ToonMat.mesh_node(ThreeGeo.plane(w, d), ToonMat.basic(color), Vector3(cx, 0.03, cz), Vector3.ONE, Vector3(-PI / 2, 0, 0)))
	var wood := ToonMat.toon(0xc99a66)
	var gate := 1.8
	var post_geo := ThreeGeo.box(0.22, 1.1, 0.22)
	var rail := func(x: float, z: float, lw: float, ld: float):
		if fence_id != null:
			_fence_run(g, fence_id, x, z, lw, ld)
		else:
			for y in [0.45, 0.85]:
				g.add_child(ToonMat.mesh_node(ThreeGeo.box(lw, 0.12, ld), wood, Vector3(x, y, z)))
		var o := [x - lw / 2 - 0.05, x + lw / 2 + 0.05, z - ld / 2 - 0.05, z + ld / 2 + 0.05]
		colliders.append(o)
		obstacles.append(o)
	var post := func(x: float, z: float):
		if fence_id == null:
			g.add_child(ToonMat.mesh_node(post_geo, wood, Vector3(x, 0.55, z)))
	var x0 := cx - w / 2
	var x1 := cx + w / 2
	var z0 := cz - d / 2
	var z1 := cz + d / 2
	rail.call(cx, z0, w, 0.12)
	rail.call(x0, cz, 0.12, d)
	rail.call(x1, cz, 0.12, d)
	var left := (cx - gate / 2) - x0
	var right := x1 - (cx + gate / 2)
	rail.call(x0 + left / 2, z1, left, 0.12)
	rail.call(x1 - right / 2, z1, right, 0.12)
	var x := x0
	while x <= x1 + 0.01:
		if absf(x - cx) > gate / 2 - 0.05:
			post.call(x, z0)
			post.call(x, z1)
		x += 1.5
	var z := z0
	while z <= z1 + 0.01:
		post.call(x0, z)
		post.call(x1, z)
		z += 1.5
	pens[id] = {"id": id, "cx": cx, "cz": cz, "w": w, "d": d, "group": g, "obstacles": obstacles, "baseY": by,
		"minX": x0 + 1, "maxX": x1 - 1, "minZ": z0 + 1, "maxZ": z1 - 1, "gate": Vector2(cx, z1)}
	_build_shelters(pens[id])


## 우리집 '둥근 마당' 스타일: 바닥·울타리·집만. 크기는 고정이라 우리 레벨이 올라도 모양은 그대로(정원·확장 구매 기능은 그대로)
func _build_garden_pen(id: String, cx: float, cz: float, title: String, key: String) -> void:
	var by := T(cx, cz)   # 이 마당이 놓인 층 높이
	var look: Dictionary = layout["places"][key]
	var w: float = look.get("gw", MapLayout.GARDEN["w"] if key == "home" else 12.5)
	var d: float = look.get("gd", MapLayout.GARDEN["d"] if key == "home" else 12.0)
	var hsc: float = look.get("hs", 1.0)   # 집 크기 배율
	var g := ToonMat.group(Vector3(0, by, 0))
	add_child(g)
	var obstacles := []
	var x0 := cx - w / 2
	var x1 := cx + w / 2
	var z0 := cz - d / 2
	var z1 := cz + d / 2
	var r := minf(3.2, minf(w / 4, d / 4))
	# 울타리: 둥근 테두리를 따라 (앞 가운데 문은 열어 둠)
	var inset := 0.45
	var fw := w / 2 - inset
	var fd := d / 2 - inset
	var fr := maxf(0.5, r - inset)
	var gate := 3.0
	var path: Array = [Vector2(gate / 2, fd), Vector2(fw - fr, fd)]
	# 앞 → 오른쪽 → 뒤 → 왼쪽 → 앞 순서로, 모서리는 6조각 호
	for i in range(1, 7):
		var a := PI / 2 - i / 6.0 * PI / 2
		path.append(Vector2(fw - fr + cos(a) * fr, fd - fr + sin(a) * fr))
	path.append(Vector2(fw, -fd + fr))
	for i in range(1, 7):
		var a := -i / 6.0 * PI / 2
		path.append(Vector2(fw - fr + cos(a) * fr, -fd + fr + sin(a) * fr))
	path.append(Vector2(-fw + fr, -fd))
	for i in range(1, 7):
		var a := -PI / 2 - i / 6.0 * PI / 2
		path.append(Vector2(-fw + fr + cos(a) * fr, -fd + fr + sin(a) * fr))
	path.append(Vector2(-fw, fd - fr))
	for i in range(1, 7):
		var a := PI - i / 6.0 * PI / 2
		path.append(Vector2(-fw + fr + cos(a) * fr, fd - fr + sin(a) * fr))
	path.append(Vector2(-gate / 2, fd))
	var seg := []
	var total := 0.0
	for i in range(1, path.size()):
		seg.append(path[i].distance_to(path[i - 1]))
		total += seg[i - 1]
	var at := func(t: float) -> Vector2:
		var k := 0
		while k < seg.size() - 1 and t > seg[k]:
			t -= seg[k]
			k += 1
		var f := minf(1.0, t / seg[k])
		return path[k] + (path[k + 1] - path[k]) * f
	var fence_id: String = look.get("fence", MapLayout.GARDEN["fence"])
	var fe := Props.entry(fence_id)
	var has_fence := not fe.is_empty() and Props.ready(fence_id)
	var L: float = maxf(0.5, (fe["bbox"]["max"][0] - fe["bbox"]["min"][0]) * Props.asset_scale(fence_id)) if has_fence else 1.5
	var n := maxi(4, roundi(total / L))
	var wood := ToonMat.toon(0xf3e3c4)
	for i in n:
		var a: Vector2 = at.call(total * i / n)
		var b: Vector2 = at.call(total * (i + 1) / n)
		var len := a.distance_to(b)
		var mx := cx + (a.x + b.x) / 2
		var mz := cz + (a.y + b.y) / 2
		var ry := -atan2(b.y - a.y, b.x - a.x)
		var piece := Props.make({"asset": fence_id, "x": mx, "z": mz, "ry": ry}) if has_fence else null
		if piece:
			piece.position.y = LAWN
			piece.scale.x *= len / L
			g.add_child(piece)
		else:
			for y in [0.65, 1.05]:
				g.add_child(ToonMat.mesh_node(ThreeGeo.box(len, 0.12, 0.12), wood, Vector3(mx, y, mz), Vector3.ONE, Vector3(0, ry, 0)))
		var o := [minf(cx + a.x, cx + b.x) - 0.15, maxf(cx + a.x, cx + b.x) + 0.15, minf(cz + a.y, cz + b.y) - 0.15, maxf(cz + a.y, cz + b.y) + 0.15]
		colliders.append(o)
		obstacles.append(o)
	# 뒤쪽 가운데 열린 집 (정면 = 문 쪽). 집 회전은 키아트처럼 광장 쪽으로 살짝
	var house_id: String = pen_house.get(id, look.get("house", MapLayout.GARDEN["house"]))
	var he := Props.entry(house_id)
	# 2026-12-02 웹과 같게: 집은 정면으로 세워 뒤 울타리에 붙임 (비스듬히 돌리면 집 뒤 틈에 고양이가 숨음)
	var hry := 0.0
	var HS := Props.asset_scale(house_id) * hsc
	var hw2 := 5.0
	var hd2 := 5.0
	var hcx := 0.0
	var hcz := 0.0
	if not he.is_empty():
		var c := cos(hry)
		var sn := sin(hry)
		var a0 := INF
		var a1 := -INF
		var b0 := INF
		var b1 := -INF
		for bx in [he["bbox"]["min"][0], he["bbox"]["max"][0]]:
			for bz in [he["bbox"]["min"][2], he["bbox"]["max"][2]]:
				var rx: float = (bx * c + bz * sn) * HS
				var rz: float = (-bx * sn + bz * c) * HS
				a0 = minf(a0, rx)
				a1 = maxf(a1, rx)
				b0 = minf(b0, rz)
				b1 = maxf(b1, rz)
		hw2 = a1 - a0
		hd2 = b1 - b0
		hcx = (a0 + a1) / 2
		hcz = (b0 + b1) / 2
	var hz := z0 + 0.57 + hd2 / 2 - hcz
	var house_obj := Props.make({"asset": house_id, "x": cx - hcx, "z": hz, "s": hsc, "ry": hry}) if not he.is_empty() else null
	if house_obj:
		house_obj.position.y = LAWN
		g.add_child(house_obj)
		ambient.register_house(house_obj)
	var house_back := z0 + 0.57
	# 고양이가 서는 높이(집 바닥·계단)와 집 벽·기둥: 집 메시에 광선을 쏘아 한 번만 재 둠
	var tri = _house_triangles(house_obj)
	var surface := _sample_surface(tri, cx, cz, w, d, by)
	var cat_obstacles := _sample_walls(tri, by)
	# 플레이어도 집 벽을 못 뚫게: 고양이용 벽 조각을 충돌체에 (펜을 다시 지을 때 obstacles로 함께 지워짐)
	var wall_seen := {}
	for o in cat_obstacles:
		var wall_key := "%d:%d" % [roundi(o[0] * 8.0), roundi(o[2] * 8.0)]
		if wall_seen.has(wall_key): continue
		wall_seen[wall_key] = true
		colliders.append(o)
		obstacles.append(o)
	var pen := {"id": id, "cx": cx, "cz": cz, "w": w, "d": d, "group": g, "obstacles": obstacles, "garden": true, "surface": surface,
		"catObstacles": cat_obstacles, "baseY": by, "minX": x0 + 1.4, "maxX": x1 - 1.4, "minZ": house_back + 0.9, "maxZ": z1 - 1.4,
		"gate": Vector2(cx, z1), "litterPos": Vector2(x1 - 2.6, z1 - 1.9)}
	pens[id] = pen
	_add_pen_props(pen)
	# 쉼터 두 자리는 집 안
	var list := []
	for index in 2:
		var side := -1 if index == 0 else 1
		var spot := ToonMat.group(Vector3(cx + side * minf(1.4, hw2 / 4), by, house_back + 0.9 + hd2 * 0.35))
		add_child(spot)
		list.append({"id": "%s:shelter:%d" % [id, index], "pos": Vector2(spot.position.x, spot.position.z), "object": spot})
	pen["shelters"] = list


## 집 메시의 삼각형 (월드 좌표)
func _house_triangles(house_obj: Node3D):
	if house_obj == null:
		return null
	var faces := PackedVector3Array()
	for mi in house_obj.find_children("*", "MeshInstance3D", true, false):
		var xf: Transform3D = mi.global_transform
		for v in mi.mesh.get_faces():
			faces.append(xf * v)
	if faces.is_empty():
		return null
	var tm := TriangleMesh.new()
	tm.create_from_faces(faces)
	var box := AABB(faces[0], Vector3.ZERO)
	for v in faces:
		box = box.expand(v)
	return {"mesh": tm, "box": box}


## 마당 위 높이표(0.25 간격): 기본은 잔디 높이, 집 범위 안은 집 바닥 높이
func _sample_surface(tri, cx: float, cz: float, w: float, d: float, by: float) -> Dictionary:
	var step := 0.25
	var nx := ceili(w / step) + 1
	var nz := ceili(d / step) + 1
	var x0 := cx - w / 2
	var z0 := cz - d / 2
	var data := PackedFloat32Array()
	data.resize(nx * nz)
	data.fill(LAWN)
	if tri != null:
		var box: AABB = tri["box"]
		var top := minf(box.end.y, by + LAWN + 1.4)   # 지붕 아래·바닥 위에서 쏨 (바닥·계단만 맞도록)
		for i in nx:
			for k in nz:
				var x := x0 + i * step
				var z := z0 + k * step
				if x < box.position.x or x > box.end.x or z < box.position.z or z > box.end.z:
					continue
				var hit: Dictionary = tri["mesh"].intersect_segment(Vector3(x, top, z), Vector3(x, by - 0.5, z))
				if hit.is_empty():
					continue
				var hy: float = hit["position"].y - by   # 층 높이를 뺀 마당 기준 높이
				if hy > LAWN + 0.02 and hy < 1.2:
					data[i * nz + k] = hy
	return {"x0": x0, "z0": z0, "step": step, "nx": nx, "nz": nz, "data": data}


## 집 벽·기둥 찾기: 고양이 몸 높이에서 집을 가로·세로로 가로지르는 광선을 쏘아 맞은 곳을 작은 막힘 상자로
func _sample_walls(tri, by: float) -> Array:
	if tri == null:
		return []
	var box: AABB = tri["box"]
	var tm: TriangleMesh = tri["mesh"]
	var out := []
	var step := 0.25
	var half := 0.14
	var all_hits := func(a: Vector3, b: Vector3) -> Array:
		var hits := []
		var dir := (b - a).normalized()
		var p := a
		for guard in 32:
			var hit: Dictionary = tm.intersect_segment(p, b)
			if hit.is_empty():
				break
			hits.append(hit["position"])
			p = hit["position"] + dir * 0.01
		return hits
	for y in [by + 0.85, by + 1.25]:
		var z := box.position.z
		while z <= box.end.z:
			for h in all_hits.call(Vector3(box.position.x - 1, y, z), Vector3(box.end.x + 1, y, z)):
				out.append([h.x - half, h.x + half, z - step / 2, z + step / 2])
			z += step
		var x := box.position.x
		while x <= box.end.x:
			for h in all_hits.call(Vector3(x, y, box.position.z - 1), Vector3(x, y, box.end.z + 1)):
				out.append([x - step / 2, x + step / 2, h.z - half, h.z + half])
			x += step
	return out


## 고양이 이동 경로: 벽에 막히면 집 입구로 돌아서 가는 길을 찾음. 갈 수 없으면 false
func _route_cat(o: Dictionary, pen: Dictionary) -> bool:
	var obs: Array = pen.get("catObstacles", [])
	o["route"] = null
	if obs.is_empty():
		return true
	var a := Vector2(o["holder"].position.x, o["holder"].position.z)
	var b := Vector2(o["tx"], o["tz"])
	if not Navigation.segment_clear(a, a, obs, 0.3):
		var free = Navigation.free_point(a,obs,pen)
		if free == null: return false
		a = free
		o["holder"].position.x = a.x
		o["holder"].position.z = a.y
	if not Navigation.segment_clear(b, b, obs, 0.42):
		return false         # 목적지가 벽 속
	if Navigation.segment_clear(a, b, obs, 0.42):
		return true
	var r := Navigation.find_path(a, b, obs, {"minX": pen["minX"], "maxX": pen["maxX"], "minZ": pen["minZ"], "maxZ": pen["maxZ"]}, 0.5)
	if r.is_empty():
		return false
	o["route"] = r
	return true


## 고양이가 선 자리의 바닥 높이 (둥근 마당이 아니면 0)
func _surface_y(pen: Dictionary, x: float, z: float) -> float:
	var s = pen.get("surface")
	if s == null:
		return 0.0
	var i := roundi((x - s["x0"]) / s["step"])
	var k := roundi((z - s["z0"]) / s["step"])
	if i < 0 or k < 0 or i >= s["nx"] or k >= s["nz"]:
		return 0.0
	return s["data"][i * s["nz"] + k]


## 울타리 에셋을 한 변(길이 lw 또는 ld)에 이어 붙임. 길이에 맞게 조각 수를 정하고 살짝 늘이거나 줄임
func _fence_run(g: Node3D, asset: String, x: float, z: float, lw: float, ld: float) -> void:
	var e := Props.entry(asset)
	var along := lw >= ld
	var len := maxf(lw, ld)
	var L := maxf(0.2, (e["bbox"]["max"][0] - e["bbox"]["min"][0]) * Props.asset_scale(asset))
	var n := maxi(1, roundi(len / L))
	var piece := len / n
	for i in n:
		var t := -len / 2 + piece * (i + 0.5)
		var obj := Props.make({"asset": asset, "x": x + t if along else x, "z": z if along else z + t, "ry": 0.0 if along else PI / 2})
		obj.scale.x *= piece / L
		g.add_child(obj)


func _build_shelters(pen: Dictionary) -> void:
	var look: Dictionary = layout["places"]["home" if pen["id"] == "mine" else "neighbors"]
	var list := []
	for index in 2:
		var side := -1 if index == 0 else 1
		var x: float = pen["minX"] + .65 if side < 0 else pen["maxX"] - .65
		var z: float = pen["minZ"] + .55
		var hut := ToonMat.group(Vector3(x, pen.get("baseY", 0.0), z))
		var model := Props.make({"asset": look["shelter"]}) if look.get("shelter") else null
		if model:
			# 쉼터 자리(약 2.3×1.9)에 들어가도록 너무 크면 줄임
			var sb: Dictionary = Props.entry(look["shelter"])["bbox"]
			var SS := Props.asset_scale(look["shelter"])
			var k := minf(1, minf(2.3 / ((sb["max"][0] - sb["min"][0]) * SS), 1.9 / ((sb["max"][2] - sb["min"][2]) * SS)))
			model.position = Vector3.ZERO
			model.scale *= k
			hut.add_child(model)
		else:
			_box(2.1, .12, 1.75, 0xd6ad83, 0, .04, 0, hut)
			hut.add_child(ToonMat.mesh_node(ThreeGeo.cylinder(.72, .78, .12, 24), ToonMat.toon(0xf4c6cd), Vector3(0, .22, 0), Vector3(1, 1, .8)))
			for dx in [-.91, .91]:
				for dz in [-.7, .7]:
					_box(.12, 1.6, .12, 0xc99a66, dx, .12, dz, hut)
			hut.add_child(ToonMat.mesh_node(ThreeGeo.cone(1.55, .65, 4), ToonMat.toon(0xa9cbb9), Vector3(0, 1.92, 0), Vector3(1, 1, .85), Vector3(0, PI / 4, 0)))
		add_child(hut)
		list.append({"id": "%s:shelter:%d" % [pen["id"], index], "pos": Vector2(x, z), "object": hut})
	pen["shelters"] = list


func _build_pens() -> void:
	var home: Dictionary = layout["places"]["home"]
	build_pen("mine", home["x"], home["z"], 12, 9, "🏠 우리 집", 0xf5e6b8)
	_sync_home_zone()
	_build_litter_tray()
	var row: Dictionary = layout["places"]["neighbors"]
	var step: float = row.get("gw", 12.5) + row.get("gap", 1.6) if MapLayout.is_garden(row) else 12.0
	# 이웃 자리: slots가 있으면 집마다 따로, 없으면 row 기준 한 줄
	if not row.get("slots", []).is_empty():
		npc_slots = row["slots"]
	else:
		npc_slots = []
		for k in [-2, -1, 0, 1, 2]:
			npc_slots.append({"x": row["x"] + k * step, "z": row["z"]})
	npc_positions = npc_slots.map(func(q): return q["x"])
	npc_row_z = row["z"]
	pen_level = 1


func _sync_home_zone() -> void:
	var gate: Vector2 = pens["mine"]["gate"]
	zones = zones.filter(func(zone): return zone["id"] != "home")
	zones.append({"id":"home","x":gate.x,"z":gate.y+1.0,"r":1.2})
	_checked_position = Vector2(INF,INF)


func sync_pen(level: int, capacity: int, count: int) -> void:
	if pen_level != level:
		var previous: Dictionary = pens["mine"]
		var journey = destination
		cancel_journey()
		colliders = colliders.filter(func(o): return not previous["obstacles"].has(o))
		previous["group"].queue_free()
		for shelter in previous["shelters"]:
			shelter["object"].queue_free()
		litter_tray.queue_free()
		litter_label = null
		litter_key = null
		pen_sign = null
		pen_sign_key = null
		var home: Dictionary = layout["places"]["home"]
		build_pen("mine", home["x"], home["z"], 12 + (level - 1) * .8, 9 + (level - 1) * .3, "🏠 우리 집 Lv.%d" % level, 0xe0e8b9 if level >= 5 else 0xf5e6b8)
		_sync_home_zone()
		_build_litter_tray()
		pen_level = level
		for o in cat_objs.values():
			if o["pen"] == "mine":
				o["shelterId"] = null
				o["partnerId"] = null
				o["moving"] = false
				o["activity"] = "idle"
				o["wait"] = 2.0
		var p := Vector2(player.position.x, player.position.z)
		if not Navigation.segment_clear(p, p, colliders):
			var moved := false
			var r := .5
			while r <= 3 and not moved:
				for i in 16:
					var q := p + Vector2(cos(i * PI / 8), sin(i * PI / 8)) * r
					if Navigation.segment_clear(q, q, colliders):
						player.position = Vector3(q.x, T(q.x, q.y), q.y)
						moved = true
						break
				r += .5
		if journey != null:
			go_to_zone(journey)
	var key := "%d:%d:%d" % [level, capacity, count]
	if pen_sign_key == key:
		return
	var pen: Dictionary = pens["mine"]
	if pen_sign != null:
		pen_sign.queue_free()
	pen_sign = null   # "우리집" 표지는 띄우지 않음 (화면 최소화)
	pen_sign_key = key


func _build_litter_tray() -> void:
	var pen: Dictionary = pens["mine"]
	var lp: Vector2 = pen.get("litterPos", Vector2(pen["minX"] + .6, pen["maxZ"] - .4))
	var tray := ToonMat.group(Vector3(lp.x, pen.get("baseY", 0.0), lp.y))
	_box(2.1, .18, 1.4, 0x9cbda6, 0, .06, 0, tray)
	_box(1.85, .04, 1.15, 0xe6cfa3, 0, .25, 0, tray)
	for x in [-1, 1]:
		_box(.14, .2, 1.4, 0x9cbda6, x, .12, 0, tray)
	for z in [-.65, .65]:
		_box(2.1, .2, .14, 0x9cbda6, 0, .12, z, tray)
	_dress_litter_tray(tray)
	tray.scale = Vector3.ONE * LITTER_SCALE
	add_child(tray)
	litter_tray = tray
	litter_piles = ToonMat.group()
	tray.add_child(litter_piles)
	_bake_pen_tops()


## 화장실 모델(cat_litter_sandbox.glb)을 입힌다. 위 상자들은 숨겨서 남겨 두므로
## 위치·밟는 높이·클릭 범위는 예전과 똑같고, 모델은 상자 자리(2.1 × 1.4) 안에 맞춰 보이기만 한다.
func _dress_litter_tray(tray: Node3D) -> void:
	if not ResourceLoader.exists(LITTER_MODEL): return
	var scene = AssetPreload.get_resource(LITTER_MODEL)
	if not scene is PackedScene: return
	var model: Node3D = scene.instantiate()
	Props.toonify(model)
	for box in tray.get_children():
		if box is MeshInstance3D: box.visible = false
	var s := minf(2.1 / LITTER_MODEL_SIZE.x, 1.4 / LITTER_MODEL_SIZE.y)
	model.scale = Vector3.ONE * s
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		mi.set_meta("visual_only", true)
	tray.add_child(model)
	tray.set_meta("sand", Vector3(LITTER_SAND.x * s, LITTER_SAND.y * s, LITTER_SAND.z * s))


## 우리집 마당의 디딤돌·화장실 윗면을 높이표에 더한다: 고양이·집사가 파묻히지 않고 위로 밟고 지나가게
func _bake_pen_tops() -> void:
	if not pens.has("mine"): return
	var pen: Dictionary = pens["mine"]
	var surf = pen.get("surface")
	if surf == null: return
	if not surf.has("base"): surf["base"] = surf["data"].duplicate()
	var data: PackedFloat32Array = surf["base"].duplicate()
	var nodes := []
	if is_instance_valid(litter_tray): nodes.append(litter_tray)
	for o in prop_objects:
		if not is_instance_valid(o): continue
		var item: Dictionary = o.get_meta("prop", {})
		if "stepping_stone" in str(item.get("asset", "")) and absf(o.position.x - pen["cx"]) < pen["w"] / 2 and absf(o.position.z - pen["cz"]) < pen["d"] / 2:
			nodes.append(o)
	var by: float = pen.get("baseY", 0.0)
	for node in nodes:
		var faces := PackedVector3Array()
		for mi in node.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null or mi.has_meta("visual_only"): continue
			var xf: Transform3D = mi.global_transform
			for v in mi.mesh.get_faces(): faces.append(xf * v)
		if faces.is_empty(): continue
		var box := AABB(faces[0], Vector3.ZERO)
		for v in faces: box = box.expand(v)
		var tm := TriangleMesh.new()
		tm.create_from_faces(faces)
		for i in surf["nx"]:
			var x: float = surf["x0"] + i * surf["step"]
			if x < box.position.x or x > box.end.x: continue
			for k in surf["nz"]:
				var z: float = surf["z0"] + k * surf["step"]
				if z < box.position.z or z > box.end.z: continue
				var hit: Dictionary = tm.intersect_segment(Vector3(x, box.end.y + 0.1, z), Vector3(x, box.position.y - 0.1, z))
				if hit.is_empty(): continue
				var hy: float = hit["position"].y - by
				var idx: int = i * surf["nz"] + k
				if hy > data[idx] and hy < 1.2: data[idx] = hy
	surf["data"] = data


## 계단 모델 디딤판 높이 (집사·고양이가 계단 표면 위로 걷게)
const STAIR_INNER := 0.36   # 모델 폭 중 걷는 가운데 부분 (양옆 돌 벽 제외), 중심에서 폭 비율
const STAIR_NEAR := 0.6     # 계단 앞뒤로 높이를 부드럽게 이어 주는 거리 (m)
var _stairs: Array = []


func _bake_stairs() -> void:
	_stairs = []
	for o in prop_objects:
		if not is_instance_valid(o) or o.get_meta("prop", {}).get("asset", "") != "stone_wood_steps": continue
		var inv: Transform3D = o.global_transform.affine_inverse()
		var faces := PackedVector3Array()
		var local := AABB()
		var first := true
		for mi in o.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null: continue
			var xf: Transform3D = mi.global_transform
			for v in mi.mesh.get_faces():
				var wv: Vector3 = xf * v
				faces.append(wv)
				var lv: Vector3 = inv * wv
				if first: local = AABB(lv, Vector3.ZERO); first = false
				else: local = local.expand(lv)
		if faces.is_empty(): continue
		var box := AABB(faces[0], Vector3.ZERO)
		for v in faces: box = box.expand(v)
		var tm := TriangleMesh.new()
		tm.create_from_faces(faces)
		_stairs.append({"tm": tm, "inv": inv, "box": box, "local": local, "scale": o.global_transform.basis.get_scale().x})


## 계단 디딤판 위 높이. 계단 가운데가 아니면 -INF
func stair_y(x: float, z: float) -> float:
	for s in _stairs:
		var box: AABB = s["box"]
		if x < box.position.x or x > box.end.x or z < box.position.z or z > box.end.z: continue
		var lp: Vector3 = s["inv"] * Vector3(x, 0, z)
		var loc: AABB = s["local"]
		if absf(lp.x - loc.get_center().x) > loc.size.x * STAIR_INNER: continue
		var hit: Dictionary = s["tm"].intersect_segment(Vector3(x, box.end.y + 0.1, z), Vector3(x, box.position.y - 0.1, z))
		if not hit.is_empty(): return hit["position"].y
	return -INF


## 계단 근처인지 (높이를 부드럽게 따라갈지)
func near_stair(x: float, z: float) -> bool:
	for s in _stairs:
		if s["box"].grow(STAIR_NEAR).has_point(Vector3(x, s["box"].get_center().y, z)): return true
	return false


## 서 있는 높이: 지형, 계단 디딤판이 더 높으면 그 위
func stand_y(x: float, z: float) -> float:
	var y := T(x, z)
	var sy := stair_y(x, z)
	if sy > y and sy < y + 1.0: y = sy
	return y


## 집사 발 높이: 지형 + (우리집 마당 안이면) 디딤돌·화장실·집 바닥 같은 윗면
func walk_y(x: float, z: float) -> float:
	var y := stand_y(x, z)
	if pens.has("mine"):
		var pen: Dictionary = pens["mine"]
		var top := _surface_y(pen, x, z)
		if top > LAWN + 0.01: y = maxf(y, pen.get("baseY", 0.0) + top)
	return y


func sync_litter(state: Dictionary) -> void:
	var parts := []
	for item in state["items"]:
		parts.append("%s:%d" % [item["catId"], item["index"]])
	var key := "%d|%s" % [state["total"], "|".join(parts)]
	if key == litter_key:
		return
	litter_key = key
	for pile in litter_piles.get_children():
		pile.queue_free()
	if litter_label != null:
		litter_label.queue_free()
	for item in state["items"]:
		var rng := Rng.new(item["seed"])
		var px := rng.range_f(-.75, .75)
		var pz := rng.range_f(-.4, .4)
		var py := .3
		if litter_tray.has_meta("sand"):   # 화장실 모델의 모래 위에 놓이게
			var sand: Vector3 = litter_tray.get_meta("sand")
			px *= sand.x * .8 / .75
			pz *= sand.z * .8 / .4
			py = sand.y
		var pile := ToonMat.group(Vector3(px, py, pz))
		pile.set_meta("cleanCatId", item["catId"])
		for i in 3:
			pile.add_child(ToonMat.mesh_node(CatModel._cached("pile%d" % i, func(): return ThreeGeo.sphere(.14 - i * .035, 10, 8)), ToonMat.toon(0x987252), Vector3(i * .015, i * .1, 0), Vector3(1, .65, 1)))
		litter_piles.add_child(pile)
	var total: int = state["total"]
	litter_label = null
	if total:   # 치울 것이 있을 때만, 우리집 가까이 왔을 때만
		# 신분표 알약과 같은 모양의 알약 하나에 빗자루·글자·개수를 함께
		litter_label = LabelSprite.make_pills([["🧹 청소 %d" % total, "#fff3dc", UIKit.INK, UIKit.LINE]], .62)
		litter_label.position = Vector3(0, 1.6 / LITTER_SCALE, 0)   # 화장실이 커져도 글자 크기·높이는 그대로
		litter_label.scale /= LITTER_SCALE
		litter_tray.add_child(litter_label)
		_near(litter_label, "tray", 2.8)
	if state["items"].is_empty():
		if litter_tray.has_meta("cleanCatId"):
			litter_tray.remove_meta("cleanCatId")
	else:
		litter_tray.set_meta("cleanCatId", state["items"][0]["catId"])


## 이웃 우리는 게임 데이터가 정해진 뒤 만든다
func setup_npcs(npcs: Array) -> void:
	if npcs_built:
		return
	npcs_built = true
	var hairs := [0x7a4a2b, 0x2d2d3a, 0xd9803a, 0xb8a1e0, 0x5aa07a]
	var shirts := [0xf6a98d, 0x8cc7ee, 0xf3d36a, 0xe58fb5, 0xa6d9a0]
	# 이번 판 이웃 NPC: 7명 중에서 이웃 수만큼 무작위로, 겹치지 않게
	HumanModel.choose_npcs(npc_slots.size() if not npc_slots.is_empty() else 5)
	# 예전 이웃 앞치마 색: 집사(1번)와 겹치지 않게 2~8번 중에서 서로 다르게 무작위로
	var aprons := [2, 3, 4, 5, 6, 7, 8]
	aprons.shuffle()
	var row: Dictionary = layout["places"]["neighbors"]
	var garden_row := MapLayout.is_garden(row)
	for i in npcs.size():
		var n: Dictionary = npcs[i]
		var slot: Dictionary = npc_slots[i] if i < npc_slots.size() else {"x": npc_positions[i], "z": npc_row_z}
		var cx: float = slot["x"]
		var rz: float = slot["z"]
		var pid: String = "npc:" + n["id"]
		if slot.get("house"):
			pen_house[pid] = slot["house"]
		if slot.get("ry"):
			pen_house_ry[pid] = slot["ry"]
		build_pen(pid, cx, rz, 9, 7, "%s %s의 우리" % [n["icon"], n["name"]], 0xf0e0c0)
		var av: Node3D = HumanModel.build_npc(i)
		if av == null:
			av = HumanModel.build_legacy_npc(aprons[i % aprons.size()])
		if av == null:
			av = make_avatar(hairs[i % 5], shirts[i % 5], shirts[i % 5], 0x6b5a4a, 0xf3c9a6)
		# 둥근 마당이면 이웃은 마당 문 옆(앞쪽)에 서 있음
		var front: float = rz + row.get("gd", 12.0) / 2
		var ax: float = cx + 2.8 if garden_row else cx + 5.6
		var az: float = front + 1.3 if garden_row else rz + 3.7
		av.position = Vector3(ax, T(ax, az), az)
		av.rotation.y = 0.3
		av.set_meta("npcId", n["id"])
		add_child(av)
		npc_avatars.append(av)
		zones.append({"id": pid, "x": ax - 0.6 if garden_row else cx + 4.4, "z": az + 0.4 if garden_row else rz + 4.6, "r": 2.6})
		_near(_ring(ax, az, 0.9, 1.2, 24, 0xffffff, 0.8), pid, NEAR_RING)


## 이웃이 a→b로 걸어가도 되는지: 맵 안이고, 울타리·집·소품에 막히지 않음 (HumanModel 걸어다니기)
func npc_path_clear(a: Vector2, b: Vector2) -> bool:
	if b.x < BOUNDS["minX"] or b.x > BOUNDS["maxX"] or b.y < BOUNDS["minZ"] or b.y > BOUNDS["maxZ"]:
		return false
	return Navigation.segment_clear(a, b, colliders, 0.4)


## 이웃 인사: 이웃 고양이 목록을 열 때 집사 쪽을 보고 손 흔들기 (새 NPC 모델만)
func greet_npc(id) -> void:
	for av in npc_avatars:
		if av.get_meta("npcId") == id:
			if av.has_meta("human"):
				av.get_meta("human").greet(player.position)
			if player.has_meta("human"):
				player.get_meta("human").wave()   # 집사도 같이 손 흔들기
			return


# ───── 아바타 ─────
func make_avatar(hair, shirt, stripe, pants, skin) -> Node3D:
	var g := ToonMat.group()
	var inner := ToonMat.group()
	g.add_child(inner)
	var body_mat: Material = ToonMat.toon(shirt)
	if stripe != shirt:
		var r := Raster.new(8, 32)
		r.fill(ToonMat.color_of(shirt))
		var y := 2
		while y < 32:
			r.fill_rect(0, y, 8, 3, ToonMat.color_of(stripe))
			y += 8
		body_mat = ToonMat.toon(Color(1, 1, 1), {"map": r.texture()})
	inner.add_child(ToonMat.mesh_node(CatModel._cached("avbody", func(): return ThreeGeo.capsule(0.34, 0.5, 6, 12)), body_mat, Vector3(0, 1.05, 0)))
	var legs := []
	for s in [-1, 1]:
		var l := ToonMat.group(Vector3(s * 0.17, 0.62, 0))
		l.add_child(ToonMat.mesh_node(CatModel._cached("avleg", func(): return ThreeGeo.capsule(0.13, 0.35, 4, 8)), ToonMat.toon(pants), Vector3(0, -0.3, 0)))
		l.add_child(ToonMat.mesh_node(CatModel._cached("avshoe", func(): return ThreeGeo.sphere(0.17, 10, 8)), ToonMat.toon(0x3b5ac2), Vector3(0, -0.6, 0.06), Vector3(1, 0.6, 1.4)))
		inner.add_child(l)
		legs.append(l)
	var arms := []
	for s in [-1, 1]:
		var a := ToonMat.group(Vector3(s * 0.44, 1.35, 0))
		a.add_child(ToonMat.mesh_node(CatModel._cached("avarm", func(): return ThreeGeo.capsule(0.1, 0.32, 4, 8)), ToonMat.toon(shirt), Vector3(0, -0.22, 0)))
		inner.add_child(a)
		arms.append(a)
	var head := ToonMat.group(Vector3(0, 1.95, 0))
	inner.add_child(head)
	head.add_child(ToonMat.mesh_node(CatModel._cached("avface", func(): return ThreeGeo.sphere(0.46, 20, 16)), ToonMat.toon(skin), Vector3.ZERO, Vector3(1.08, 1, 1)))
	head.add_child(ToonMat.mesh_node(CatModel._cached("avhair", func(): return ThreeGeo.sphere(0.5, 20, 12, 0, TAU, 0, PI * 0.62)), ToonMat.toon(hair), Vector3(0, 0.07, -0.04), Vector3(1.1, 1.05, 1.06)))
	head.add_child(ToonMat.mesh_node(CatModel._cached("avbangs", func(): return ThreeGeo.sphere(0.47, 16, 8, 0, TAU, 0, PI * 0.32)), ToonMat.toon(hair), Vector3(0, 0.04, 0.1), Vector3.ONE, Vector3(0.4, 0, 0)))
	for s in [-1, 1]:
		head.add_child(ToonMat.mesh_node(CatModel._cached("aveye", func(): return ThreeGeo.sphere(0.06, 8, 6)), ToonMat.basic(0x2a2020), Vector3(s * 0.17, -0.02, 0.42), Vector3(0.9, 1.4, 0.6)))
	head.add_child(ToonMat.mesh_node(CatModel._cached("aveye", func(): return ThreeGeo.sphere(0.06, 8, 6)), ToonMat.toon(0xf08a4c), Vector3(0, -0.12, 0.47)))
	g.set_meta("legs", legs)
	g.set_meta("arms", arms)
	g.set_meta("head", head)
	g.set_meta("inner", inner)
	return g


# ───── 입력 ─────
const MOVE_KEYS := {KEY_W: "w", KEY_A: "a", KEY_S: "s", KEY_D: "d", KEY_UP: "arrowup", KEY_DOWN: "arrowdown", KEY_LEFT: "arrowleft", KEY_RIGHT: "arrowright"}


func handle_key(event: InputEventKey) -> bool:
	var k = MOVE_KEYS.get(event.physical_keycode if event.physical_keycode != 0 else event.keycode)
	if k == null:
		return false
	if not event.pressed:
		keys.erase(k)
		return true
	keys[k] = true
	cancel_journey(true)
	return true


## 우클릭: 누른 땅으로 걸어감 (누른 채 끌면 목적지를 계속 바꿈)
func _right_move(screen: Vector2) -> void:
	if not enabled or held_cat != "": return
	var gp = _ground_hit(camera.project_ray_origin(screen), camera.project_ray_normal(screen))
	if gp == null or absf(gp.x) > ground_size.x / 2 or absf(gp.z) > ground_size.y / 2: return
	stop_watching()
	cancel_journey()
	set_route(Vector2(gp.x, gp.z))
	if fx and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and _right_fx_at.distance_to(screen) > 40:
		_right_fx_at = screen
		fx.click_ripple(Vector2(gp.x, gp.z))


var _right_fx_at := Vector2(-999, -999)
var _right_route_at := Vector2(-999, -999)


func handle_pointer(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var step := -ZOOM_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else ZOOM_STEP
		zoom = clampf(snappedf(zoom + step, 0.01), ZOOM_MIN, ZOOM_MAX)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			_right_fx_at = Vector2(-999, -999)
			_right_route_at = event.position
			_right_move(event.position)
		return
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT):
		if _right_route_at.distance_to(event.position) > 14:
			_right_route_at = event.position
			_right_move(event.position)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_down = event.position
			_last_x = event.position.x
			_pointer_at = event.position
			_press_cat = pen_cat_at(event.position) if enabled else ""
		else:
			var start = _down
			_down = null
			_press_cat = ""
			if held_cat != "":
				drop_held_cat()
				return
			if start == null or start.distance_to(event.position) > 6:
				return
			if not enabled:
				return
			pick(event.position)
	elif event is InputEventMouseMotion and held_cat != "":
		_pointer_at = event.position
		_drag_held_cat(event.position)
	elif event is InputEventMouseMotion and _down != null and _press_cat != "":
		_pointer_at = event.position
		# 고양이를 누른 채 끌기 시작하면 바로 들어 올림
		if _down.distance_to(event.position) > DRAG_START_PX:
			var id := _press_cat
			_press_cat = ""
			_start_hold(id)
	elif event is InputEventMouseMotion and _down != null and follow_cat_id != null:
		orbit += (event.position.x - _last_x) * .012
		_last_x = event.position.x


func release_pointer() -> void:
	_down = null
	_press_cat = ""
	if held_cat != "": drop_held_cat()


## 화면 좌표 아래에 있는 우리 집 울타리 안 고양이 (산책·귀가 중인 고양이는 제외)
func pen_cat_at(screen: Vector2) -> String:
	var origin := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var best_t := INF
	var best := ""
	for o in cat_objs.values():
		if o["pen"] != "mine": continue
		if activities and (activities.followers.has(o["id"]) or activities.returning.has(o["id"])): continue
		for mi in o["holder"].find_children("*", "MeshInstance3D", true, false):
			var aabb: AABB = mi.global_transform * mi.get_aabb()
			var hit = aabb.intersects_ray(origin, dir)
			if hit != null and (hit - origin).length() < best_t:
				best_t = (hit - origin).length()
				best = o["id"]
	return best


func _start_hold(id: String) -> void:
	var o = cat_objs.get(id)
	if o == null: return
	held_cat = id
	_held_from = o["holder"].position
	o["moving"] = false
	o["route"] = null
	o["partnerId"] = null
	o["shelterId"] = null
	o["activity"] = "idle"
	o["holder"].position.y = _held_from.y + HOLD_LIFT
	_hook("on_sound", ["pet"])
	_hold_fx_t = 0.0
	_drag_held_cat(_pointer_at)
	_hook("on_cat_hold", ["lift", id])


## 들고 있는 고양이를 손가락 아래 바닥(울타리 안)으로 옮김
func _drag_held_cat(screen: Vector2) -> void:
	var o = cat_objs.get(held_cat)
	if o == null:
		held_cat = ""
		return
	var pen: Dictionary = pens[o["pen"]]
	var floor_y: float = pen.get("baseY", 0.0)
	# 우리 바닥은 지형 위에 올라가 있어서, 들기 전 고양이가 서 있던 높이의 평면에 손가락을 투영
	var hit = Plane(Vector3.UP, _held_from.y).intersects_ray(camera.project_ray_origin(screen), camera.project_ray_normal(screen))
	if hit == null: return
	var p := Vector2(clampf(hit.x, pen["minX"], pen["maxX"]), clampf(hit.z, pen["minZ"], pen["maxZ"]))
	var y := floor_y + _surface_y(pen, p.x, p.y) + HOLD_LIFT
	o["holder"].position = Vector3(p.x, y, p.y)


## 내려놓기: 집·물건과 겹치면 가까운 빈 자리로, 그것도 없으면 원래 자리로
func drop_held_cat() -> void:
	var o = cat_objs.get(held_cat)
	held_cat = ""
	if o == null: return
	var pen: Dictionary = pens[o["pen"]]
	var h: Node3D = o["holder"]
	var p := Vector2(h.position.x, h.position.z)
	var obs: Array = pen.get("catObstacles", [])
	var ok := func(q: Vector2) -> bool:
		return q.x >= pen["minX"] and q.x <= pen["maxX"] and q.y >= pen["minZ"] and q.y <= pen["maxZ"] 			and (obs.is_empty() or Navigation.segment_clear(q, q, obs, 0.42)) and cat_body_clear(q, o["id"])
	var spot = p if ok.call(p) else null
	var r := 0.4
	while spot == null and r <= 2.0:
		for k in 12:
			var q := p + Vector2.from_angle(TAU * k / 12.0) * r
			if ok.call(q):
				spot = q
				break
		r += 0.4
	if spot == null: spot = Vector2(_held_from.x, _held_from.z)
	h.position = Vector3(spot.x, pen.get("baseY", 0.0) + _surface_y(pen, spot.x, spot.y), spot.y)
	o["moving"] = false
	o["wait"] = 1.5
	_hook("on_sound", ["store"])
	_hook("on_cat_hold", ["drop", o["id"]])


func pick(screen: Vector2) -> void:
	var origin := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	if activities and activities.pick_tea_chair(origin,dir): return
	var roots: Array = []
	for o in cat_objs.values():
		roots.append(o["holder"])
	for o in shop_display.values():
		roots.append(o["holder"])
	roots.append_array(npc_avatars)
	roots.append(litter_tray)
	roots.append_array(clickables)
	var best_t := INF
	var best: Node = null
	for r in roots:
		for mi in r.find_children("*", "MeshInstance3D", true, false):
			var aabb: AABB = mi.global_transform * mi.get_aabb()
			var hit = aabb.intersects_ray(origin, dir)
			if hit != null:
				var t: float = (hit - origin).length()
				if t < best_t:
					best_t = t
					best = mi
	var o: Node = best
	while o != null:
		if o.has_meta("cleanCatId"):
			_hook("on_clean", [o.get_meta("cleanCatId")])
			return
		if o.has_meta("catId"):
			_hook("on_cat", [o.get_meta("catId")])
			return
		if o.has_meta("npcId"):
			_hook("on_zone", ["npc:" + o.get_meta("npcId"), true])
			return
		if o.has_meta("zoneId"):
			_hook("on_zone", [o.get_meta("zoneId"), true])
			return
		o = o.get_parent()
		if o == self:
			break
	if activities and activities.pick_bench(origin, dir): return
	var gp = _ground_hit(origin, dir)
	if gp != null and absf(gp.x) <= ground_size.x / 2 and absf(gp.z) <= ground_size.y / 2:
		stop_watching()
		cancel_journey()
		set_route(Vector2(gp.x, gp.z))
		if fx:
			fx.click_ripple(Vector2(gp.x, gp.z))


## 광선과 지형 바닥의 교점 (웹: ground 메시 raycast). 0.25 간격으로 나아가다 넘으면 이분법
func _ground_hit(origin: Vector3, dir: Vector3):
	if dir.y >= -1e-6:
		return null
	var t := 0.0
	var prev := origin
	while t < 400:
		t += 0.25
		var p := origin + dir * t
		if p.y <= ground_mesh_y(p.x, p.z):
			var lo := t - 0.25
			var hi := t
			for i in 20:
				var mid := (lo + hi) / 2
				var q := origin + dir * mid
				if q.y <= ground_mesh_y(q.x, q.z):
					hi = mid
				else:
					lo = mid
			return origin + dir * hi
		prev = p
	return null


func snap_camera() -> void:
	cam_pos = player.position
	place_camera()


func place_camera() -> void:
	var o := orbit if follow_cat_id != null else 0.0
	camera.position = Vector3(cam_pos.x + sin(o) * view_distance * 1.08, view_distance * .88 + cam_pos.y, cam_pos.z + cos(o) * view_distance * 1.08)
	camera.look_at(Vector3(cam_pos.x, 1 + cam_pos.y, cam_pos.z - 0.5))


func teleport(x: float, z: float) -> void:
	player.position = Vector3(x, T(x, z), z)
	cancel_journey()
	snap_camera()


func player_xz() -> Vector2:
	return Vector2(player.position.x, player.position.z)


func zone_pos(id: String):
	for z in zones:
		if z["id"] == id:
			return Vector2(z["x"], z["z"])
	return null


func can_open(tab: String) -> bool:
	return Locations.can_open_at(tab, player_xz(), zones)


func near_zone(id: String) -> bool:
	for z in Locations.nearby_zones(player_xz(), zones):
		if z["id"] == id:
			return true
	return false


func go_to_zone(id: String) -> bool:
	var zone = null
	for z in zones:
		if z["id"] == id:
			zone = z
	if zone == null:
		return false
	stop_watching()
	keys = {}
	if not set_route(Vector2(zone["x"], zone["z"])):
		return false
	destination = id
	if fx:
		fx.set_journey(([target] if target != null else []) + waypoints, Vector2(zone["x"], zone["z"]))
	_hook("on_journey", [id])
	return true


func set_route(end: Vector2) -> bool:
	# 집사가 건물 여유 안에 서 있으면(예: 도서관 앞 장소 자리) 가장 가까운 빈 곳까지 먼저 걸어 나가서 출발
	var start := player_xz()
	var s2 = Navigation.free_point(start, colliders, BOUNDS)
	if s2 == null:
		return false
	var end_point = Navigation.free_point(end,colliders,BOUNDS)
	if end_point == null: return false
	waypoints = Navigation.find_path(s2, end_point, colliders, BOUNDS)
	if not waypoints.is_empty() and s2 != start:
		waypoints.push_front(s2)
	target = waypoints.pop_front() if not waypoints.is_empty() else null
	route_active = target != null
	_checked_position = Vector2(INF,INF)
	return target != null


func cancel_journey(manual := false) -> void:
	if manual:
		for id in route_suppressed_zones: inside.erase(id)
		route_suppressed_zones.clear()
	route_active = false
	_checked_position = Vector2(INF,INF)
	if activities: activities.pending_seat = {}
	target = null
	waypoints = []
	destination = null
	if fx:
		fx.clear_journey()
	_hook("on_journey", [null])


# ───── 고양이 동기화 ─────
## The display uses live shop IDs: refreshed/bred cats leave with the list.
func sync_shop_cats(cats: Array) -> void:
	var slots := _shop_display_slots()
	var selected := []
	var designs := {}
	for cat in cats:
		var design := GameState.shop_design_key(cat)
		if designs.has(design): continue
		designs[design] = true
		selected.append(cat)
		if selected.size() >= mini(3,slots.size()): break
	var desired := {}
	for i in selected.size(): desired[selected[i]["id"]] = {"cat":selected[i],"slot":i}
	for id in shop_display.keys():
		if not desired.has(id) or shop_display[id]["key"] != key_of(desired[id]["cat"]):
			shop_display[id]["holder"].queue_free()
			shop_display.erase(id)
	for id in desired:
		var d: Dictionary = desired[id]
		if not shop_display.has(id):
			var holder := Node3D.new()
			var root := CatModel.build(d["cat"])
			holder.add_child(root)
			holder.scale = Vector3.ONE * .53
			holder.set_meta("catId",id)
			add_child(holder)
			shop_display[id] = {"holder":holder,"root":root,"key":key_of(d["cat"]),"slot":d["slot"]}
		var object: Dictionary = shop_display[id]
		object["slot"] = d["slot"]
		object["holder"].position = slots[d["slot"]]["position"]
		object["holder"].rotation.y = slots[d["slot"]]["rotation"]


func _shop_display_slots() -> Array:
	var look: Dictionary = layout["places"]["breed"]
	var rotation := float(look.get("ry",0))
	var scale_factor: float = look.get("s",1.0)*Props.asset_scale(look.get("model","cat_shelter_pavilion"))
	var xf := Transform3D(Basis(Vector3.UP,rotation).scaled(Vector3.ONE*scale_factor),Vector3(look["x"],T(look["x"],look["z"]),look["z"]))
	# Measured cushion surfaces in the existing pavilion GLB, below the roof.
	var slots := [{"position":xf*Vector3(-.35,.451,.10),"rotation":rotation+.4},
		{"position":xf*Vector3(.15,.44,-.30),"rotation":rotation-.3}]
	for prop in prop_objects:
		if prop.get_meta("prop",{}).get("asset","") == "cat_scratch_post" and Vector2(prop.position.x-look["x"],prop.position.z-look["z"]).length()<9:
			slots.append({"position":_tower_cushion_center(prop),"rotation":prop.rotation.y+.35})
			break
	return slots


func _tower_cushion_center(prop: Node3D) -> Vector3:
	if prop.has_meta("cushion_center"): return prop.get_meta("cushion_center")
	var point := prop.to_global(Vector3(0,.65,0))
	var triangles = _house_triangles(prop)
	if triangles != null:
		var box: AABB = triangles["box"]
		var hit: Dictionary = triangles["mesh"].intersect_segment(Vector3(point.x,box.end.y+.1,point.z),Vector3(point.x,box.position.y-.1,point.z))
		if not hit.is_empty(): point.y = hit["position"].y-.015
	prop.set_meta("cushion_center",point)
	return point


func _update_shop_cats(dt: float, t: float) -> void:
	for object in shop_display.values():
		var slot: int = object["slot"]
		var holder: Node3D = object["holder"]
		object["root"].tick(t,"hide",false,dt,_should_animate(holder.position+Vector3(0,.5,0),1.0,slot))


func key_of(c: Dictionary) -> String:
	return "%s|%s|%s" % [c["id"], "baby" if c.get("personality") == null else str(c["personality"]), ModelCat.model_path(c) + "|" + ModelCat.coat_name(c)]


func cat_body_clear(point: Vector2, except_id := "") -> bool:
	# 고양이끼리는 코끝 정도만 살짝 닿게: 몸통이 겹치지 않는 거리
	for other in cat_objs.values():
		if other["id"] == except_id: continue
		var h: Node3D = other["holder"]
		if point.distance_squared_to(Vector2(h.position.x,h.position.z)) < CAT_SPACING*CAT_SPACING: return false
	return true


func _cat_spot_ok(pen: Dictionary, p: Vector2) -> bool:
	var obs: Array = pen.get("catObstacles", [])
	return (obs.is_empty() or Navigation.segment_clear(p, p, obs, 0.42)) and cat_body_clear(p)


## desired: [{cat, pen}]
func sync(desired: Array) -> void:
	var want := {}
	for d in desired:
		want[d["cat"]["id"]] = d
	# 같은 우리에서 모습만 바뀌는 고양이(아기 → 성묘)는 서 있던 자리·방향을 그대로 이어받음
	# (산책 중 성장한 고양이가 우리 안으로 순간 이동해 집으로 돌아간 것처럼 보이던 문제)
	var kept := {}
	for id in cat_objs.keys():
		var o: Dictionary = cat_objs[id]
		var d = want.get(id)
		if d == null or d["pen"] != o["pen"] or o["key"] != key_of(d["cat"]):
			if d != null and d["pen"] == o["pen"]:
				kept[id] = {"position": o["holder"].position, "rotation": o["holder"].rotation.y}
			o["holder"].queue_free()
			cat_objs.erase(id)
	for d in desired:
		if cat_objs.has(d["cat"]["id"]) or not pens.has(d["pen"]):
			continue
		var pen: Dictionary = pens[d["pen"]]
		var root := CatModel.build(d["cat"])
		var holder := ToonMat.group()
		holder.add_child(root)
		holder.scale = Vector3.ONE * CAT_SCALE
		var p := Vector2(lerpf(pen["minX"], pen["maxX"], randf()), lerpf(pen["minZ"], pen["maxZ"], randf()))
		for k in 60:   # 집 벽 속에 놓이지 않게
			if _cat_spot_ok(pen, p):
				break
			p = Vector2(lerpf(pen["minX"], pen["maxX"], randf()), lerpf(pen["minZ"], pen["maxZ"], randf()))
		holder.position = Vector3(p.x, pen.get("baseY", 0.0) + _surface_y(pen, p.x, p.y), p.y)
		holder.rotation.y = randf() * 6.28
		if kept.has(d["cat"]["id"]):
			holder.position = kept[d["cat"]["id"]]["position"]
			holder.rotation.y = kept[d["cat"]["id"]]["rotation"]
		holder.set_meta("catId", d["cat"]["id"])
		add_child(holder)
		var behavior := Behavior.of(d["cat"].get("personality"))
		cat_objs[d["cat"]["id"]] = {"id": d["cat"]["id"], "holder": holder, "root": root, "behavior": behavior,
			"personality": d["cat"].get("personality"), "activity": "idle", "duration": behavior["rest"], "pen": d["pen"],
			"key": key_of(d["cat"]), "wait": randf() * behavior["rest"], "tx": 0.0, "tz": 0.0, "moving": false,
			"speed": behavior["speed"], "partnerId": null, "shelterId": null, "socialUntil": 0.0, "chaseUntil": 0.0,
			"route": null, "routeAt": 0.0}
	if follow_cat_id != null and not cat_objs.has(follow_cat_id):
		stop_watching()


func react(id: String, action: String) -> void:
	var o = cat_objs.get(id)
	if o == null:
		return
	o["root"].react(action)
	o["moving"] = false
	o["wait"] = 5.0
	o["activity"] = "care"
	o["partnerId"] = null
	o["shelterId"] = null


## 화면 좌표 (이펙트용). 안 보이면 null
func cat_screen_pos(id, lift := 1.4):
	var o = cat_objs.get(id)
	if o == null:
		return null
	var p: Vector3 = o["holder"].global_position + Vector3(0, lift, 0)
	if camera.is_position_behind(p):
		return null
	return camera.unproject_position(p)


func player_screen_pos(lift := 1.2) -> Vector2:
	return camera.unproject_position(player.position + Vector3(0, lift, 0))


func activity_of(id) -> String:
	var o = cat_objs.get(id)
	if o != null and o["moving"] and o["activity"] == "shelter":
		return "조용한 쉼터로 가요"
	if o != null and o["moving"] and o["partnerId"] != null:
		return "친구에게 다가가요"
	return Behavior.ACTIVITY_NAMES.get(o["activity"] if o != null else "idle", Behavior.ACTIVITY_NAMES["idle"])


func focus_cat(id: String) -> void:
	if cat_objs.has(id):
		if follow_cat_id != null: stop_watching()
		var root = cat_objs[id]["root"]
		if root is ModelCat: root.set_portrait_lighting(true)
		follow_cat_id = id
		orbit = 0
		target = null
		keys = {}
		_hook("on_focus", [id])


func stop_watching() -> void:
	if follow_cat_id == null:
		return
	if cat_objs.has(follow_cat_id):
		var root = cat_objs[follow_cat_id]["root"]
		if root is ModelCat: root.set_portrait_lighting(false)
	follow_cat_id = null
	_hook("on_focus", [null])


# ───── 프레임 ─────
func _process(delta: float) -> void:
	if suspended:
		return
	var dt := minf(0.1, delta)
	elapsed += dt
	var t := elapsed
	_frame_no += 1
	if delta > 0:
		_fps_est = lerpf(_fps_est, 1.0 / delta, 0.05)
	ambient.update(dt,t,player.position)
	_move_player(dt, t)
	activities.update(dt,t)
	var followed = cat_objs.get(follow_cat_id) if follow_cat_id != null else null
	var anchor: Vector3 = followed["holder"].position if followed != null else player.position
	cam_pos = cam_pos.lerp(anchor, 1 - exp(-dt * 4))
	view_distance = lerpf(view_distance, 7.5 if followed != null else 13.5 * zoom, 1 - exp(-dt * 4))
	# 세로 화면(모바일)은 가로 시야를 고정해 마을이 너무 확대되지 않게
	var vps := get_viewport().get_visible_rect().size
	var portrait := vps.y > vps.x
	camera.keep_aspect = Camera3D.KEEP_WIDTH if portrait else Camera3D.KEEP_HEIGHT
	camera.fov = 40.0 if portrait else 36.0
	if not cinema: place_camera()
	if snow: snow.follow(camera)
	_frustum = camera.get_frustum()
	var marker := pen_upgrade_anchor + Vector3(0, 2.3, 0)
	var vp := get_viewport().get_visible_rect().size
	var sp := camera.unproject_position(marker)
	var visible := not camera.is_position_behind(marker) and sp.x >= 0 and sp.x <= vp.x and sp.y >= 0 and sp.y <= vp.y
	_hook("on_pen_anchor", [{"x": sp.x, "y": sp.y, "visible": visible}])
	_update_cats(dt, t)
	_update_shop_cats(dt, t)
	for av in npc_avatars:
		if av.has_meta("npcModel"):
			av.get_meta("human").update(dt, false, _should_animate(av.position + Vector3(0, 1.2, 0), 1.6, av.get_instance_id()), self)
			continue
		av.get_meta("inner").position.y = sin(t * 2 + av.position.x) * (0.01 if av.has_meta("human") else 0.03)
		av.get_meta("head").rotation.z = sin(t * 1.3 + av.position.x) * 0.06
	for p in pulsers:
		if p.visible: WorldFx.animate_halo(p,t)
	check_zones()
	if _frame_no % 6 == 0:
		_update_near()


const NEAR_RING := 7.0    # 도착 표시(바닥 고리)는 가까이 오면
const NEAR_HOME := 9.0    # 우리집 화장실 표시는 우리 근처에서


## 이름표·바닥 표시는 그 장소에 도착(또는 가까이)했을 때만 보이게
func _near(node: Node3D, zone_id: String, dist := -1.0) -> void:
	near_items.append({"node": node, "zone": zone_id, "dist": dist})
	node.visible = false


func near_home(dist := NEAR_HOME) -> bool:
	if not pens.has("mine"):
		return false
	var pen: Dictionary = pens["mine"]
	return player_xz().distance_to(Vector2(pen["cx"], pen["cz"])) < dist + maxf(pen["w"], pen["d"]) * 0.35


## 집 팻말 가까이에 서 있을 때 (우리 확장 버튼)
func at_gate(dist := 2.2) -> bool:
	if not pens.has("mine"):
		return false
	return player_xz().distance_to(Vector2(pen_upgrade_anchor.x, pen_upgrade_anchor.z)) < dist


func _update_near() -> void:
	var p := player_xz()
	near_items = near_items.filter(func(it): return is_instance_valid(it["node"]))
	for it in near_items:
		var show := false
		if it["zone"] == "home":
			show = near_home(it["dist"])
		elif it["zone"] == "tray":   # 화장실 바로 앞에 갔을 때만
			var tp: Vector3 = litter_tray.global_position
			show = p.distance_to(Vector2(tp.x, tp.z)) < it["dist"]
		else:
			for z in zones:
				if z["id"] == it["zone"]:
					var d := p.distance_to(Vector2(z["x"], z["z"]))
					show = d < (it["dist"] if it["dist"] > 0 else z["r"] + 0.6)
					break
		it["node"].visible = show


func _move_player(dt: float, t: float) -> void:
	var p := player
	var dx := 0.0
	var dz := 0.0
	var follows_route := false
	if enabled and not (movement_lock.is_valid() and movement_lock.call()):
		dx = stick.x
		dz = stick.y
		if keys.has("w") or keys.has("arrowup"):
			dz -= 1
		if keys.has("s") or keys.has("arrowdown"):
			dz += 1
		if keys.has("a") or keys.has("arrowleft"):
			dx -= 1
		if keys.has("d") or keys.has("arrowright"):
			dx += 1
		if dx == 0 and dz == 0 and target != null:
			follows_route = true
			var ex: float = target.x - p.position.x
			var ez: float = target.y - p.position.z
			var dist := sqrt(ex * ex + ez * ez)
			if dist < 0.1:
				target = waypoints.pop_front() if not waypoints.is_empty() else null
			else:
				dx = ex / dist
				dz = ez / dist
	var moving := dx != 0 or dz != 0
	if activities and activities.seated:
		if moving: activities.stand_up()
		else: activities.update_seated(dt); return
	if moving:
		stop_watching()
		var l := sqrt(dx * dx + dz * dz)
		if l > 1:
			dx /= l
			dz /= l
		var spd := PLAYER_SPEED * dt
		if follows_route and target != null:
			spd = minf(PLAYER_SPEED * dt, Vector2(target.x - p.position.x, target.y - p.position.z).length())
		_try_move(dx * spd, 0)
		_try_move(0, dz * spd)
		if activities.seated: activities.update_seated(dt); return
		var wy := walk_y(p.position.x, p.position.z)   # 계단·층 높이, 디딤돌·화장실 윗면 따라가기
		p.position.y = lerpf(p.position.y, wy, minf(1, dt * 14)) if near_stair(p.position.x, p.position.z) else wy
		var ang := atan2(dx, dz)
		var da := ang - p.rotation.y
		da = atan2(sin(da), cos(da))
		p.rotation.y += da * minf(1, dt * 12)
	if p.has_meta("human"):
		# Blender 캐릭터: 걷기 동작은 모델 애니메이션이 담당
		p.get_meta("human").update(dt, moving)
		p.get_meta("inner").position.y = 0.0 if moving else sin(t * 2) * 0.01
		return
	var sw := sin(t * 12) * 0.7 if moving else 0.0
	var legs: Array = p.get_meta("legs")
	var arms: Array = p.get_meta("arms")
	legs[0].rotation.x = sw
	legs[1].rotation.x = -sw
	arms[0].rotation.x = -sw * 0.8
	arms[1].rotation.x = sw * 0.8
	p.get_meta("inner").position.y = absf(sin(t * 12)) * 0.08 if moving else sin(t * 2) * 0.015


## 이번 프레임에 이 캐릭터의 뼈대를 갱신할지 (화면 밖이면 건너뜀, 많을 때는 번갈아 갱신)
func _should_animate(pos: Vector3, radius: float, salt: int, always_near := false) -> bool:
	for plane in _frustum:
		if plane.distance_to(pos) > radius:
			return false
	if always_near:
		return true
	var interval := clampi(int(_fps_est / ANIM_TARGET_HZ), 1, 4)
	if camera.position.distance_to(pos) > ANIM_FAR:
		interval = maxi(interval, 2)
	return (_frame_no + salt) % interval == 0


func _try_move(dx: float, dz: float) -> void:
	if activities and activities.seated: return
	var nx := clampf(player.position.x + dx, BOUNDS["minX"], BOUNDS["maxX"])
	var nz := clampf(player.position.z + dz, BOUNDS["minZ"], BOUNDS["maxZ"])
	var r := 0.4
	var px := player.position.x
	var pz := player.position.z
	for c in colliders:
		if nx < c[0]-r or nx > c[1]+r or nz < c[2]-r or nz > c[3]+r: continue
		var next_point := Vector2(nx,nz)
		var current := Vector2(px,pz)
		var rect: Array = c
		if c.size() > 6:
			next_point = (next_point-c[4]).rotated(c[5])
			current = (current-c[4]).rotated(c[5])
			rect = c[6]
		if not Navigation.segment_clear(Vector2(nx,nz),Vector2(nx,nz),[c],r):
			if Navigation.segment_clear(Vector2(px,pz),Vector2(px,pz),[c],r): return
			var now_depth := minf(minf(current.x-(rect[0]-r),(rect[1]+r)-current.x),minf(current.y-(rect[2]-r),(rect[3]+r)-current.y))
			var next_depth := minf(minf(next_point.x-(rect[0]-r),(rect[1]+r)-next_point.x),minf(next_point.y-(rect[2]-r),(rect[3]+r)-next_point.y))
			if next_depth > now_depth+1e-4: return

	player.position.x = nx
	player.position.z = nz


func _update_cats(dt: float, t: float) -> void:
	var salt := 0
	for o in cat_objs.values():
		if activities and (activities.followers.has(o["id"]) or activities.returning.has(o["id"])): continue
		if o["id"] == held_cat:
			o["root"].tick(t, "held", false, dt)
			_hold_fx_t += dt
			if _hold_fx_t >= HOLD_FX_EVERY:
				_hold_fx_t = 0.0
				_hook("on_cat_hold", ["carry", o["id"]])
			continue
		var pen: Dictionary = pens[o["pen"]]
		var h: Node3D = o["holder"]
		var root: CatModel = o["root"]
		var behavior: Dictionary = o["behavior"]
		salt += 1
		var animate := _should_animate(h.position + Vector3(0, 0.6, 0), 1.2, salt, o["id"] == follow_cat_id)
		h.position.y = lerpf(h.position.y, pen.get("baseY", 0.0) + _surface_y(pen, h.position.x, h.position.z), minf(1, dt * 12))
		var hp := Vector2(h.position.x, h.position.z)
		if not o["moving"]:
			o["wait"] -= dt
			root.position.y = 0
			root.rotation.z = 0
			if o["wait"] <= 0:
				var neighbors := cat_objs.values().filter(func(q): return q != o and q["pen"] == o["pen"])
				var peers := []
				for q in neighbors:
					var social: bool = o["personality"] in [2, 6]
					if not social or (o["socialUntil"] <= t and Behavior.can_receive_greeting(q["activity"]) and q["socialUntil"] <= t):
						peers.append({"id": q["id"], "pos": Vector2(q["holder"].position.x, q["holder"].position.z)})
				var shelters: Array = pen["shelters"].filter(func(s): return not neighbors.any(func(q): return q["shelterId"] == s["id"]))
				var plan := Behavior.choose_activity(o["personality"], hp, peers, pen, func(): return randf(), shelters)
				o["activity"] = plan["kind"]
				o["duration"] = plan["duration"]
				o["partnerId"] = plan.get("partnerId")
				o["shelterId"] = plan.get("shelterId")
				o["chaseUntil"] = t + 8
				o["wait"] = plan["duration"]
				if plan.has("target"):
					o["tx"] = plan["target"].x
					o["tz"] = plan["target"].y
					o["moving"] = true
					o["routeAt"] = t
					if not _route_cat(o, pen):
						o["moving"] = false
						o["activity"] = "idle"
						o["partnerId"] = null
						o["shelterId"] = null
						o["wait"] = 0.6
		else:
			if o["partnerId"] != null:
				var friend = cat_objs.get(o["partnerId"])
				if friend == null or friend["pen"] != o["pen"] or not Behavior.can_receive_greeting(friend["activity"]) or friend["socialUntil"] > t or t > o["chaseUntil"]:
					o["partnerId"] = null
					o["moving"] = false
					o["activity"] = "idle"
					o["wait"] = 1.0
				else:
					var dest := Behavior.social_target(hp, Vector2(friend["holder"].position.x, friend["holder"].position.z), pen)
					o["tx"] = dest.x
					o["tz"] = dest.y
					if not pen.get("catObstacles", []).is_empty() and t - o["routeAt"] > 0.8:
						o["routeAt"] = t
						if not _route_cat(o, pen):
							o["partnerId"] = null
							o["moving"] = false
							o["activity"] = "idle"
							o["wait"] = 1.0
			if not o["moving"]:
				root.tick(t, o["activity"], false, dt, animate)
				continue
			var ex: float = o["tx"] - h.position.x
			var ez: float = o["tz"] - h.position.z
			var dist := sqrt(ex * ex + ez * ez)
			if dist < 0.15:
				o["moving"] = false
				o["wait"] = o["duration"]
				root.position.y = 0
				root.rotation.z = 0
				var friend2 = cat_objs.get(o["partnerId"]) if o["partnerId"] != null else null
				if friend2 != null:
					friend2["moving"] = false
					friend2["activity"] = "greet"
					friend2["wait"] = o["duration"]
					friend2["partnerId"] = null
					friend2["shelterId"] = null
					friend2["socialUntil"] = t + o["duration"] + 6
					o["socialUntil"] = friend2["socialUntil"]
					h.rotation.y = atan2(friend2["holder"].position.x - h.position.x, friend2["holder"].position.z - h.position.z)
					friend2["holder"].rotation.y = h.rotation.y + PI
				o["partnerId"] = null
			else:
				# 경로가 있으면 다음 꺾이는 점부터 (마지막 점 = 목적지)
				var sx := ex
				var sz := ez
				var sd := dist
				var route = o["route"]
				while route != null and route.size() > 1 and Vector2(route[0].x - h.position.x, route[0].y - h.position.z).length() < 0.15:
					route.pop_front()
				if route != null and route.size() > 1:
					sx = route[0].x - h.position.x
					sz = route[0].y - h.position.z
					sd = maxf(Vector2(sx, sz).length(), 1e-6)
				var ang := atan2(sx, sz)
				var da := ang - h.rotation.y
				da = atan2(sin(da), cos(da))
				h.rotation.y += da * minf(1, dt * 6)
				var step := minf(sd, o["speed"] * dt)
				var next := hp+Vector2(sx,sz)/sd*step
				if Navigation.segment_clear(hp,next,pen.get("catObstacles",[]),.34) and cat_body_clear(next,o["id"]):
					h.position.x = next.x
					h.position.z = next.y
				else:
					o["moving"] = false
					o["wait"] = .4+randf()*.4
					o["activity"] = "idle"
				root.position.y = absf(sin(t * 9 + o["speed"] * 10)) * behavior["bounce"]
				root.rotation.z = sin(t * 9 + o["speed"] * 10) * behavior["sway"]
		root.tick(t, o["activity"], o["moving"], dt, animate)


## false면 걸어서 장소에 들어가도 창이 저절로 열리지 않음 (컴퓨터: E키로 열기). 지도에서 골라 도착하면 그대로 열림
var walk_auto_open := true
var movement_lock := Callable()   # 참이면 플레이어가 움직이지 않음 (GameUI.blocks_movement: 게시판·팝업·내 고양이 창 등)

func check_zones() -> void:
	var p := player_xz()
	if p == _checked_position and zones.size() == _checked_zone_count and destination == _checked_destination and not (route_active and target == null and waypoints.is_empty()): return
	_checked_position = p
	_checked_zone_count = zones.size()
	_checked_destination = destination
	var click_travel := route_active or destination != null
	if route_active and target == null and waypoints.is_empty() and destination == null:
		route_active = false
	var nearby := Locations.nearby_zones(p, zones)
	var key := "|".join(nearby.map(func(z): return z["id"]))
	if location_key != key:
		location_key = key
		_hook("on_location", [nearby])
	if destination != null and nearby.any(func(z): return z["id"] == destination):
		var id = destination
		if fx:
			fx.arrive_burst(p)
		_hook("on_arrive", [id])
		cancel_journey()
		if enabled:
			_hook("on_zone", [id, false])
	for z in zones:
		var d := p.distance_to(Vector2(z["x"], z["z"]))
		var is_inside: bool = d < z["r"]
		if click_travel and is_inside: route_suppressed_zones[z["id"]] = true
		if is_inside and not inside.get(z["id"], false):
			inside[z["id"]] = true
			if enabled and walk_auto_open and not click_travel and z["id"] != "home":
				_hook("on_zone", [z["id"], false])
		elif not is_inside and d > z["r"] + 0.8:
			inside[z["id"]] = false
