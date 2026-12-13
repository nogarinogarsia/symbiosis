class_name NoticeboardPan
extends Control
signal popular_pressed
signal poster_pressed(texture: Texture2D)
signal sticky_pressed
## 전시 방명록: 누를 수 있는 포스트잇 [{rect, angle}] (게시판 이미지 좌표). 비어 있으면 누를 수 없음
var stickies: Array = []
## 건의 05: 크게 볼 수 있는 포스터 [{rect, angle, texture}] (게시판 이미지 좌표, 그리는 순서대로)
var posters: Array = []
var surface: Control
var image_scale := 1.0
var pointer := -2
var drag_start := Vector2.ZERO
var original := Vector2.ZERO
var moved := 0.0
const POPULAR := Rect2(907,625,300,345)

func setup(content: Control,k: float) -> void:
	clip_contents = true
	image_scale = k
	surface = content
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(surface)
	surface.size = Vector2(2048,1536)*k
	resized.connect(_initial_position)

func _initial_position() -> void:
	if surface == null: return
	surface.position = Vector2(size.x/2-POPULAR.get_center().x*image_scale,(size.y-surface.size.y)/2)
	_constrain()

func _constrain() -> void:
	for axis in 2:
		if surface.size[axis] <= size[axis]: surface.position[axis] = (size[axis]-surface.size[axis])/2
		else: surface.position[axis] = clampf(surface.position[axis],size[axis]-surface.size[axis],0)

func drag_by(delta: Vector2) -> void:
	surface.position += delta
	_constrain()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed: _begin(event.index,event.position)
		else: _end(event.index,event.position)
		accept_event()
	elif event is InputEventScreenDrag and pointer == event.index:
		_move(event.position)
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed: _begin(-1,event.position)
		else: _end(-1,event.position)
		accept_event()
	elif event is InputEventMouseMotion and pointer == -1:
		_move(event.position)
		accept_event()

func _begin(id: int,at: Vector2) -> void:
	if pointer != -2: return
	pointer = id
	drag_start = at
	original = surface.position
	moved = 0

func _move(at: Vector2) -> void:
	moved = maxf(moved,at.distance_to(drag_start))
	surface.position = original+at-drag_start
	_constrain()

func _end(id: int,at: Vector2) -> void:
	if pointer != id: return
	pointer = -2
	if maxf(moved,at.distance_to(drag_start)) >= 8: return
	var p := (at-surface.position)/image_scale
	for it in stickies:
		var r: Rect2 = it["rect"]
		var local: Vector2 = (p-r.get_center()).rotated(-float(it["angle"]))
		if absf(local.x) <= r.size.x/2+6 and absf(local.y) <= r.size.y/2+6:
			sticky_pressed.emit()
			return
	if POPULAR.has_point(p):
		popular_pressed.emit()
		return
	var hit = poster_at(p)
	if hit != null: poster_pressed.emit(hit)


## 게시판 좌표 p 아래 포스터 (위에 그려진 것부터, 기울기까지 고려)
func poster_at(p: Vector2):
	for i in range(posters.size()-1,-1,-1):
		var it: Dictionary = posters[i]
		var r: Rect2 = it["rect"]
		var local: Vector2 = (p-r.get_center()).rotated(-float(it["angle"]))
		if absf(local.x) <= r.size.x/2 and absf(local.y) <= r.size.y/2: return it["texture"]
	return null
