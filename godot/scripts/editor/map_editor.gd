class_name MapEditor
extends Node
## 맵 편집 모드 (웹: ?edit=1 · 데스크톱: --edit).
## 소품: 선택·끌어 옮기기·회전·크기·추가·삭제 / 장소: 우리집·교배집·동물샵·도서관·이웃집·시작 위치 옮기기, 마당 크기·집 회전 /
## 길·광장: 곡선길 점 옮기기·추가·삭제, 폭, 광장 위치·반지름·종류. 되돌리기, map-layout.json 내려받기·불러오기.
## 게임 기능·저장 데이터는 건드리지 않음(편집 모드는 메모리 저장소만 씀). 저장 파일은 godot/assets/web/map-layout.json 형식 그대로.
## 장소·길이 바뀌면 마을을 통째로 다시 짓고(main.editor_rebuild_world), 소품만 바뀌면 소품만 다시 놓음.

const DRAFT_KEY := "nyangMapDraft"        # 브라우저 localStorage: 저장 안 한 편집 임시 보관
const UNDO_MAX := 120
const DRAG_START_PX := 5.0
const PAN_SPEED := 14.0                   # 키보드 화면 이동 (단위/초)
const ZOOM_MIN := 6.0
const ZOOM_MAX := 42.0
const PLACE_NAMES := {"home": "🏠 우리집", "breed": "💞 교배집(사랑방)", "shop": "🛍️ 동물샵(풍차)", "dex": "📖 유전 도서관", "neighbors": "🏘️ 이웃집 줄", "player": "🧑 시작 위치"}
const PLAZA_KINDS := ["stone", "grass", "sand", "lawn", "paw"]
const PLAZA_NAMES := {"stone": "돌바닥", "grass": "잔디(길 아래)", "sand": "모래", "lawn": "잔디(광장 위)", "paw": "발바닥 타일"}
const COLORS := {"place": "#6fa8dc", "slot": "#8bc34a", "road": "#f2a65a", "plaza": "#b48ad6", "sel": "#f2bf3d"}

var main: Node
var world: WorldView
var layer: CanvasLayer
var layout: Dictionary
var props: Array                           # layout["props"] (같은 참조)

var mode := "props"                        # props | places | roads
var selected := -1                         # props 인덱스 (소품 모드)
var sel := {}                              # 장소/길 모드 선택: {kind: place|slot|road|plaza, id|i, p}
var objs := {}                             # props 인덱스 -> Node3D
var handles := {}                          # Node3D -> {kind, id|i, p}
var gizmos: Node3D                         # 마을을 다시 지어도 살아남는 표시들
var marker: MeshInstance3D
var undo_stack: Array = []
var redo_stack: Array = []
var edits := 0
var from_draft := false
var _busy := false

var cam := Vector3.ZERO
var zoom := 16.0
var keys := {}
var _press_pos := Vector2.ZERO
var _press_idx := -1                       # 소품
var _press_handle: Node3D = null           # 장소·길
var _dragging := false
var _drag_plane_y := 0.0
var _drag_offset := Vector2.ZERO
var _drag_before: Dictionary = {}
var _panning := false
var _pan_last := Vector2.ZERO

# UI
var root: Control
var panel: PanelContainer
var scroll: ScrollContainer
var status: Label
var draft_bar: Control
var mode_buttons := {}
var prop_box: Control
var sel_name: Label
var spin := {}                             # "x","z","ry","s" -> SpinBox
var add_section: Array = []
var add_list: VBoxContainer
var search: LineEdit
var place_box: Control
var place_name: Label
var pspin := {}                            # "x","z","gw","gd","hry" -> SpinBox
var pspin_rows := {}                       # key -> [label, spinbox]
var road_box: Control
var road_name: Label
var rspin := {}                            # "w","x","z","r" -> SpinBox
var rspin_rows := {}
var kind_btn: OptionButton
var road_only: Array = []
var plaza_only: Array = []
var _syncing := false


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
	layer = canvas
	from_draft = loaded_from_draft
	gizmos = Node3D.new()
	add_child(gizmos)
	_make_marker()
	_attach_world(world_view)
	var start: Dictionary = layout["places"]["player"]
	cam = Vector3(start["x"], world.T(start["x"], start["z"]), start["z"])
	_build_ui()
	_place_camera()
	return self


