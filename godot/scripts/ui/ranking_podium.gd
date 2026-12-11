class_name RankingPodium
extends SubViewportContainer
signal cat_selected(id: String)
var detail_mode := false
var crowned := true
var footprints: Array = []
var _press_origin := Vector2.ZERO
var _press_active := false
var _dragged := false
## One bounded studio for the three winners. Animation never moves their slots.
var entries: Array = []
var game: GameState
var celebrate := false
var models: Array[ModelCat] = []
var crowns: Array[Node3D] = []
var elapsed := 0.0
var camera: Camera3D
var viewport: SubViewport
## 컴퓨터: 3D를 화면 실제 픽셀 크기로 그려서 정수 픽셀에 맞춰 붙임 (늘려 그리면 기둥 가장자리가 배경과 어긋남)
var crisp := false
var _picture: TextureRect
var sparks: Array[MeshInstance3D] = []
var royal_lights: Array[MeshInstance3D] = []
const HEIGHTS := [1.8,.78,.58]
const X := [0.0,-2.0,2.0]

func setup(state: GameState,ranked: Array,changed: bool) -> void:
	game = state
	entries = ranked
	celebrate = changed

func _gui_input(event: InputEvent) -> void:
	var at := Vector2.ZERO
	var pressed := false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		at = event.position
		pressed = event.pressed
	elif event is InputEventScreenTouch:
		at = event.position
		pressed = event.pressed
	elif event is InputEventScreenDrag or event is InputEventMouseMotion:
		if _press_active and event.position.distance_to(_press_origin)>8: _dragged = true
		return
	else: return
	if detail_mode: return
	if pressed:
		_press_origin = at
		_press_active = true
		_dragged = false
		return
	if not _press_active: return
	_press_active = false
	if _dragged or at.distance_to(_press_origin)>8: return
	at *= Vector2(viewport.size)/size
	for i in models.size():
		var box: AABB = footprints[i].last_bounds
		var rect := Rect2(camera.unproject_position(box.position),Vector2.ZERO)
		for corner in 8: rect = rect.expand(camera.unproject_position(box.get_endpoint(corner)))
		if rect.grow(8).has_point(at):
			cat_selected.emit(entries[i]["catId"])
			accept_event()
			return

