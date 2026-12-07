class_name MapEditor
extends Node
## 맵 편집 모드 (웹: ?edit=1 · 데스크톱: --edit). 소품 선택·끌어 옮기기·회전·크기·추가·삭제·되돌리기,
## map-layout.json 내려받기·불러오기. 게임 기능·저장 데이터는 건드리지 않음(편집 모드는 메모리 저장소만 씀).
## 저장 파일은 godot/assets/web/map-layout.json 형식 그대로(MapLayout.normalize).

const DRAFT_KEY := "nyangMapDraft"        # 브라우저 localStorage: 저장 안 한 편집 임시 보관
const UNDO_MAX := 120
const DRAG_START_PX := 5.0
const PAN_SPEED := 14.0                   # 키보드 화면 이동 (단위/초)
const ZOOM_MIN := 6.0
const ZOOM_MAX := 42.0

var main: Node
var world: WorldView
var layer: CanvasLayer
var layout: Dictionary
var props: Array                           # layout["props"] (같은 참조)

var selected := -1                         # props 인덱스
var objs := {}                             # props 인덱스 -> Node3D
var marker: MeshInstance3D
var undo_stack: Array = []
var redo_stack: Array = []
var edits := 0
var from_draft := false

var cam := Vector3.ZERO
var zoom := 16.0
var keys := {}
var _press_pos := Vector2.ZERO
var _press_idx := -1
var _dragging := false
var _drag_plane_y := 0.0
var _drag_offset := Vector2.ZERO
var _drag_before: Array = []
var _panning := false
var _pan_last := Vector2.ZERO

# UI
var root: Control
var status: Label
var sel_box: Control
var sel_name: Label
var spin := {}                             # "x","z","ry","s" -> SpinBox
var _syncing := false
var add_list: VBoxContainer
var search: LineEdit
var draft_bar: Control
var panel: PanelContainer
var scroll: ScrollContainer


static func is_requested() -> bool:
	if "--edit" in OS.get_cmdline_user_args():
		return true
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('edit') || ''", true)) == "1"
	return false


## 브라우저에 남겨 둔 임시 저장본 (없으면 "")
static func load_draft() -> String:
	if not OS.has_feature("web"):
		return ""
	var v = JavaScriptBridge.eval("localStorage.getItem('" + DRAFT_KEY + "') || ''", true)
	return str(v) if v != null else ""


