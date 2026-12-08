class_name BreedStage
extends SubViewport
## 교배 연출: 배경 영상(breeding_bg.ogv, 고양이 없는 판) 위에 실제 부모·아기 고양이를 겹쳐 그린다.
## 영상 속 위치(0~1)를 화면 픽셀로 바꾼 뒤 3D 위치로 투영해서, 고양이 있는 원본 영상과 같은 자리·크기로 움직인다.
## finished 신호로 끝(또는 건너뛰기)을 알리고, cue 신호로 소리 낼 때를 알린다.

signal finished
signal cue(name: String)

const LENGTH := 7.37          # 영상 길이(초)
const VIDEO_SIZE := Vector2(1280, 720)
const DEPTH := 10.0           # 고양이를 세워 둘 카메라 앞 거리
## 모델 상자(정지 자세)와 실제 화면 외곽의 차이 — 원본과 프레임별 외곽을 비교해 맞춘 보정값
const KITTEN_FIT := 1.15      # 아기 앞모습: 상자보다 실제 외곽이 좁다
const FEET_LIFT := 0.0095     # 상자 아래끝이 실제 발 외곽보다 이만큼(영상 높이 대비) 아래
const Track := preload("res://scripts/render/breeding_track.gd")
const KITTEN_AT: float = Track.KITTEN_FIRST / Track.FPS
const FACE_RIGHT := PI / 2
const FACE_LEFT := -PI / 2
const FACE_AWAY := PI
## 두 고양이가 겹친 뒤(문으로 들어갈 때)의 [시간, x, 외곽 아래 y, 보는 방향] — 그 전은 Track의 프레임별 값
const FATHER_KEYS := [[1.1, .46, .856, FACE_RIGHT], [1.3, .455, .836, FACE_AWAY], [1.5, .477, .776, FACE_AWAY], [1.65, .482, .741, FACE_AWAY]]
const MOTHER_KEYS := [[1.1, .5625, .864, FACE_LEFT], [1.3, .53, .854, FACE_AWAY], [1.5, .50, .854, FACE_AWAY], [1.7, .485, .834, FACE_AWAY], [1.9, .483, .759, FACE_AWAY]]
const FATHER_FADE := Vector2(1.45, 1.65)
const MOTHER_FADE := Vector2(1.7, 1.95)
const CUES := [[0.15, "care"], [0.6, "meow2"], [1.5, "door"], [2.9, "breed"], [KITTEN_AT, "baby"]]

var camera: Camera3D
var video: VideoStreamPlayer
var cats: Array = []
var clock := 0.0
var start := 0.0
var playing := false
var cued := {}
var kitten_shown := false
var _father: Dictionary
var _mother: Dictionary
var _kitten: Dictionary
var _kitten_data: Dictionary


func _ready() -> void:
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_4X
	camera = Camera3D.new()
	camera.fov = 30
	camera.near = 0.1
	camera.far = 50
	camera.position = Vector3.ZERO
	add_child(camera)


func clear() -> void:
	for o in cats:
		if is_instance_valid(o["root"]): o["root"].queue_free()
	cats = []
	_father = {}
	_mother = {}
	_kitten = {}
	if video: video.stop()
	if playing:
		playing = false
		finished.emit()


## 아기 고양이 소리가 이미 났는지 (건너뛰기했을 때 결과 화면에서 한 번 더 낼지 정한다)
func kitten_cued() -> bool:
	return cued.has("baby")


func _add_cat(cat: Dictionary) -> Dictionary:
	var root := CatModel.build(cat)
	root.scale = Vector3.ONE * 0.0001
	add_child(root)
	if root.has_method("set_portrait_lighting"): root.set_portrait_lighting(true)
	var entry := {"cat": cat, "root": root, "face": 0.0, "box": _extent(root)}
	cats.append(entry)
	return entry


## 모델(크기 1) 외곽선까지 포함한 상자 — 고양이마다 몸 크기가 달라서 매번 잰다
func _extent(root: Node3D) -> AABB:
	var saved := root.scale
	root.scale = Vector3.ONE
	var inv := root.global_transform.affine_inverse()
	var box := AABB()
	var first := true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if not mi.visible or mi.mesh == null: continue
		var b: AABB = (inv * mi.global_transform) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	root.scale = saved
	return box if not first else AABB(Vector3(-.5, 0, -.9), Vector3(1, 1.8, 1.8))


## 고양이 전체를 반투명하게 (문 안으로 사라질 때)
func _fade(entry: Dictionary, alpha: float) -> void:
	if is_equal_approx(float(entry.get("alpha", 1.0)), alpha): return
	entry["alpha"] = alpha
	for mi in entry["root"].find_children("*", "GeometryInstance3D", true, false):
		mi.transparency = 1.0 - alpha


func play_breed(f: Dictionary, m: Dictionary, kitten: Dictionary) -> void:
	clear()
	playing = true
	cued = {}
	kitten_shown = false
	start = clock
	_kitten_data = kitten
	_father = _add_cat(f)
	_mother = _add_cat(m)
	_father["face"] = FACE_RIGHT
	_mother["face"] = FACE_LEFT
	if video:
		video.stream_position = 0.0
		video.play()
	_update(0.0)


## 영상 시간(초)
func _time() -> float:
	if video and video.is_playing():
		return video.stream_position
	return clock - start


## 영상이 화면을 꽉 채우도록 잘린(cover) 영역
func _video_rect() -> Rect2:
	var s := Vector2(size)
	var k := maxf(s.x / VIDEO_SIZE.x, s.y / VIDEO_SIZE.y)
	var shown := VIDEO_SIZE * k
	return Rect2((s - shown) / 2.0, shown)


