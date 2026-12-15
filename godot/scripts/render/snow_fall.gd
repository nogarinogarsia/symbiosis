class_name SnowFall
extends CPUParticles3D
## 크리스마스 맵: 화면 전체에 눈이 내림. 카메라가 보는 곳(땅) 위에 상자 범위로 눈송이를 뿌리고 따라다님

const AREA := Vector3(34, 1, 28)   # 눈을 뿌리는 범위 (가로·세로, 게임 단위)
const HEIGHT := 13.0               # 땅에서 이만큼 위에서 떨어지기 시작


func _init() -> void:
	amount = 800
	lifetime = 14.0
	preprocess = 14.0                 # 시작하자마자 화면에 눈이 가득
	local_coords = true              # 눈이 카메라와 함께 움직임: 걸어도 앞쪽이 비지 않고 서 있을 때와 같은 양으로 보임
	emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emission_box_extents = AREA * 0.5
	direction = Vector3(0.25, -1, 0.1)
	spread = 12.0
	gravity = Vector3(0.03, -0.14, 0)
	initial_velocity_min = 0.25
	initial_velocity_max = 0.45
	scale_amount_min = 0.55
	scale_amount_max = 1.25
	var curve := Curve.new()          # 생길 때·사라질 때 부드럽게
	curve.add_point(Vector2(0, 0))
	curve.add_point(Vector2(0.08, 1))
	curve.add_point(Vector2(0.85, 1))
	curve.add_point(Vector2(1, 0))
	scale_amount_curve = curve
	var quad := QuadMesh.new()
	quad.size = Vector2(0.13, 0.13)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = false
	mat.albedo_color = Color(1, 1, 1, 0.92)
	mat.albedo_texture = _flake_texture()
	quad.material = mat
	mesh = quad
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _flake_texture() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.85))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	return t


## 카메라가 바라보는 땅 지점 위로 옮김 (튜토리얼 연출 카메라도 그대로 따라감)
func follow(camera: Camera3D) -> void:
	var from := camera.global_position
	var fwd := -camera.global_basis.z
	var dist := 30.0
	if fwd.y < -0.05:
		dist = clampf(from.y / -fwd.y, 5.0, 60.0)
	var look := from + fwd * dist
	global_position = Vector3(look.x, look.y + HEIGHT, look.z)
