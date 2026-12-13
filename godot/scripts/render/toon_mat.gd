class_name ToonMat
extends RefCounted
## three MeshToonMaterial / MeshBasicMaterial 대응 머티리얼 생성.

const SHADERS := {
	"opaque": preload("res://shaders/toon.gdshader"),
	"double": preload("res://shaders/toon_double.gdshader"),
	"alpha": preload("res://shaders/toon_alpha.gdshader"),
	"alpha_double": preload("res://shaders/toon_alpha_double.gdshader"),
	"road_soft": preload("res://shaders/road_soft.gdshader"),   # 크리스마스 길: 가장자리를 눈이 덮으며 옅어짐
}


static func color_of(c) -> Color:
	if c is Color:
		return c
	if c is String:
		return Color(c)
	return Color.hex((int(c) << 8) | 0xFF)


## opts: map(Texture2D), transparent, opacity, double_sided, lit, emissive(Color), emissive_intensity,
##       emissive_from_map, fog, view_bias, map_repeat(Vector2), alpha_test
static func make(color, opts := {}) -> ShaderMaterial:
	var transparent: bool = opts.get("transparent", false)
	var double: bool = opts.get("double_sided", false)
	var key := ("alpha" if transparent else "opaque") if not double else ("alpha_double" if transparent else "double")
	if opts.get("soft_edge", false): key = "road_soft"
	var m := ShaderMaterial.new()
	m.shader = SHADERS[key]
	m.set_shader_parameter("albedo", color_of(color))
	m.set_shader_parameter("lit", opts.get("lit", true))
	if opts.has("map") and opts["map"] != null:
		m.set_shader_parameter("use_map", true)
		m.set_shader_parameter("map", opts["map"])
	if opts.has("map_repeat"):
		m.set_shader_parameter("map_repeat", opts["map_repeat"])
	if opts.has("opacity"):
		m.set_shader_parameter("opacity", opts["opacity"])
	if opts.has("emissive"):
		m.set_shader_parameter("emissive", color_of(opts["emissive"]))
		m.set_shader_parameter("emissive_intensity", opts.get("emissive_intensity", 1.0))
		m.set_shader_parameter("emissive_from_map", opts.get("emissive_from_map", false))
	if opts.has("fog"):
		m.set_shader_parameter("use_fog", opts["fog"])
	if opts.has("view_bias"):
		m.set_shader_parameter("view_bias", opts["view_bias"])
	if opts.has("alpha_test"):
		m.set_shader_parameter("alpha_test", opts["alpha_test"])
	if opts.has("render_priority"):
		m.render_priority = opts["render_priority"]
	if opts.get("smooth", false):
		m.set_shader_parameter("smooth_light", true)
	if opts.get("vertex_color", false):
		m.set_shader_parameter("use_vertex_color", true)
	if opts.has("tex_saturation"):
		m.set_shader_parameter("tex_saturation", opts["tex_saturation"])
		m.set_shader_parameter("tex_brightness", opts.get("tex_brightness", 1.0))
	return m


## glTF로 불러온 재질(StandardMaterial3D)을 같은 색·텍스처의 게임 재질로 바꾼다.
## mode: "toon"(배경 에셋, 웹 props.js toonify) · "basic"(구운 텍스처 고양이, unlit) · "smooth"(사람, MeshStandardMaterial)
static func from_gltf(src: Material, mode := "toon", vertex_color := false) -> ShaderMaterial:
	var opts := {}
	var color := Color(1, 1, 1)
	if src is BaseMaterial3D:
		var b: BaseMaterial3D = src
		color = b.albedo_color
		if b.albedo_texture != null:
			opts["map"] = b.albedo_texture
		opts["double_sided"] = b.cull_mode == BaseMaterial3D.CULL_DISABLED
		if b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			opts["alpha_test"] = b.alpha_scissor_threshold
		elif b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			opts["transparent"] = true
	opts["vertex_color"] = vertex_color   # three: 지오메트리에 color가 있으면 vertexColors
	# 재질 이름이 glow_ 로 시작하면 glTF 발광 색 유지 (트리 꼬마전구 등, 웹 props.js 와 같음)
	if src is BaseMaterial3D and src.resource_name.begins_with("glow_") and (src as BaseMaterial3D).emission_enabled:
		opts["emissive"] = (src as BaseMaterial3D).emission
		opts["emissive_intensity"] = maxf(1.0, (src as BaseMaterial3D).emission_energy_multiplier)
	if mode == "basic":
		opts["lit"] = false
	elif mode == "smooth":
		opts["smooth"] = true
	var m := make(color, opts)
	m.resource_name = src.resource_name if src != null else ""
	return m


static func toon(color, opts := {}) -> ShaderMaterial:
	return make(color, opts)


static func basic(color, opts := {}) -> ShaderMaterial:
	var o: Dictionary = opts.duplicate()
	o["lit"] = false
	return make(color, o)


## three: new Mesh(geometry, material) + position/scale/rotation(Euler XYZ)
static func mesh_node(geo: ThreeGeo, mat: Material, pos := Vector3.ZERO, scale := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = geo.mesh()
	mi.material_override = mat
	mi.position = pos
	mi.scale = scale
	mi.rotation_order = EULER_ORDER_XYZ
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func group(pos := Vector3.ZERO) -> Node3D:
	var g := Node3D.new()
	g.rotation_order = EULER_ORDER_XYZ
	g.position = pos
	return g