## 영상 좌표(0~1)의 외곽 아래끝(u, v)에, 외곽 너비가 px_w 픽셀이 되도록 고양이를 놓는다
## side=true: 옆모습(몸 길이 = 모델 z 너비), false: 앞모습(모델 x 너비)
func _place(entry: Dictionary, u: float, v: float, px_w: float, side: bool, face: float) -> void:
	var r := _video_rect()
	var box: AABB = entry["box"]
	var model_w := maxf(0.05, box.size.z if side else box.size.x)
	var unit := 2.0 * DEPTH * tan(deg_to_rad(camera.fov) / 2.0) / maxf(1.0, float(size.y))   # 픽셀 → 월드
	var sc := px_w * unit / model_w
	var p := r.position + Vector2(u, v - FEET_LIFT) * r.size
	var root: Node3D = entry["root"]
	# 외곽 아래끝(발바닥 외곽선)이 v에 오도록 모델 원점을 그만큼 올린다
	entry["face"] = lerp_angle(float(entry["face"]), face, 0.25)
	root.rotation.y = entry["face"]
	# 상자 가운데가 u에 오도록 (꼬리 쪽으로 치우친 만큼 옆으로 민다)
	var c := box.get_center()
	var off := Basis(Vector3.UP, float(entry["face"])) * Vector3(c.x, 0, c.z) * sc
	root.position = camera.project_position(p, DEPTH) - Vector3(off.x, box.position.y * sc, 0)
	root.scale = Vector3.ONE * maxf(0.0001, sc)


func _sample(keys: Array, t: float) -> Array:
	if t <= keys[0][0]: return keys[0]
	for i in range(1, keys.size()):
		var b: Array = keys[i]
		if t <= b[0]:
			var a: Array = keys[i - 1]
			var k: float = (t - float(a[0])) / maxf(0.0001, float(b[0]) - float(a[0]))
			k = k * k * (3.0 - 2.0 * k)
			return [t, lerpf(a[1], b[1], k), lerpf(a[2], b[2], k), b[3] if k > 0.35 else a[3], a[1] != b[1] or a[2] != b[2]]
	return keys[keys.size() - 1]


func _parent(entry: Dictionary, frames: Array, keys: Array, face0: float, fade: Vector2, t: float) -> void:
	if entry.is_empty(): return
	var root: Node3D = entry["root"]
	if t >= fade.y:
		root.visible = false
		return
	var u: float
	var v: float
	var face := face0
	var moving := false
	var last: Array = frames[frames.size() - 1]
	var f := t * Track.FPS
	if f < frames.size() - 1:
		# 걷는 동안: 원본 영상의 프레임별 외곽 위치를 그대로 따라간다
		var i := int(f)
		var a: Array = frames[i]
		var b: Array = frames[i + 1]
		u = lerpf(a[0], b[0], f - i)
		v = lerpf(a[1], b[1], f - i)
		moving = absf(float(b[0]) - float(a[0])) > 0.0005
	else:
		var t0 := (frames.size() - 1) / Track.FPS
		var s := _sample([[t0, last[0], last[1], face0]] + keys, t)
		u = s[1]
		v = s[2]
		face = s[3]
		moving = s.size() > 4 and bool(s[4])
	# 문에 가까워질수록(위로 갈수록) 조금 작아진다
	var shrink := lerpf(1.0, 0.88, clampf((0.856 - v) / (0.856 - 0.741), 0.0, 1.0))
	# 문 안으로 사라질 때는 작아지며 어둠 속으로
	var vanish := 1.0 - clampf((t - fade.x) / (fade.y - fade.x), 0.0, 1.0)
	var r := _video_rect()
	_place(entry, u, v, Track.PARENT_W * r.size.x * shrink, true, face)
	_fade(entry, vanish)
	entry["moving"] = moving


func _update(t: float) -> void:
	for c in CUES:
		if t >= c[0] and not cued.has(c[1]):
			cued[c[1]] = true
			cue.emit(c[1])
	_parent(_father, Track.FATHER, FATHER_KEYS, FACE_RIGHT, FATHER_FADE, t)
	_parent(_mother, Track.MOTHER, MOTHER_KEYS, FACE_LEFT, MOTHER_FADE, t)
	if t >= KITTEN_AT:
		if not kitten_shown:
			kitten_shown = true
			_kitten = _add_cat(_kitten_data)
			_kitten["root"].react("happy")
		# 원본 영상의 프레임별 아기 고양이 외곽(위치·너비)을 그대로 따른다 — 튀어나오는 크기 변화도 포함
		var frames: Array = Track.KITTEN
		var d: Array = frames[clampi(int(t * Track.FPS) - Track.KITTEN_FIRST, 0, frames.size() - 1)]
		var r := _video_rect()
		var w: float = d[2] * r.size.x * KITTEN_FIT
		_place(_kitten, d[0], d[1], w, false, 0.0)
	if t > LENGTH + 0.4:
		clear()


func _process(delta: float) -> void:
	clock += delta
	if not playing: return
	# 모델의 tick이 높이(y)를 0으로 되돌리므로, 먼저 동작을 돌리고 그다음 자리를 잡는다
	for c in cats:
		if is_instance_valid(c["root"]) and c["root"].has_method("tick"):
			c["root"].tick(clock, "idle", bool(c.get("moving", false)), delta)
	_update(_time())