func _ready() -> void:
	if not detail_mode: add_child(PodiumBackdrop.new())
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	resized.connect(_fit_camera)
	clip_contents = true
	stretch = true
	custom_minimum_size.y = (340 if get_viewport_rect().size.x*UIKit.UI_SCALE < 600 else 440) if detail_mode else (220 if get_viewport_rect().size.x*UIKit.UI_SCALE < 600 else 370)
	if not detail_mode and has_meta("ranking_height"): custom_minimum_size.y = float(get_meta("ranking_height"))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.size = Vector2i(720,380)
	viewport.msaa_3d = Viewport.MSAA_2X
	var screen := get_viewport_rect().size
	crisp = not (screen.x < 600 or screen.y > screen.x*1.05)
	if crisp:
		stretch = false
		var holder := Node.new()
		add_child(holder)
		holder.add_child(viewport)
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_picture = TextureRect.new()
		_picture.texture = viewport.get_texture()
		_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_picture.stretch_mode = TextureRect.STRETCH_SCALE
		_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if detail_mode:
			add_child(_picture)
		else:
			# 하늘 배경(둥근 모서리 24)과 같은 모양으로 잘라 냄: 기둥·잔디가 모서리 밖으로 삐져나오지 않게
			var mask := Panel.new()
			mask.add_theme_stylebox_override("panel", UIKit.sb("#ffffff", 24))
			mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
			mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(mask)
			mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			mask.add_child(_picture)
		resized.connect(_fit_picture)
		item_rect_changed.connect(_fit_picture)
		set_notify_transform(true)
		call_deferred("_fit_picture")
	else:
		add_child(viewport)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#fff4dc")
	environment.environment.ambient_light_energy = .8
	viewport.add_child(environment)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42,-28,0)
	key.light_energy = .7
	viewport.add_child(key)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = 8.8
	viewport.add_child(camera)
	# 45-degree side view, with a shallow ~28-degree elevation: sides dominate.
	var target := Vector3(0,1.5,0)
	camera.look_at_from_position(Vector3(-2.7,1.9,5.8),Vector3(0,.95,0)) if detail_mode else camera.look_at_from_position(target+Vector3(-8,6,8),target)
	if detail_mode:
		var shadow := MeshInstance3D.new()
		var disk := CylinderMesh.new()
		disk.top_radius = .8
		disk.bottom_radius = .8
		disk.height = .005
		shadow.mesh = disk
		shadow.scale = Vector3(1,1,.66)
		shadow.material_override = _mat("#7d854b")
		shadow.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shadow.material_override.albedo_color.a = .35
		viewport.add_child(shadow)
	for rank in entries.size():
		var height: float = HEIGHTS[rank]
		var lane := Vector3.ZERO if detail_mode else Vector3(X[rank]*.7071,0,X[rank]*.7071)
		if not detail_mode:
			var block := MeshInstance3D.new()
			block.mesh = _block_mesh(height+10)
			var material := ShaderMaterial.new()
			material.shader = preload("res://shaders/podium_block.gdshader")
			material.set_shader_parameter("rank_style",rank)
			material.set_shader_parameter("half_height",(height+10)/2)
			block.material_override = material
			block.set_meta("podium_rank",rank+1)
			block.position = lane+Vector3(0,height/2-5,0)
			viewport.add_child(block)
			_grass_cap(lane,height)
		var display_cat: Dictionary = game.cat(entries[rank]["catId"])
		if rank == 0 and crowned: display_cat = CrownModel.winner_look(display_cat)
		var model := ModelCat.build_model(display_cat)
		model.set_meta("winner_costume",display_cat.get("costume",""))
		Thumbnails.studio_materials(model)
		var slot := Node3D.new()
		slot.position = lane+Vector3(0,.32 if detail_mode else height+.32,0)
		viewport.add_child(slot)
		slot.add_child(model)
		model.scale = Vector3.ONE*(1.0 if detail_mode else .72)
		models.append(model)
		var footprint := PodiumBounds.new(model)
		footprint.prepare_stationary(slot.position,0 if detail_mode else height,detail_mode)
		footprints.append(footprint)
		var skeleton := model.find_child("Skeleton3D",true,false) as Skeleton3D
		if skeleton:
			model.set_meta("podium_skeleton",skeleton)
			model.set_meta("podium_head",skeleton.find_bone("head"))
		if rank == 0 and crowned:
			var existing_crown := model.find_child("Royal_Crown",true,false)
			if existing_crown is MeshInstance3D: existing_crown.visible = false
			var crown := _crown()
			model.add_child(crown)
			crowns.append(crown)
			for light_index in 3:
				var light := WorldFx.halo_mesh(.82,.85)
				light.position = lane+Vector3(0,(0 if detail_mode else height)+.05+light_index*.01,0)
				viewport.add_child(light)
				royal_lights.append(light)
			if celebrate: model.react("happy")
	if celebrate:
		for i in 14:
			var spark := MeshInstance3D.new()
			var gem := SphereMesh.new()
			gem.radius = .045
			gem.height = .09
			spark.mesh = gem
			spark.material_override = _mat("#f5d172" if i%2 else "#fff3c2")
			spark.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			viewport.add_child(spark)
			sparks.append(spark)

	_fit_camera()

func _fit_picture() -> void:
	if not crisp or not is_inside_tree() or size.x <= 0 or size.y <= 0: return
	var xf := get_global_transform_with_canvas()
	var k := xf.get_scale()
	var pixels := (size*k).round()
	viewport.size = Vector2i(maxi(1,int(pixels.x)),maxi(1,int(pixels.y)))
	# 화면 위 시작점을 정수 픽셀로 맞춤
	var origin := xf.origin
	var snap := (origin.round()-origin)/k
	_picture.position = snap
	_picture.size = pixels/k

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and crisp: _fit_picture()

func _fit_camera() -> void:
	if camera and size.y>0: camera.size = maxf(3.2,2.8*size.x/size.y) if detail_mode else maxf(7.0,4.1*size.x/size.y)

