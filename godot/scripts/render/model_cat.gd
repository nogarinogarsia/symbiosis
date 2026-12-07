class_name ModelCat
extends CatModel
## newcat4: GLB 88종 + 민트 정점색 파생 4종. 공통 coat/표정 텍스처.
## - 털색: 유전형(블랙·블루·초콜릿·라일락 × 단색/바이컬러)에 맞는 텍스처로 교체
## - 털색·얼굴·명암이 한 장에 구워진 텍스처라 조명을 다시 받지 않도록 unlit(MeshBasicMaterial)로 표시
## - 동작은 glb 안의 11개 Action을 활동에 맞춰 재생 (Godot은 이름 끝 _loop를 떼고 반복으로 가져옴)
## CatModel과 같은 tick/react/head 구조라 월드·교배 연출·썸네일이 그대로 씀

const ADULT_PATH := "res://assets/models/newcat4/newcat4.glb"
const OUTLINE_PX := 0.7   # 작게 보이는 고양이도 외곽선이 끊기지 않게 화면 기준 최소 두께
const KITTEN_PATH := "res://assets/models/newcat4/newcat4kitten.glb"
const COAT_DIR := "res://assets/models/newcat4/textures/"
const MODEL_DIR := "res://assets/models/newcat4/"
## 모델 원본(m) → 게임 단위. 성묘 키 0.78m × 2.3 ≈ 1.8 (예전 고양이와 비슷한 크기)
const MODEL_SCALE := 2.3
const FADE := 0.25   # 동작 전환 시간(초)
## 게임 활동 → glb 동작 이름
const ACTIVITY_CLIP := {
	"idle": "idle", "watch": "idle", "explore": "idle", "alert": "idle",
	"rub": "idle", "greet": "idle", "pounce": "bouncy_walk",
	"groom": "groom", "nap": "loaf_doze", "hide": "loaf", "shelter": "loaf",
}
const ONCE := ["happy", "loaf_enter", "loaf_to_walk", "walk_to_loaf_left", "walk_to_loaf_right"]

static var _scenes := {}
static var _coats := {}

var anim: AnimationPlayer
var current := ""
var _clips := {}        # 동작 이름 → 실제 클립 이름 (매 프레임 has_animation 찾기를 피함)
var _happy_len := 0.0
var face_materials: Array[ShaderMaterial] = []
var face_state := ""
var _pending_dt := 0.0  # 건너뛴 프레임의 시간


static func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = AssetPreload.get_resource(path)
	return _scenes[path]


## ?cat=classic 대신: 실행 인자 --classic-cat 이면 예전 코드 고양이
static func ready() -> bool:
	return not OS.get_cmdline_user_args().has("--classic-cat") and _scene(ADULT_PATH) != null


static func model_path(cat: Dictionary) -> String:
	var skin: String = str(cat.get("costume")) if cat.get("costume") != null else ""
	var special: String = str(cat.get("special"))
	var stem := "newcat4" + (skin if skin != "" else ("alienantenna" if special in ["special_1","special_4"] else ""))
	if cat.get("chubby",false): stem += "chubby"
	if cat.get("personality") == null: stem += "kitten"
	# 선택한 인스턴스만 민트 정점색을 사용. 원본 라임 메시에는 쓰지 않는다.
	if skin == "" and special == "special_1": stem += "_mint"
	return MODEL_DIR + stem + ".glb"

static func coat_name(cat: Dictionary) -> String:
	if cat.get("special") != null: return cat["special"]
	var ph: Dictionary = cat.get("ph",{})
	var id: String = ph.get("id", ph.get("base","black") + ("_bicolor" if ph.get("bicolor",false) else ""))
	if id == "calico": return ["calicoclassic","calicohalf","calicoear"][int(cat.get("calicoPattern",0))]
	return id

static func coat_texture(name: String) -> Texture2D:
	if not _coats.has(name):
		var special := {"special_1":"aliencoat","special_2":"auroracoat","special_3":"spacecoat","special_4":"limealiencoat"}
		var suffix: String = special.get(name,name)
		if name in ["black","black_bicolor","chocolate","chocolate_bicolor","blue","blue_bicolor","lilac","lilac_bicolor","white"]: suffix = "coat"+name.replace("_", "")
		var path := COAT_DIR + "newcat4" + suffix + ".png"
		_coats[name] = load(path) if ResourceLoader.exists(path) else null
	return _coats[name]

static func build_model(cat: Dictionary) -> ModelCat:
	var m := ModelCat.new()
	m._build_model(cat)
	return m