func _attach_world(world_view: WorldView) -> void:
	world = world_view
	layout = world.layout
	props = layout["props"]
	world.set_process(false)             # 집사 이동·카메라 따라가기 정지, 편집기가 카메라를 맡음
	world.enabled = false
	_populate_world()
	_remap()
	_refresh_handles()


## 게임 UI가 하던 일: 이웃집·우리 크기·고양이를 게임 데이터로 채움 (편집 모드는 메모리 저장소의 새 게임 데이터)
func _populate_world() -> void:
	var g = GameState.current
	if g == null: return
	world.setup_npcs(g.npcs)
	var pen: Dictionary = g.pen_status()
	world.sync_pen(pen["level"], pen["capacity"], pen["count"])
	var d := []
	for c in g.my_cats():
		d.append({"cat": c, "pen": "mine"})
	for n in g.npcs:
		for id in n["cats"]:
			var c = g.cat(id)
			if c != null:
				d.append({"cat": c, "pen": "npc:" + n["id"]})
	world.sync(d)
	world.sync_shop_cats(g.shop_cats())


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


func _rebuild_props(keep := -1) -> void:
	world._load_props(props)
	_remap()
	_select(keep if keep >= 0 and keep < props.size() else -1)
	_refresh_status()


## 장소·길·광장이 바뀜: 마을을 통째로 다시 지음 (1초쯤)
func _rebuild_world() -> void:
	if _busy: return
	_busy = true
	_refresh_status("마을을 다시 짓는 중…")
	MapLayout.set_layout(layout)
	var w: WorldView = await main.editor_rebuild_world()
	_attach_world(w)
	_select(-1)
	_busy = false
	_sync_panel()
	_refresh_status()


func _make_marker() -> void:
	marker = MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.9
	t.outer_radius = 1.15
	t.rings = 32
	t.ring_segments = 8
	marker.mesh = t
	marker.material_override = _unlit(COLORS["sel"])
	marker.visible = false
	gizmos.add_child(marker)


func _unlit(color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color)
	m.no_depth_test = true
	return m


func _select(i: int) -> void:
	selected = i if objs.has(i) else -1
	marker.visible = selected >= 0 and mode == "props"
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


# ───── 장소·길 표시(핸들) ─────
func _refresh_handles() -> void:
	for h in handles: h.queue_free()
	handles = {}
	if mode == "places":
		var P: Dictionary = layout["places"]
		for id in MapLayout.PLACE_IDS:
			if id == "neighbors" and not P["neighbors"].get("slots", []).is_empty():
				var slots: Array = P["neighbors"]["slots"]
				for k in slots.size():
					_add_handle({"kind": "slot", "i": k}, slots[k]["x"], slots[k]["z"], "🏘️ 이웃집 %d" % (k + 1), COLORS["slot"], 0.6)
				continue
			_add_handle({"kind": "place", "id": id}, P[id]["x"], P[id]["z"], PLACE_NAMES[id], COLORS["place"], 0.7)
	elif mode == "roads":
		var roads: Array = layout["roads"]
		for i in roads.size():
			var pts: Array = roads[i]["pts"]
			for p in pts.size():
				_add_handle({"kind": "road", "i": i, "p": p}, pts[p][0], pts[p][1], "길%d·%d" % [i + 1, p + 1] if p == 0 else "", COLORS["road"], 0.38)
		var plazas: Array = layout["plazas"]
		for i in plazas.size():
			var q: Dictionary = plazas[i]
			_add_handle({"kind": "plaza", "i": i}, q["x"], q["z"], "광장%d %s" % [i + 1, PLAZA_NAMES.get(q["kind"], q["kind"])], COLORS["plaza"], 0.55)
	_color_handles()


