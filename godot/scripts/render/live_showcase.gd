class_name LiveShowcase
extends SubViewport
## 내 고양이 상세보기의 큰 고양이: 정지 사진(Thumbnails 'hero')과 같은 구도로, 제자리에서 계속 움직이게 그린다.
## 정지 사진이 다 찍혀 구도(카메라 크기)가 정해지면 target(TextureRect)을 이 화면으로 바꾼다.

var target: TextureRect
var cat_id := ""
var _cat: Dictionary
var _model: Node3D
var _cam: Camera3D
var _clock := 0.0
var _live := false


func _ready() -> void:
	own_world_3d = true
	transparent_bg = true
	size = Vector2i(640, 640)
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.near = 0.1
	_cam.far = 50
	add_child(_cam)


func show_cat(cat: Dictionary, rect: TextureRect) -> void:
	target = rect
	if cat["id"] == cat_id and is_instance_valid(_model):
		if _live: target.texture = get_texture()
		render_target_update_mode = SubViewport.UPDATE_ALWAYS if _live else SubViewport.UPDATE_DISABLED
		return
	stop()
	cat_id = cat["id"]
	_cat = cat
	_live = false
	_model = CatModel.build(cat)
	_model.rotation.y = 0.68
	Thumbnails.studio_materials(_model, cat)
	add_child(_model)
	var baby: bool = cat.get("personality") == null
	var aim := Vector3(0, 0.66 if baby else 0.94, 0.1)
	_cam.look_at_from_position(aim + Vector3(0, 0.65, 6), aim)
	_cam.size = 1.75 if baby else 2.12


## 끌어서 돌리기 (화면 가로 이동 픽셀만큼)
func spin(dx: float) -> void:
	if is_instance_valid(_model): _model.rotation.y += dx * 0.012


func stop() -> void:
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	if is_instance_valid(_model): _model.queue_free()
	_model = null
	cat_id = ""
	_live = false


func _process(delta: float) -> void:
	if not is_instance_valid(_model): return
	if target == null or not is_instance_valid(target) or not target.is_visible_in_tree():
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_clock += delta
	if not _live:
		# 정지 사진의 최종 구도가 나오면 그 크기로 맞추고 살아 있는 화면으로 바꾼다
		var cam_size := Thumbnails.hero_camera_size(_cat)
		if cam_size <= 0.0: return
		_cam.size = cam_size
		_live = true
		target.texture = get_texture()
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if _model.has_method("tick"):
		_model.tick(_clock, "idle", false, delta)