func _build_model(cat: Dictionary) -> void:
	cat_data = cat
	app = CatTextures.resolve(cat)
	baby = cat.get("personality") == null
	rig = ToonMat.group()
	add_child(rig)
	var scene := _scene(model_path(cat))
	assert(scene != null, "newcat4 모델 누락: " + model_path(cat))
	var body: Node3D = scene.instantiate()
	body.scale = Vector3.ONE * MODEL_SCALE
	Props.toonify(body, "basic")
	# 유전형에 맞는 털색으로 바꿈 (못 불러오면 glb 기본 라일락 바이컬러 그대로)
	var coat := coat_texture(coat_name(cat)) if coat_name(cat) != "" else null
	var height := 0.0
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		height = maxf(height, mi.get_aabb().end.y)
		for i in mi.mesh.get_surface_count():
			var mat: Material = mi.get_surface_override_material(i)
			if mat is ShaderMaterial:
				mat.set_shader_parameter("use_vertex_color", (mi.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR) != 0)
				if mat.resource_name == "eye": face_materials.append(mat)
				if mat.resource_name == "outline": mat.set_shader_parameter("outline_px", OUTLINE_PX)
			if coat and mat is ShaderMaterial and mat.resource_name == "coat":
				mat.set_shader_parameter("use_map", true)
				mat.set_shader_parameter("map", coat)
	rig.add_child(body)
	# 의상 부착용 머리 기준점 (고양이 크기 비율에 맞춰)
	var h := height * MODEL_SCALE
	head = ToonMat.group(Vector3(0, h * 0.64, h * 0.15))
	rig.add_child(head)
	size_mul = 1.0
	rig.scale = Vector3.ONE
	_set_face("open")
	behavior = Behavior.of(cat.get("personality"))
	anim = body.find_child("AnimationPlayer", true, false)
	if anim:
		anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for n in ONCE:
			if anim.has_animation(_clip(n)):
				anim.get_animation(_clip(n)).loop_mode = Animation.LOOP_NONE
		for n in ACTIVITY_CLIP.values() + ONCE + ["idle", "walk"]:
			_clips[n] = _clip(n)
		_happy_len = anim.get_animation(_clips["happy"]).length if anim.has_animation(_clips["happy"]) else 0.0
		_play("idle")
		anim.advance(randf() * 3.0)   # 개체마다 시작 위치를 다르게 (모두 똑같이 움직이지 않게)


## Godot 가져오기는 '_loop'를 떼지만, 그대로 둔 파일도 받도록
func _clip(name: String) -> String:
	if anim == null or anim.has_animation(name):
		return name
	if anim.has_animation(name + "_loop"):
		return name + "_loop"
	return name


func _play(name: String, speed := 1.0) -> void:
	if anim == null:
		return
	var n: String = _clips[name] if _clips.has(name) else _clip(name)
	if n == current:
		anim.speed_scale = speed
		return
	if not anim.has_animation(n):
		n = _clips.get("idle", "idle")
		if not anim.has_animation(n):
			return
	anim.speed_scale = speed
	if current == n:
		return
	anim.play(n, FADE)
	current = n


func react(action: String) -> void:
	reaction = {"action": action, "start": Time.get_ticks_msec()}
	if anim and anim.has_animation(_clip("happy")):
		current = ""
		anim.stop()
		_play("happy")


func tick(t: float, activity := "idle", moving := false, dt := 1.0 / 60.0, animate := true) -> void:
	var elapsed: float = (Time.get_ticks_msec() - reaction["start"]) / 1000.0 if reaction != null else 99.0
	_set_face("smile" if elapsed < maxf(_happy_len,1.0) else ("closed" if activity in ["nap","shelter","hide"] else "open"))
	if activity == "held":
		# 들려 있을 때: 항상 같은 동작. 통통 걷기를 빠르게 돌려 허공에서 버둥버둥
		_play("bouncy_walk", 2.4)
	elif elapsed >= _happy_len:
		if moving:
			_play("walk", (0.6 + behavior["speed"] * 0.25)*walk_speed_scale)
		else:
			_play(ACTIVITY_CLIP.get(activity, "idle"))
	# 월드가 걸을 때 몸을 흔드는데, 모델 동작에 이미 들어 있으므로 되돌림
	position.y = 0
	rotation.z = sin(t * 13.0) * 0.12 if activity == "held" else 0.0
	if anim == null:
		return
	_pending_dt += minf(0.1, dt)
	if animate:
		anim.advance(minf(0.5, _pending_dt))
		_pending_dt = 0.0


func _set_face(value: String) -> void:
	if value == face_state: return
	face_state = value
	var texture: Texture2D = load(COAT_DIR + "newcat4face" + value + ".png")
	for mat in face_materials:
		mat.set_shader_parameter("use_map",true)
		mat.set_shader_parameter("map",texture)


## Observing a cat uses the same bright matte key/fill as UI portraits.
## Only uniforms on this cat's instance change; outlines/face animation stay intact.
func set_portrait_lighting(enabled: bool) -> void:
	for mesh in find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var mat = mesh.get_surface_override_material(surface)
			if mat is ShaderMaterial and mat.resource_name != "outline":
				mat.set_shader_parameter("portrait_mode", enabled)
