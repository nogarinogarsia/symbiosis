class_name GrandmaModel
extends Node3D
const PATH := "res://assets/models/grandma/npc_03_ash_beige_261203.glb"
const SMILE := "res://assets/models/grandma/npc_03_ash_beige.png"


## 크리스마스 맵이면 노르딕 할머니 (ThemeAssets)
static func model_path() -> String:
	return ThemeAssets.grandma().get("glb", PATH)
var animation: AnimationPlayer
var face_materials: Array = []
var neutral: Array = []

func _ready() -> void:
	var body: Node3D = (AssetPreload.get_resource(model_path()) as PackedScene).instantiate()
	body.scale = Vector3.ONE*float(ThemeAssets.grandma().get("scale", 1.257861635))
	add_child(body)
	Props.toonify(body,"smooth")
	for mesh in body.find_children("*","MeshInstance3D",true,false):
		for surface in mesh.mesh.get_surface_count():
			var material = mesh.get_surface_override_material(surface)
			if material is ShaderMaterial and material.resource_name == "Body_baked_0":
				face_materials.append(material)
				neutral.append(material.get_shader_parameter("map"))
	animation = body.find_child("AnimationPlayer",true,false)
	if animation:
		animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		animation.get_animation("SitIdle").loop_mode = Animation.LOOP_LINEAR
		animation.play("SitIdle")
		animation.advance(.1)
		animation.animation_finished.connect(func(clip):
			if clip == "Greet":
				for i in face_materials.size(): face_materials[i].set_shader_parameter("map",neutral[i])
				animation.play("SitIdle",.2))

func greet() -> void:
	if not animation: return
	var smile: Texture2D = load(ThemeAssets.grandma().get("smile", SMILE))
	for material in face_materials: material.set_shader_parameter("map",smile)
	animation.play("Greet",.18)

func _process(dt: float) -> void:
	if animation: animation.advance(minf(dt,.1))

func _build_furniture() -> void:
	var wood := ToonMat.toon(0xb58a57)
	var box := func(dim: Vector3,pos: Vector3,material: Material):
		add_child(ToonMat.mesh_node(ThreeGeo.box(dim.x,dim.y,dim.z),material,pos))
	box.call(Vector3(.8,.09,.72),Vector3(0,.37,-.13),wood)
	for x in [-.29,.29]:
		for z in [-.38,.14]: box.call(Vector3(.08,.34,.08),Vector3(x,.17,z),wood)
	box.call(Vector3(1.25,.09,.78),Vector3(0,.832,.69),wood)
	box.call(Vector3(1.17,.015,.70),Vector3(0,.883,.69),ToonMat.toon(0xb4c589))
	for x in [-.50,.50]:
		for z in [.40,.96]: box.call(Vector3(.075,.78,.075),Vector3(x,.39,z),wood)