static func store_draft(text: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("localStorage.setItem('" + DRAFT_KEY + "', " + JSON.stringify(text) + ")", true)


static func clear_draft() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("localStorage.removeItem('" + DRAFT_KEY + "')", true)


func setup(main_node: Node, world_view: WorldView, canvas: CanvasLayer, loaded_from_draft: bool) -> MapEditor:
	main = main_node
	world = world_view
	layer = canvas
	from_draft = loaded_from_draft
	layout = world.layout
	props = layout["props"]
	world.set_process(false)             # 집사 이동·카메라 따라가기 정지, 편집기가 카메라를 맡음
	world.enabled = false
	var start: Dictionary = layout["places"]["player"]
	cam = Vector3(start["x"], world.T(start["x"], start["z"]), start["z"])
	_remap()
	_make_marker()
	_build_ui()
	_place_camera()
	return self


# ───── 소품 ↔ 3D 오브젝트 ─────
func _remap() -> void:
	objs = {}
	for o in world.prop_objects:
		if not is_instance_valid(o): continue
		var item = o.get_meta("prop", null)
		for i in props.size():
			if is_same(props[i], item):
				objs[i] = o
				break


func _rebuild(keep := -1) -> void:
	world._load_props(props)
	_remap()
	_select(keep if keep >= 0 and keep < props.size() else -1)
	_refresh_status()


func _make_marker() -> void:
	marker = MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.9
	t.outer_radius = 1.15
	t.rings = 32
	t.ring_segments = 8
	marker.mesh = t
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("#f2bf3d")
	m.no_depth_test = true
	marker.material_override = m
	marker.visible = false
	world.add_child(marker)


func _select(i: int) -> void:
	selected = i if objs.has(i) else -1
	marker.visible = selected >= 0
	if selected >= 0:
		_place_marker()
	_sync_panel()


func _place_marker() -> void:
	var o: Node3D = objs[selected]
	var item: Dictionary = props[selected]
	var e := Props.entry(item["asset"])
	var r := 1.0
	if not e.is_empty():
		var bb: Dictionary = e["bbox"]
		r = maxf(bb["max"][0] - bb["min"][0], bb["max"][2] - bb["min"][2]) * Props.asset_scale(item["asset"]) * item.get("s", 1.0) * 0.55
	marker.position = o.position + Vector3(0, 0.08, 0)
	marker.scale = Vector3.ONE * maxf(0.6, r)


func _apply_item(i: int) -> void:
	## props[i]의 값(x,z,ry,s)을 3D 오브젝트에 반영 (전체 다시 만들지 않음)
	if not objs.has(i): return
	var o: Node3D = objs[i]
	var item: Dictionary = props[i]
	o.position = Vector3(item["x"], world._prop_y(item), item["z"])
	o.rotation = Vector3(0, item.get("ry", 0.0), 0)
	o.scale = Vector3.ONE * (item.get("s", 1.0) * Props.asset_scale(item["asset"]))
	if i == selected: _place_marker()


# ───── 되돌리기 ─────
func _snapshot() -> Array:
	return props.duplicate(true)


func _push_undo(before: Array) -> void:
	undo_stack.append(before)
	if undo_stack.size() > UNDO_MAX: undo_stack.pop_front()
	redo_stack.clear()
	edits += 1
	_after_change()


func _restore(snapshot: Array) -> void:
	props.clear()
	for p in snapshot: props.append(p)
	_rebuild(selected)
	_after_change()


func undo() -> void:
	if undo_stack.is_empty(): return
	redo_stack.append(_snapshot())
	edits -= 1
	_restore(undo_stack.pop_back())


func redo() -> void:
	if redo_stack.is_empty(): return
	undo_stack.append(_snapshot())
	edits += 1
	_restore(redo_stack.pop_back())


func _after_change() -> void:
	store_draft(serialize())
	_refresh_status()


# ───── 편집 동작 ─────
func serialize() -> String:
	return JSON.stringify(MapLayout.normalize(layout), "  ") + "\n"


func save() -> void:
	main._save_file(serialize(), "map-layout.json")
	edits = 0
	_refresh_status("내려받았어요 → godot/assets/web/map-layout.json 자리에 넣으면 돼요")


func open_file() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("""(function(){var i=document.createElement('input');i.type='file';i.accept='.json,application/json';
			i.onchange=function(){var f=i.files[0];if(!f)return;f.text().then(function(t){window.__nyangOpenText=t;});};i.click();})()""", true)
	else:
		main._open_file(func(text): _apply_text(text))


func _apply_text(text: String) -> void:
	var raw = JSON.parse_string(text)
	if not (raw is Dictionary) or not raw.has("props"):
		_refresh_status("⚠ map-layout.json 형식이 아니에요")
		return
	# 장소·길·지형까지 모두 바꾸려면 마을을 새로 지어야 해서, 임시 저장본에 넣고 다시 불러옴
	store_draft(JSON.stringify(MapLayout.normalize(raw), "  ") + "\n")
	if OS.has_feature("web"):
		JavaScriptBridge.eval("location.reload()", true)
	else:
		main.get_tree().reload_current_scene()


func discard_draft() -> void:
	clear_draft()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("location.reload()", true)
	else:
		main.get_tree().reload_current_scene()


func delete_selected() -> void:
	if selected < 0: return
	var before := _snapshot()
	props.remove_at(selected)
	_push_undo(before)
	_rebuild(-1)


func duplicate_selected() -> void:
	if selected < 0: return
	var before := _snapshot()
	var copy: Dictionary = props[selected].duplicate(true)
	copy["x"] = snappedf(copy["x"] + 1.5, 0.01)
	props.insert(selected + 1, copy)
	_push_undo(before)
	_rebuild(selected + 1)


func add_prop(asset: String) -> void:
	var before := _snapshot()
	var item := {"asset": asset, "x": snappedf(cam.x, 0.01), "z": snappedf(cam.z, 0.01), "ry": 0.0, "s": 1.0}
	props.append(item)
	_push_undo(before)
	_rebuild(props.size() - 1)


func nudge(field: String, delta: float) -> void:
	if selected < 0: return
	var before := _snapshot()
	var item: Dictionary = props[selected]
	var v: float = item.get(field, 1.0 if field == "s" else 0.0) + delta
	if field == "s": v = clampf(v, 0.1, 10.0)
	if field == "ry": v = wrapf(v, -PI, PI)
	item[field] = snappedf(v, 0.001)
	_apply_item(selected)
	_push_undo(before)
	_sync_panel()


func set_field(field: String, v: float) -> void:
	if selected < 0 or _syncing: return
	var item: Dictionary = props[selected]
	if field == "ry": v = deg_to_rad(v)
	if is_equal_approx(item.get(field, 0.0), v): return
	var before := _snapshot()
	item[field] = snappedf(v, 0.001)
	_apply_item(selected)
	_push_undo(before)


# ───── 입력 ─────
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		_key(event)
	elif event is InputEventMouseButton:
		_mouse_button(event)
	elif event is InputEventMouseMotion:
		_mouse_motion(event)


func _key(e: InputEventKey) -> void:
	var k: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
	if k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		if e.pressed: keys[k] = true
		else: keys.erase(k)
		get_viewport().set_input_as_handled()
		return
	if not e.pressed: return
	var step_r := deg_to_rad(5.0 if e.shift_pressed else 15.0)
	var step_s := 0.01 if e.shift_pressed else 0.05
	if e.ctrl_pressed or e.meta_pressed:
		match k:
			KEY_Z: redo() if e.shift_pressed else undo()
			KEY_Y: redo()
			KEY_D: duplicate_selected()
			KEY_S: save()
			_: return
		get_viewport().set_input_as_handled()
		return
	match k:
		KEY_Q: nudge("ry", step_r)
		KEY_E: nudge("ry", -step_r)
		KEY_R: nudge("s", step_s)
		KEY_F: nudge("s", -step_s)
		KEY_DELETE, KEY_BACKSPACE: delete_selected()
		KEY_ESCAPE: _select(-1)
		KEY_BRACKETLEFT: zoom = clampf(zoom + 2, ZOOM_MIN, ZOOM_MAX)
		KEY_BRACKETRIGHT: zoom = clampf(zoom - 2, ZOOM_MIN, ZOOM_MAX)
		_: return
	get_viewport().set_input_as_handled()


## 패널 위: 휠은 목록 스크롤(ScrollContainer가 못 받는 경우 대비), 클릭은 맵에 닿지 않음
func _panel_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: scroll.scroll_vertical -= 80
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: scroll.scroll_vertical += 80
		if panel.is_inside_tree(): panel.accept_event()


func _mouse_button(e: InputEventMouseButton) -> void:
	if panel.get_global_rect().has_point(e.position):
		_panel_input(e)
		_panning = false
		return
	match e.button_index:
		MOUSE_BUTTON_WHEEL_UP: zoom = clampf(zoom - 1.5, ZOOM_MIN, ZOOM_MAX)
		MOUSE_BUTTON_WHEEL_DOWN: zoom = clampf(zoom + 1.5, ZOOM_MIN, ZOOM_MAX)
		MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			_panning = e.pressed
			_pan_last = e.position
		MOUSE_BUTTON_LEFT:
			if e.pressed:
				_press_pos = e.position
				_press_idx = _pick(e.position)
				_dragging = false
				if _press_idx >= 0:
					var o: Node3D = objs[_press_idx]
					_drag_plane_y = o.position.y
					var hit = _ground_hit(e.position, _drag_plane_y)
					_drag_offset = Vector2(o.position.x, o.position.z) - (Vector2(hit.x, hit.z) if hit != null else Vector2(o.position.x, o.position.z))
			else:
				if _dragging:
					_dragging = false
					_push_undo(_drag_before)
					_sync_panel()
				elif _press_idx >= 0:
					_select(_press_idx)
				else:
					_select(-1)
				_press_idx = -1
	get_viewport().set_input_as_handled()


func _mouse_motion(e: InputEventMouseMotion) -> void:
	if _panning:
		var d := e.position - _pan_last
		_pan_last = e.position
		var k := zoom / 520.0
		cam.x -= d.x * k
		cam.z -= d.y * k
		_clamp_cam()
		return
	if _press_idx < 0 or not (e.button_mask & MOUSE_BUTTON_MASK_LEFT): return
	if not _dragging:
		if e.position.distance_to(_press_pos) < DRAG_START_PX: return
		_dragging = true
		_drag_before = _snapshot()
		_select(_press_idx)
	var hit = _ground_hit(e.position, _drag_plane_y)
	if hit == null: return
	var item: Dictionary = props[_press_idx]
	var b: Dictionary = MapLayout.MAP_BOUNDS
	item["x"] = snappedf(clampf(hit.x + _drag_offset.x, b["minX"], b["maxX"]), 0.01)
	item["z"] = snappedf(clampf(hit.z + _drag_offset.y, b["minZ"], b["maxZ"]), 0.01)
	_apply_item(_press_idx)
	_sync_panel()


func _ground_hit(screen: Vector2, y: float):
	return Plane(Vector3.UP, y).intersects_ray(world.camera.project_ray_origin(screen), world.camera.project_ray_normal(screen))


## 화면 좌표 아래 소품 (메시 바운딩 박스 중 카메라에 가장 가까운 것)
func _pick(screen: Vector2) -> int:
	var origin := world.camera.project_ray_origin(screen)
	var dir := world.camera.project_ray_normal(screen)
	var best_t := INF
	var best := -1
	for i in objs:
		var o: Node3D = objs[i]
		for mi in o.find_children("*", "MeshInstance3D", true, false):
			var aabb: AABB = mi.global_transform * mi.get_aabb()
			var hit = aabb.intersects_ray(origin, dir)
			if hit != null and (hit - origin).length() < best_t:
				best_t = (hit - origin).length()
				best = i
	return best


# ───── 카메라 ─────
func _process(dt: float) -> void:
	var vis := get_viewport().get_visible_rect().size
	panel.size = Vector2(300, vis.y - 20)   # 패널은 화면 높이에 맞추고 안쪽 목록만 스크롤
	var v := Vector2.ZERO
	if keys.has(KEY_W) or keys.has(KEY_UP): v.y -= 1
	if keys.has(KEY_S) or keys.has(KEY_DOWN): v.y += 1
	if keys.has(KEY_A) or keys.has(KEY_LEFT): v.x -= 1
	if keys.has(KEY_D) or keys.has(KEY_RIGHT): v.x += 1
	if v != Vector2.ZERO:
		v = v.normalized() * PAN_SPEED * dt * (zoom / 16.0)
		cam.x += v.x
		cam.z += v.y
		_clamp_cam()
	_place_camera()
	if OS.has_feature("web"):
		var t = JavaScriptBridge.eval("(function(){var t=window.__nyangOpenText;window.__nyangOpenText=null;return t||''})()", true)
		if t != null and str(t) != "":
			_apply_text(str(t))


func _clamp_cam() -> void:
	var b: Dictionary = MapLayout.MAP_BOUNDS
	cam.x = clampf(cam.x, b["minX"], b["maxX"])
	cam.z = clampf(cam.z, b["minZ"], b["maxZ"] + 6)


func _place_camera() -> void:
	cam.y = world.T(cam.x, cam.z)
	world.cam_pos = cam
	world.view_distance = zoom
	world.follow_cat_id = null
	var vps := get_viewport().get_visible_rect().size
	world.camera.keep_aspect = Camera3D.KEEP_WIDTH if vps.y > vps.x else Camera3D.KEEP_HEIGHT
	world.place_camera()


# ───── 화면 ─────
func _build_ui() -> void:
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIKit.base_theme()
	layer.add_child(root)

	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.sb(Color("#fff6df", 0.96), 18, 2, UIKit.OUTLINE, Vector4(12, 10, 12, 10)))
	panel.position = Vector2(10, 10)
	panel.custom_minimum_size.x = 300
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.gui_input.connect(_panel_input)
	root.add_child(panel)

	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(scroll)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)

	col.add_child(UIKit.h2("🛠 맵 편집기", 18))
	col.add_child(UIKit.hint("소품을 클릭해 고르고 끌어서 옮겨요 · Q/E 회전 · R/F 크기 · Delete 삭제\nWASD·오른쪽 드래그 화면 이동 · 휠 확대 · Ctrl+Z 되돌리기 · Ctrl+S 저장"))
	status = UIKit.label("", 12, UIKit.INK2)
	col.add_child(status)

	draft_bar = UIKit.box([UIKit.label("브라우저에 남아 있던 편집본을 불러왔어요.", 12),
		UIKit.row([UIKit.button("원본으로 되돌리기", discard_draft, "gray", true)])], UIKit.YELLOW_BG, UIKit.LINE, 12, 0, 8)
	draft_bar.visible = from_draft
	col.add_child(draft_bar)

	col.add_child(UIKit.row([
		UIKit.button("💾 저장 (내려받기)", save, "leaf", true),
		UIKit.button("📂 불러오기", open_file, "gray", true),
		UIKit.button("↶ 되돌리기", undo, "gray", true),
		UIKit.button("↷ 다시", redo, "gray", true),
	]))

	# 선택한 소품
	sel_name = UIKit.h3("")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	for f in [["x", "가로 x", -40, 40, 0.1], ["z", "세로 z", -40, 40, 0.1], ["ry", "회전 °", -180, 180, 1], ["s", "크기", 0.1, 10, 0.05]]:
		grid.add_child(UIKit.label(f[1], 12))
		var sb := SpinBox.new()
		sb.min_value = f[2]
		sb.max_value = f[3]
		sb.step = f[4]
		sb.allow_greater = f[0] == "s"
		sb.custom_minimum_size.x = 120
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.value_changed.connect(func(v): set_field(f[0], v))
		spin[f[0]] = sb
		grid.add_child(sb)
	sel_box = UIKit.box([sel_name, grid, UIKit.row([
		UIKit.button("↺ 15°", func(): nudge("ry", deg_to_rad(15)), "gray", true),
		UIKit.button("↻ 15°", func(): nudge("ry", deg_to_rad(-15)), "gray", true),
		UIKit.button("＋ 크기", func(): nudge("s", 0.05), "gray", true),
		UIKit.button("－ 크기", func(): nudge("s", -0.05), "gray", true),
		UIKit.button("복제", duplicate_selected, "gray", true),
		UIKit.button("🗑 삭제", delete_selected, "peach", true),
	])], UIKit.PANEL_2, UIKit.LINE, 12, 0, 8)
	col.add_child(sel_box)

	# 소품 추가
	col.add_child(UIKit.section("소품 추가 (화면 가운데에 놓여요)"))
	search = LineEdit.new()
	search.placeholder_text = "이름으로 찾기"
	search.text_changed.connect(func(_t): _fill_add_list())
	col.add_child(search)
	add_list = VBoxContainer.new()
	add_list.add_theme_constant_override("separation", 3)
	col.add_child(add_list)
	_fill_add_list()
	_sync_panel()
	_refresh_status()