func _add_handle(info: Dictionary, x: float, z: float, text: String, color: String, r: float) -> Node3D:
	var h := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2
	s.radial_segments = 16
	s.rings = 8
	h.mesh = s
	h.material_override = _unlit(color)
	h.position = Vector3(x, world.T(x, z) + r + 0.1, z)
	h.set_meta("color", color)
	if text != "":
		var label := LabelSprite.make(text, "#fffaf0", "#6b4f3a", 0.7)
		label.position = Vector3(0, r + 0.9, 0)
		h.add_child(label)
	gizmos.add_child(h)
	handles[h] = info
	return h


func _color_handles() -> void:
	for h in handles:
		var on := _same_sel(handles[h], sel)
		h.material_override = _unlit(COLORS["sel"] if on else h.get_meta("color"))
		h.scale = Vector3.ONE * (1.3 if on else 1.0)


func _same_sel(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty() or a["kind"] != b["kind"]: return false
	match a["kind"]:
		"place": return a["id"] == b["id"]
		"road": return a["i"] == b["i"] and a["p"] == b["p"]
		_: return a["i"] == b["i"]


func _handle_of(info: Dictionary) -> Node3D:
	for h in handles:
		if _same_sel(handles[h], info): return h
	return null


## 선택한 장소/길 점/광장의 데이터 딕셔너리 (x,z 키를 가진 것) 또는 길 점 배열
func _sel_data() -> Variant:
	match sel.get("kind", ""):
		"place": return layout["places"][sel["id"]]
		"slot": return layout["places"]["neighbors"]["slots"][sel["i"]]
		"plaza": return layout["plazas"][sel["i"]]
		"road": return layout["roads"][sel["i"]]
	return null


func _sel_xz() -> Vector2:
	var d: Variant = _sel_data()
	if sel["kind"] == "road":
		var pt: Array = d["pts"][sel["p"]]
		return Vector2(pt[0], pt[1])
	return Vector2(d["x"], d["z"])


func _set_sel_xz(x: float, z: float) -> void:
	var d: Variant = _sel_data()
	x = snappedf(x, 0.01)
	z = snappedf(z, 0.01)
	if sel["kind"] == "road":
		d["pts"][sel["p"]] = [x, z]
	else:
		d["x"] = x
		d["z"] = z
	var h := _handle_of(sel)
	if h: h.position = Vector3(x, world.T(x, z) + h.mesh.radius + 0.1, z)


func _select_handle(info: Dictionary) -> void:
	sel = info
	_color_handles()
	_sync_panel()


# ───── 되돌리기 ─────
func _snapshot() -> Dictionary:
	return layout.duplicate(true)


func _push_undo(before: Dictionary, full := false) -> void:
	undo_stack.append({"layout": before, "full": full})
	if undo_stack.size() > UNDO_MAX: undo_stack.pop_front()
	redo_stack.clear()
	edits += 1
	_after_change()


func _restore(entry: Dictionary) -> void:
	var snap: Dictionary = entry["layout"]
	for k in snap: layout[k] = snap[k].duplicate(true) if snap[k] is Dictionary or snap[k] is Array else snap[k]
	for k in layout.keys():
		if not snap.has(k): layout.erase(k)
	props = layout["props"]
	if entry["full"]:
		await _rebuild_world()
	else:
		_rebuild_props(selected)
	_refresh_handles()
	_after_change()


func undo() -> void:
	if undo_stack.is_empty() or _busy: return
	var e: Dictionary = undo_stack.pop_back()
	redo_stack.append({"layout": _snapshot(), "full": e["full"]})
	edits -= 1
	_restore(e)


func redo() -> void:
	if redo_stack.is_empty() or _busy: return
	var e: Dictionary = redo_stack.pop_back()
	undo_stack.append({"layout": _snapshot(), "full": e["full"]})
	edits += 1
	_restore(e)


func _after_change() -> void:
	store_draft(serialize())
	_refresh_status()


# ───── 저장·불러오기 ─────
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
	store_draft(JSON.stringify(MapLayout.normalize(raw), "  ") + "\n")
	_reload()


func discard_draft() -> void:
	clear_draft()
	_reload()


func _reload() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("location.reload()", true)
	else:
		main.get_tree().reload_current_scene()


# ───── 소품 편집 ─────
func delete_selected() -> void:
	if mode != "props":
		_delete_sel()
		return
	if selected < 0: return
	var before := _snapshot()
	props.remove_at(selected)
	_push_undo(before)
	_rebuild_props(-1)


func duplicate_selected() -> void:
	if mode != "props" or selected < 0: return
	var before := _snapshot()
	var copy: Dictionary = props[selected].duplicate(true)
	copy["x"] = snappedf(copy["x"] + 1.5, 0.01)
	props.insert(selected + 1, copy)
	_push_undo(before)
	_rebuild_props(selected + 1)


func add_prop(asset: String) -> void:
	var before := _snapshot()
	var item := {"asset": asset, "x": snappedf(cam.x, 0.01), "z": snappedf(cam.z, 0.01), "ry": 0.0, "s": 1.0}
	props.append(item)
	_push_undo(before)
	_rebuild_props(props.size() - 1)


func nudge(field: String, delta: float) -> void:
	if mode != "props" or selected < 0: return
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
	if selected < 0 or _syncing or mode != "props": return
	var item: Dictionary = props[selected]
	if field == "ry": v = deg_to_rad(v)
	if is_equal_approx(item.get(field, 0.0), v): return
	var before := _snapshot()
	item[field] = snappedf(v, 0.001)
	_apply_item(selected)
	_push_undo(before)


# ───── 장소 편집 (숫자 입력) ─────
func set_place_field(key: String, v: float) -> void:
	if _syncing or sel.is_empty() or _busy: return
	var d: Variant = _sel_data()
	var cur: float = 0.0
	if key == "x" or key == "z":
		cur = _sel_xz().x if key == "x" else _sel_xz().y
	elif key == "hry":
		cur = rad_to_deg(d.get("hry", d.get("ry", 0.0)))
	else:
		cur = d.get(key, 0.0)
	if is_equal_approx(cur, v): return
	var before := _snapshot()
	if key == "x": _set_sel_xz(v, _sel_xz().y)
	elif key == "z": _set_sel_xz(_sel_xz().x, v)
	elif key == "hry": d["hry" if sel["kind"] == "place" else "ry"] = snappedf(deg_to_rad(v), 0.001)
	else: d[key] = snappedf(v, 0.01)
	_push_undo(before, true)
	await _rebuild_world()
	_refresh_handles()
	_select_handle(sel)


# ───── 길·광장 편집 ─────
func set_road_field(key: String, v: float) -> void:
	if _syncing or sel.is_empty() or _busy: return
	var d: Variant = _sel_data()
	if key == "x" or key == "z":
		set_place_field(key, v)
		return
	if is_equal_approx(d.get(key, 0.0), v): return
	var before := _snapshot()
	d[key] = snappedf(v, 0.01)
	_push_undo(before, true)
	await _rebuild_world()
	_refresh_handles()
	_select_handle(sel)


func set_plaza_kind(idx: int) -> void:
	if _syncing or sel.get("kind", "") != "plaza" or _busy: return
	var before := _snapshot()
	layout["plazas"][sel["i"]]["kind"] = PLAZA_KINDS[idx]
	_push_undo(before, true)
	await _rebuild_world()
	_refresh_handles()
	_select_handle(sel)


func add_road() -> void:
	if _busy: return
	var before := _snapshot()
	layout["roads"].append({"pts": [[snappedf(cam.x - 3, 0.01), snappedf(cam.z, 0.01)], [snappedf(cam.x + 3, 0.01), snappedf(cam.z, 0.01)]], "w": 3.0})
	_push_undo(before, true)
	await _rebuild_world()
	_refresh_handles()
	_select_handle({"kind": "road", "i": layout["roads"].size() - 1, "p": 1})


func add_plaza() -> void:
	if _busy: return
	var before := _snapshot()
	layout["plazas"].append({"x": snappedf(cam.x, 0.01), "z": snappedf(cam.z, 0.01), "r": 4.0, "kind": "stone"})
	_push_undo(before, true)
	await _rebuild_world()
	_refresh_handles()
	_select_handle({"kind": "plaza", "i": layout["plazas"].size() - 1})


## 선택한 길 점 뒤에 점 하나 추가 (다음 점과의 중간, 끝이면 같은 방향으로 3칸)
func add_road_point() -> void:
	if sel.get("kind", "") != "road" or _busy: return
	var before := _snapshot()
	var pts: Array = layout["roads"][sel["i"]]["pts"]
	var p: int = sel["p"]
	var a := Vector2(pts[p][0], pts[p][1])
	var b: Vector2
	if p + 1 < pts.size():
		b = (a + Vector2(pts[p + 1][0], pts[p + 1][1])) / 2
	else:
		var prev := Vector2(pts[p - 1][0], pts[p - 1][1]) if p > 0 else a - Vector2(3, 0)
		b = a + (a - prev).normalized() * 3
	pts.insert(p + 1, [snappedf(b.x, 0.01), snappedf(b.y, 0.01)])
	_push_undo(before, true)
	await _rebuild_world()
	_refresh_handles()
	_select_handle({"kind": "road", "i": sel["i"], "p": p + 1})


func _delete_sel() -> void:
	if sel.is_empty() or _busy: return
	var before := _snapshot()
	match sel["kind"]:
		"road":
			var pts: Array = layout["roads"][sel["i"]]["pts"]
			if pts.size() > 2:
				pts.remove_at(sel["p"])
			else:
				layout["roads"].remove_at(sel["i"])
		"plaza":
			layout["plazas"].remove_at(sel["i"])
		_:
			_refresh_status("장소는 지울 수 없어요 (옮기기만)")
			return
	_push_undo(before, true)
	sel = {}
	await _rebuild_world()
	_refresh_handles()
	_sync_panel()


func delete_road() -> void:
	if sel.get("kind", "") != "road" or _busy: return
	var before := _snapshot()
	layout["roads"].remove_at(sel["i"])
	_push_undo(before, true)
	sel = {}
	await _rebuild_world()
	_refresh_handles()
	_sync_panel()


# ───── 모드 ─────
func set_mode(m: String) -> void:
	if _busy: return
	mode = m
	sel = {}
	_select(-1)
	_refresh_handles()
	for k in mode_buttons:
		mode_buttons[k].disabled = k == m
	_sync_panel()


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
		KEY_ESCAPE:
			_select(-1)
			sel = {}
			_color_handles()
			_sync_panel()
		KEY_1: set_mode("props")
		KEY_2: set_mode("places")
		KEY_3: set_mode("roads")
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
			if _busy: return
			if e.pressed:
				_press_pos = e.position
				_dragging = false
				_press_idx = -1
				_press_handle = null
				if mode == "props":
					_press_idx = _pick(e.position)
					if _press_idx >= 0:
						var o: Node3D = objs[_press_idx]
						_drag_plane_y = o.position.y
						_drag_offset = _offset_from(e.position, Vector2(o.position.x, o.position.z))
				else:
					_press_handle = _pick_handle(e.position)
					if _press_handle:
						_drag_plane_y = _press_handle.position.y
						_drag_offset = _offset_from(e.position, Vector2(_press_handle.position.x, _press_handle.position.z))
			else:
				if _dragging:
					_dragging = false
					if mode == "props":
						_push_undo(_drag_before)
						_sync_panel()
					else:
						_push_undo(_drag_before, true)
						await _rebuild_world()
						_refresh_handles()
						_select_handle(sel)
				elif mode == "props":
					_select(_press_idx)
				elif _press_handle:
					_select_handle(handles[_press_handle])
				else:
					sel = {}
					_color_handles()
					_sync_panel()
				_press_idx = -1
				_press_handle = null
	get_viewport().set_input_as_handled()


func _offset_from(screen: Vector2, at: Vector2) -> Vector2:
	var hit = _ground_hit(screen, _drag_plane_y)
	return at - (Vector2(hit.x, hit.z) if hit != null else at)


func _mouse_motion(e: InputEventMouseMotion) -> void:
	if _panning:
		var d := e.position - _pan_last
		_pan_last = e.position
		var k := zoom / 520.0
		cam.x -= d.x * k
		cam.z -= d.y * k
		_clamp_cam()
		return
	if (_press_idx < 0 and _press_handle == null) or not (e.button_mask & MOUSE_BUTTON_MASK_LEFT): return
	if not _dragging:
		if e.position.distance_to(_press_pos) < DRAG_START_PX: return
		_dragging = true
		_drag_before = _snapshot()
		if mode == "props": _select(_press_idx)
		else: _select_handle(handles[_press_handle])
	var hit = _ground_hit(e.position, _drag_plane_y)
	if hit == null: return
	var b: Dictionary = MapLayout.MAP_BOUNDS
	var x := snappedf(clampf(hit.x + _drag_offset.x, b["minX"], b["maxX"]), 0.01)
	var z := snappedf(clampf(hit.z + _drag_offset.y, b["minZ"], b["maxZ"]), 0.01)
	if mode == "props":
		var item: Dictionary = props[_press_idx]
		item["x"] = x
		item["z"] = z
		_apply_item(_press_idx)
	else:
		_set_sel_xz(x, z)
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


func _pick_handle(screen: Vector2) -> Node3D:
	var origin := world.camera.project_ray_origin(screen)
	var dir := world.camera.project_ray_normal(screen)
	var best_t := INF
	var best: Node3D = null
	for h in handles:
		var aabb: AABB = h.global_transform * h.get_aabb()
		aabb = aabb.grow(0.25)
		var hit = aabb.intersects_ray(origin, dir)
		if hit != null and (hit - origin).length() < best_t:
			best_t = (hit - origin).length()
			best = h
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
	if not is_instance_valid(world) or world.camera == null: return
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

	# 모드
	var mrow := UIKit.row([], 4)
	for m in [["props", "1 소품"], ["places", "2 장소"], ["roads", "3 길·광장"]]:
		var b := UIKit.button(m[1], func(): set_mode(m[0]), "yellow", true)
		mode_buttons[m[0]] = b
		mrow.add_child(b)
	col.add_child(mrow)
	mode_buttons["props"].disabled = true

	# ── 소품 모드 ──
	sel_name = UIKit.h3("")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	for f in [["x", "가로 x", -40, 40, 0.1], ["z", "세로 z", -40, 40, 0.1], ["ry", "회전 °", -180, 180, 1], ["s", "크기", 0.1, 10, 0.05]]:
		grid.add_child(UIKit.label(f[1], 12))
		var sb := _spin(f[2], f[3], f[4], func(v): set_field(f[0], v))
		spin[f[0]] = sb
		grid.add_child(sb)
	prop_box = UIKit.box([sel_name, grid, UIKit.row([
		UIKit.button("↺ 15°", func(): nudge("ry", deg_to_rad(15)), "gray", true),
		UIKit.button("↻ 15°", func(): nudge("ry", deg_to_rad(-15)), "gray", true),
		UIKit.button("＋ 크기", func(): nudge("s", 0.05), "gray", true),
		UIKit.button("－ 크기", func(): nudge("s", -0.05), "gray", true),
		UIKit.button("복제", duplicate_selected, "gray", true),
		UIKit.button("🗑 삭제", delete_selected, "peach", true),
	])], UIKit.PANEL_2, UIKit.LINE, 12, 0, 8)
	col.add_child(prop_box)
	var hint1 := UIKit.hint("소품을 클릭해 고르고 끌어서 옮겨요 · Q/E 회전 · R/F 크기 · Delete 삭제\nWASD·오른쪽 드래그 화면 이동 · 휠 확대 · Ctrl+Z 되돌리기 · Ctrl+S 저장")
	col.add_child(hint1)
	var add_title := UIKit.section("소품 추가 (화면 가운데에 놓여요)")
	col.add_child(add_title)
	search = LineEdit.new()
	search.placeholder_text = "이름으로 찾기"
	search.text_changed.connect(func(_t): _fill_add_list())
	col.add_child(search)
	add_list = VBoxContainer.new()
	add_list.add_theme_constant_override("separation", 3)
	col.add_child(add_list)
	add_section = [hint1, add_title, search, add_list]
	_fill_add_list()

	# ── 장소 모드 ──
	place_name = UIKit.h3("")
	var pgrid := GridContainer.new()
	pgrid.columns = 2
	pgrid.add_theme_constant_override("h_separation", 8)
	pgrid.add_theme_constant_override("v_separation", 4)
	for f in [["x", "가로 x", -40, 40, 0.1], ["z", "세로 z", -40, 40, 0.1], ["gw", "마당 가로", 6, 40, 0.5], ["gd", "마당 세로", 6, 40, 0.5], ["hry", "집 회전 °", -180, 180, 1]]:
		var l := UIKit.label(f[1], 12)
		var sb := _spin(f[2], f[3], f[4], func(v): set_place_field(f[0], v))
		pspin[f[0]] = sb
		pspin_rows[f[0]] = [l, sb]
		pgrid.add_child(l)
		pgrid.add_child(sb)
	place_box = UIKit.box([place_name, pgrid], UIKit.PANEL_2, UIKit.LINE, 12, 0, 8)
	col.add_child(place_box)
	var hint2 := UIKit.hint("둥근 표시를 클릭해 고르고 끌어서 옮겨요. 놓으면 마을을 다시 지어요(1초쯤).\n우리집·이웃집은 마당 크기와 집 회전도 바꿀 수 있어요.")
	col.add_child(hint2)
	place_box.set_meta("hint", hint2)

	# ── 길·광장 모드 ──
	road_name = UIKit.h3("")
	var rgrid := GridContainer.new()
	rgrid.columns = 2
	rgrid.add_theme_constant_override("h_separation", 8)
	rgrid.add_theme_constant_override("v_separation", 4)
	for f in [["x", "가로 x", -40, 40, 0.1], ["z", "세로 z", -40, 40, 0.1], ["w", "길 폭", 0.5, 20, 0.5], ["r", "반지름", 0.5, 40, 0.5]]:
		var l := UIKit.label(f[1], 12)
		var sb := _spin(f[2], f[3], f[4], func(v): set_road_field(f[0], v))
		rspin[f[0]] = sb
		rspin_rows[f[0]] = [l, sb]
		rgrid.add_child(l)
		rgrid.add_child(sb)
	kind_btn = OptionButton.new()
	for k in PLAZA_KINDS: kind_btn.add_item(PLAZA_NAMES[k])
	kind_btn.item_selected.connect(set_plaza_kind)
	var kind_label := UIKit.label("바닥 종류", 12)
	rgrid.add_child(kind_label)
	rgrid.add_child(kind_btn)
	plaza_only = [kind_label, kind_btn, rspin_rows["r"][0], rspin_rows["r"][1]]
	var b_addpt := UIKit.button("＋ 점 추가", add_road_point, "gray", true)
	var b_delpt := UIKit.button("점 삭제", _delete_sel, "gray", true)
	var b_delroad := UIKit.button("🗑 길 삭제", delete_road, "peach", true)
	var b_delplaza := UIKit.button("🗑 광장 삭제", _delete_sel, "peach", true)
	road_only = [b_addpt, b_delpt, b_delroad, rspin_rows["w"][0], rspin_rows["w"][1]]
	plaza_only.append(b_delplaza)
	road_box = UIKit.box([road_name, rgrid, UIKit.row([b_addpt, b_delpt, b_delroad, b_delplaza])], UIKit.PANEL_2, UIKit.LINE, 12, 0, 8)
	col.add_child(road_box)
	var rrow := UIKit.row([UIKit.button("＋ 새 길 (화면 가운데)", add_road, "pale", true), UIKit.button("＋ 새 광장", add_plaza, "pale", true)])
	col.add_child(rrow)
	var hint3 := UIKit.hint("주황 점이 곡선길의 점, 보라 점이 광장이에요. 끌어서 옮기고, 놓으면 마을을 다시 지어요.\n길은 점이 2개 남으면 '점 삭제'로 길 전체가 지워져요.")
	col.add_child(hint3)
	road_box.set_meta("extra", [rrow, hint3])

	_sync_panel()
	_refresh_status()


func _spin(lo: float, hi: float, step: float, cb: Callable) -> SpinBox:
	var sb := SpinBox.new()
	sb.min_value = lo
	sb.max_value = hi
	sb.step = step
	sb.allow_greater = true
	sb.allow_lesser = true
	sb.custom_minimum_size.x = 120
	sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sb.value_changed.connect(cb)
	return sb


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
	if prop_box == null: return
	_syncing = true
	prop_box.visible = mode == "props" and selected >= 0
	for c in add_section: c.visible = mode == "props"
	place_box.visible = mode == "places" and not sel.is_empty()
	place_box.get_meta("hint").visible = mode == "places"
	road_box.visible = mode == "roads" and not sel.is_empty()
	for c in road_box.get_meta("extra"): c.visible = mode == "roads"
	if prop_box.visible:
		var item: Dictionary = props[selected]
		var e := Props.entry(item["asset"])
		sel_name.text = "%s  (%s)  #%d" % [e.get("name", item["asset"]), item["asset"], selected + 1]
		spin["x"].value = item["x"]
		spin["z"].value = item["z"]
		spin["ry"].value = rad_to_deg(item.get("ry", 0.0))
		spin["s"].value = item.get("s", 1.0)
	if place_box.visible:
		var d: Variant = _sel_data()
		var xz := _sel_xz()
		var garden: bool = sel["kind"] == "slot" or (sel["kind"] == "place" and sel["id"] in ["home", "neighbors"] and MapLayout.is_garden(d))
		place_name.text = ("🏘️ 이웃집 %d (%s)" % [sel["i"] + 1, d.get("house", "기본 집")]) if sel["kind"] == "slot" else PLACE_NAMES[sel["id"]]
		pspin["x"].value = xz.x
		pspin["z"].value = xz.y
		for k in ["gw", "gd"]:
			var show: bool = sel["kind"] == "place" and garden
			for c in pspin_rows[k]: c.visible = show
			if show: pspin[k].value = d.get(k, 16.0 if k == "gw" else 14.0)
		var show_h: bool = garden
		for c in pspin_rows["hry"]: c.visible = show_h
		if show_h: pspin["hry"].value = rad_to_deg(d.get("hry", d.get("ry", 0.0)))
	if road_box.visible:
		var d: Variant = _sel_data()
		var xz := _sel_xz()
		var is_road: bool = sel["kind"] == "road"
		for c in road_only: c.visible = is_road
		for c in plaza_only: c.visible = not is_road
		rspin["x"].value = xz.x
		rspin["z"].value = xz.y
		if is_road:
			road_name.text = "곡선길 %d · 점 %d/%d" % [sel["i"] + 1, sel["p"] + 1, d["pts"].size()]
			rspin["w"].value = d["w"]
		else:
			road_name.text = "광장 %d" % (sel["i"] + 1)
			rspin["r"].value = d["r"]
			kind_btn.selected = PLAZA_KINDS.find(d["kind"])
	_syncing = false


func _refresh_status(note := "") -> void:
	if status == null: return
	var unknown := 0
	for p in props:
		var e := Props.entry(p["asset"])
		if e.is_empty() or not ResourceLoader.exists(Props.BASE + str(e.get("file", ""))): unknown += 1
	var s := "소품 %d개 · 곡선길 %d개 · 광장 %d개" % [props.size(), layout["roads"].size(), layout["plazas"].size()]
	if unknown > 0: s += " · 모르는 에셋 %d개(보이지 않음)" % unknown
	s += " · 저장 안 한 편집 %d건" % edits if edits > 0 else " · ✓ 저장됨"
	if note != "": s += "\n" + note
	status.text = s