func _mat(hex: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.roughness = 1
	return mat

static var block_mesh_cache := {}
func _block_mesh(height: float) -> ArrayMesh:
	if block_mesh_cache.has(height): return block_mesh_cache[height]
	var half := Vector3(1,height/2,1)
	var inner := half-Vector3.ONE*.07
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Only four edge samples per axis; long flat sides need no subdivisions.
	for face in [[Vector3.RIGHT,Vector3.FORWARD,Vector3.UP],[Vector3.LEFT,Vector3.BACK,Vector3.UP],[Vector3.UP,Vector3.RIGHT,Vector3.FORWARD],[Vector3.DOWN,Vector3.RIGHT,Vector3.BACK],[Vector3.BACK,Vector3.RIGHT,Vector3.UP],[Vector3.FORWARD,Vector3.LEFT,Vector3.UP]]:
		var normal: Vector3 = face[0]
		var u: Vector3 = face[1]
		var v: Vector3 = face[2]
		var hu := half.dot(u.abs())
		var hv := half.dot(v.abs())
		var us := [-hu,-hu+.07,hu-.07,hu]
		var vs := [-hv,-hv+.07,hv-.07,hv]
		for x in 3:
			for y in 3:
				for corner in [Vector2i(x,y),Vector2i(x+1,y+1),Vector2i(x+1,y),Vector2i(x,y),Vector2i(x,y+1),Vector2i(x+1,y+1)]:
					var point: Vector3 = normal*half.dot(normal.abs())+u*us[corner.x]+v*vs[corner.y]
					var nearest := point.clamp(-inner,inner)
					var smooth_normal := (point-nearest).normalized()
					tool.set_normal(smooth_normal)
					tool.add_vertex(nearest+smooth_normal*.07)
	tool.index()
	var mesh := tool.commit()
	block_mesh_cache[height] = mesh
	return mesh

static var grass_plane: PlaneMesh
static var grass_material: StandardMaterial3D
static var grass_edge: ArrayMesh
static var grass_edge_material: StandardMaterial3D
func _grass_cap(center: Vector3,height: float) -> void:
	if not grass_plane:
		grass_plane = PlaneMesh.new(); grass_plane.size = Vector2(2,2)
		grass_material = _mat("#ffffff")
		grass_material.albedo_texture = preload("res://assets/web/textures/grass_soft.png")
		grass_edge_material = _mat("#92b956")
		grass_edge_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		var tool := SurfaceTool.new(); tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var corners := [Vector3(-1,0,-1),Vector3(1,0,-1),Vector3(1,0,1),Vector3(-1,0,1)]
		for side in 4:
			for step in 20:
				var a: Vector3 = corners[side].lerp(corners[(side+1)%4],step/20.0)
				var b: Vector3 = corners[side].lerp(corners[(side+1)%4],(step+1)/20.0)
				var da := .085+.045*sin(step*.95+side)
				var db := .085+.045*sin((step+1)*.95+side)
				for point in [a,b,a-Vector3(0,da,0),b,b-Vector3(0,db,0),a-Vector3(0,da,0)]: tool.add_vertex(point)
		tool.generate_normals(); tool.index(); grass_edge = tool.commit()
	var top := MeshInstance3D.new()
	top.mesh = grass_plane; top.material_override = grass_material
	top.position = center+Vector3(0,height+.018,0)
	top.set_meta("grass_cap",true)
	viewport.add_child(top)
	var edge := MeshInstance3D.new()
	edge.mesh = grass_edge; edge.material_override = grass_edge_material
	edge.position = center+Vector3(0,height+.02,0)
	viewport.add_child(edge)

func _crown() -> Node3D:
	return CrownModel.build()

func _process(dt: float) -> void:
	elapsed += minf(dt,.1)
	for i in models.size():
		var model := models[i]
		var phase := fmod(elapsed+i*3.7,18.0)
		# Stationary clips only: no walking/root translation beyond the podium.
		var activity := "idle" if phase<8 else "groom" if phase<13 else "hide"
		model.tick(elapsed,activity,false,dt)
		model.position.x = 0
		model.position.z = 0
		model.rotation.y = sin(elapsed*.32+i)*.18
		if not detail_mode: footprints[i].confine(model.get_parent().position,HEIGHTS[i],true)
		else: footprints[i].hold_floor()
		if i == 0 and not crowns.is_empty():
			crowns[0].position = Vector3(0,1.3 if not model.baby else .92,.1)
			var skeleton: Skeleton3D = model.get_meta("podium_skeleton",null)
			var head_index: int = model.get_meta("podium_head",-1)
			if skeleton and head_index>=0:
				crowns[0].position = model.to_local(skeleton.to_global(skeleton.get_bone_global_pose(head_index).origin))+Vector3(0,.24,.08)
			if celebrate:
				var t := clampf((elapsed-.2)/1.3,0,1)
				crowns[0].position.y += 2.0*pow(1-t,3)
				crowns[0].rotation.y = (1-t)*TAU
	for i in royal_lights.size():
		var age := elapsed-i*.12
		var progress := clampf(age/1.1,0,1)
		var light := royal_lights[i]
		WorldFx.animate_halo(light,elapsed+i*.4)
		light.scale = Vector3.ONE*(.7+progress*.75)
		light.material_override.set_shader_parameter("opacity",sin(progress*PI)*.82)
		light.visible = age>0 and age<1.1
	for i in sparks.size():
		var t := clampf((elapsed-1.1)/1.2,0,1)
		var angle := i*TAU/sparks.size()
		sparks[i].position = Vector3(cos(angle)*t*1.1,3.3+sin(angle)*t*.6,sin(angle)*t*.5)
		sparks[i].scale = Vector3.ONE*sin(t*PI)
		sparks[i].material_override.albedo_color.a = 1-t
		sparks[i].visible = elapsed>1.1 and elapsed<2.3