func _fill_add_list() -> void:
	for c in add_list.get_children(): c.queue_free()
	var q := search.text.strip_edges().to_lower()
	var groups := {"building": "건물", "furniture": "소품·가구", "nature": "자연"}
	var by_cat := {}
	for a in Props.catalog():
		var name: String = a.get("name", a["id"])
		if q != "" and not (name.to_lower().contains(q) or str(a["id"]).to_lower().contains(q)): continue
		if not ResourceLoader.exists(Props.BASE + str(a.get("file", ""))): continue
		by_cat.get_or_add(a.get("category", "etc"), []).append(a)
	for cat in ["building", "furniture", "nature"]:
		if not by_cat.has(cat): continue
		add_list.add_child(UIKit.label(groups.get(cat, cat), 11, UIKit.INK2, true))
		var flow := UIKit.row([], 4)
		for a in by_cat[cat]:
			var id: String = a["id"]
			var b := UIKit.button(a.get("name", id), func(): add_prop(id), "pale", true)
			b.tooltip_text = id
			flow.add_child(b)
		add_list.add_child(flow)


func _sync_panel() -> void:
	if sel_box == null: return
	sel_box.visible = selected >= 0
	if selected < 0: return
	var item: Dictionary = props[selected]
	var e := Props.entry(item["asset"])
	sel_name.text = "%s  (%s)  #%d" % [e.get("name", item["asset"]), item["asset"], selected + 1]
	_syncing = true
	spin["x"].value = item["x"]
	spin["z"].value = item["z"]
	spin["ry"].value = rad_to_deg(item.get("ry", 0.0))
	spin["s"].value = item.get("s", 1.0)
	_syncing = false


func _refresh_status(note := "") -> void:
	if status == null: return
	var unknown := 0
	for p in props:
		if Props.entry(p["asset"]).is_empty() or not ResourceLoader.exists(Props.BASE + str(Props.entry(p["asset"]).get("file", ""))): unknown += 1
	var s := "소품 %d개" % props.size()
	if unknown > 0: s += " · 모르는 에셋 %d개(보이지 않음)" % unknown
	s += " · 저장 안 한 편집 %d건" % edits if edits > 0 else " · ✓ 저장됨"
	if note != "": s += "\n" + note
	status.text = s
