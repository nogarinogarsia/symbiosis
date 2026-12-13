class_name ExhibitionTutorial
extends Control
## 과제전 공통 튜토리얼 (노션 「냥냥 빌리지 과제전 기획」): 프롤로그 → 이름 → 첫 쓰담 → 사랑방 첫 교배 → 첫 수입
## → 할머니 짝 추천 → 이웃집 교배 신청 → 특별한 아기(희귀 이상) → finished.
## 기존 게임 화면을 그대로 쓰고, 위에 화살표(지금 누를 곳 하나)와 대사만 얹는다. 클릭은 아래로 통과.
## 프로토타입(cookiepobi exhibition-handoff-1209)의 흐름·카메라·대사를 가져오고, 모양은 지금 UI(UIKit) 규칙을 따른다:
## 크림 창 + 갈색 글자, 이름은 리본, 실행 버튼은 초록, 강조는 노랑.

signal finished

const ARROW := Color(UIKit.GOLD)
# 화살표: UI의 「선택·강조」 노랑 + 따뜻한 갈색 테두리, 버튼과 같은 입술(같은 색을 짙게) + 창과 같은 부드러운 그림자
const ARROW_FILL := Color(UIKit.YELLOW)
const ARROW_EDGE := Color(UIKit.OUTLINE)
const ARROW_LIP := Color("#d9a531")
const ARROW_SHADOW := Color(0.25, 0.17, 0.08, 0.22)
## 오른쪽을 향한 화살표 한 개 (끝점이 원점). 몸통 끝은 둥글게, 몸통과 머리가 만나는 안쪽 모서리만 각지게
const ARROW_SHAPE := [Vector2(-80, -10), Vector2(-36, -10), Vector2(-38, -29), Vector2(0, 0), Vector2(-38, 29), Vector2(-36, 10), Vector2(-80, 10)]
const KNEE_DIST := 3.7
const KNEE_CAM_H := 1.55
const KNEE_LOOK_H := 1.3
const ARROW_RADII := [9.5, 0.0, 4.0, 3.0, 4.0, 0.0, 9.5]

var g: GameState
var world: WorldView
var ui: GameUI
var skipping := false
var target: Callable = Callable()   # -> Control / Vector2 / null
var say_box: PanelContainer
var say_who: HBoxContainer   # 말하는 사람 이름 리본 (UIKit.banner)
var say_text: Label
var say_extra: HBoxContainer
var next_btn: Button
var _waiting_next := false
var arrow_side := ""   # "" = 대상 위/아래에서 세로로, "side" = 대상 옆에서 가로로(아래 입력 칸을 가리지 않게)
var caption: Label
var caption_box: PanelContainer
var skip_btn: Button
var _bob := 0.0
var _rect := Rect2()
var _has_target := false
var _clipped := false   # 대상이 창 가장자리에서 잘림 → 테두리를 바깥으로 키우지 않음
# 튜토리얼에 쓰는 고양이
var white_m := ""
var white_f := ""
var black_m := ""
var black_f := ""
var tutorial_partner := ""
var goal_key := ""
var newest := ""   # 이웃 교배로 태어난 특별한 아기 (도서관 대사용)
var allow: Callable = Callable()   # 화살표 대상 말고도 눌러도 되는 곳 -> Array(Control / Rect2 / Vector2)
var lock := true   # 튜토리얼 중에는 화살표가 가리키는 곳만 눌림 (_input)
var _bounce := 0.0   # 막힌 곳을 누르면 화살표가 한 번 통통
var _tap_wait := false   # 로딩 직후 첫 화면: 누르면 프롤로그 시작
var look_only := false   # 가리키기만 하고 누를 수는 없음(수입 장면의 냥 잔액)
var hint_icon := ""   # 미니게임 설명 중 카드 옆 표시: "bar" / "run"
var auto := false   # 캡처 검증용: 화살표가 가리키는 곳을 스스로 누름 (NYANG_STEPS의 tutauto)
var _auto_t := 0.0


func setup(game: GameState, w: WorldView, game_ui: GameUI) -> ExhibitionTutorial:
	g = game
	world = w
	ui = game_ui
	return self


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 100   # 교배 미니게임(z 90) 위에도 대사와 화살표가 보이게
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UIKit.base_theme()
	# 프롤로그 자막: HUD·알림과 같은 크림 알약
	caption_box = PanelContainer.new()
	caption_box.add_theme_stylebox_override("panel", UIKit.hud_style(99, Vector4(24, 10, 24, 10)))
	caption_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption = UIKit.label("", 15, UIKit.INK, false, false)   # 대사 칸과 같은 본문 글꼴
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption_box.add_child(caption)
	caption_box.visible = false
	add_child(caption_box)
	# 대사 칸: 게임 창과 같은 크림 패널 + 말하는 사람은 이름 리본
	say_box = PanelContainer.new()
	say_box.add_theme_stylebox_override("panel", UIKit.panel_style(22, Vector4(20, 14, 20, 14)))
	say_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	say_who = UIKit.hbox([], 0)
	say_who.alignment = BoxContainer.ALIGNMENT_CENTER
	say_text = UIKit.label("", 15, UIKit.INK, false, true)
	say_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	say_extra = UIKit.hbox([], 8)
	say_extra.alignment = BoxContainer.ALIGNMENT_CENTER
	next_btn = UIKit.button("다음", func(): _waiting_next = false, "leaf", true)
	next_btn.focus_mode = Control.FOCUS_NONE
	next_btn.custom_minimum_size = Vector2(76, 30)
	next_btn.visible = false
	var next_row := UIKit.hbox([next_btn], 0)
	next_row.alignment = BoxContainer.ALIGNMENT_CENTER
	say_box.add_child(UIKit.vbox([say_who, say_text, say_extra, next_row], 4))
	say_box.gui_input.connect(func(ev):
		if _waiting_next and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_waiting_next = false)
	say_box.visible = false
	add_child(say_box)
	skip_btn = UIKit.button("튜토리얼 건너뛰기", skip, "pale", true)
	add_child(skip_btn)
	click_layer = Control.new()
	click_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	click_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(click_layer)
	for cid in g.mine:
		var c: Dictionary = g.cat(cid)
		match [c["ph"]["id"], c["sex"]]:
			["white", "M"]: white_m = cid
			["white", "F"]: white_f = cid
			["black", "M"]: black_m = cid
			["black", "F"]: black_f = cid
	tutorial_partner = g.seed_tutorial_neighbor()
	ui.tutorial_walk_text = true   # 이동 막대: 「사랑방으로 걸어가고 있어요.」
	get_viewport().size_changed.connect(_layout)
	_layout()
	_run()


func _layout() -> void:
	var vp := get_viewport_rect().size
	_place_say()
	_place_caption()
	var bs := skip_btn.get_combined_minimum_size()
	# 오른쪽 아래 내 고양이·지도 버튼과 겹치지 않게 왼쪽 아래
	skip_btn.position = Vector2(16, vp.y - bs.y - 16)


func _place_caption() -> void:
	var vp := get_viewport_rect().size
	# 알약 길이는 글자 길이에 맞춤. 화면보다 길 때만 줄바꿈
	var limit := vp.x - 128
	var text_w := _text_width(caption)
	caption.autowrap_mode = TextServer.AUTOWRAP_OFF if text_w <= limit else TextServer.AUTOWRAP_WORD_SMART
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if text_w <= limit and not caption.text.contains("\n") else HORIZONTAL_ALIGNMENT_LEFT
	caption.custom_minimum_size = Vector2(0 if text_w <= limit else limit, 0)
	caption_box.size = Vector2.ZERO
	var size := caption_box.get_combined_minimum_size()
	caption_box.size = size
	caption_box.position = Vector2((vp.x - size.x) / 2, vp.y - size.y - 48)


static func _text_width(l: Label) -> float:
	return l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x


func _process(delta: float) -> void:
	_bob += delta
	_bounce = maxf(0.0, _bounce - delta)
	_has_target = false
	if target.is_valid() and not skipping:
		var t = target.call()
		if t is Control and is_instance_valid(t) and t.is_visible_in_tree():
			_rect = _visible_rect(t)
			_clipped = _rect != t.get_global_rect()
			_has_target = _rect.size.x > 0 and _rect.size.y > 0
		elif t is Vector2:
			_rect = Rect2(t, Vector2.ZERO)
			_has_target = true
	if say_box.visible:
		say_box.size.y = 0
		_place_say()
	queue_redraw()
	if auto and not skipping:
		_autoplay(delta)


## 대상이 스크롤 목록·창 안에서 잘려 있으면 보이는 부분만 (테두리·화살표가 창 바깥에 그려지지 않게)
static func _visible_rect(c: Control) -> Rect2:
	var r := c.get_global_rect()
	var n := c.get_parent()
	while n != null:
		if n is Control and (n.clip_contents or n is ScrollContainer):
			r = r.intersection(n.get_global_rect())
		n = n.get_parent()
	return r


## 대사는 늘 화면 아래 가운데(프롤로그 자막 자리). 왼쪽 조이스틱·오른쪽 내 고양이/지도 버튼과는 겹치지 않게 폭을 줄이고,
## 화면이 너무 좁으면 그 버튼들 위로 올림. 지금 가리키는 곳을 덮을 때만 위쪽으로 피함.
func _place_say() -> void:
	var vp := get_viewport_rect().size
	var side := 150.0
	var max_w := minf(560.0, vp.x - 24)
	var bottom := vp.y - 20
	if (vp.x - max_w) / 2 < side:
		if vp.x - 2 * side >= 320:
			max_w = vp.x - 2 * side
		else:
			bottom = vp.y - 150
	# 칸 길이는 글자 길이에 맞춤 (가운데 정렬). 최대 폭을 넘을 때만 줄바꿈
	var inner := max_w - 40
	var text_w := _text_width(say_text) + 4
	say_text.autowrap_mode = TextServer.AUTOWRAP_OFF if text_w <= inner else TextServer.AUTOWRAP_WORD_SMART
	# 한 줄이면 가운데, 두 줄 이상이면 글은 왼쪽 정렬 (칸은 늘 화면 가운데)
	say_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if text_w <= inner and not say_text.text.contains("\n") else HORIZONTAL_ALIGNMENT_LEFT
	say_text.custom_minimum_size = Vector2(0 if text_w <= inner else inner, 0)
	say_box.custom_minimum_size = Vector2.ZERO
	say_box.size = Vector2.ZERO
	var size := say_box.get_combined_minimum_size()
	size.x = clampf(size.x, 160.0, max_w)
	say_box.size = size
	# 위치는 늘 화면 아래 가운데로 고정(가리키는 곳과 겹쳐도 옮기지 않음)
	say_box.position = Vector2((vp.x - size.x) / 2, bottom - size.y)


func _autoplay(delta: float) -> void:
	if is_instance_valid(ui.breed_challenge) and not _waiting_next:
		var bc = ui.breed_challenge
		bc._needs_release = false
		bc._space = (bc.sim.face - bc.sim.bar) - 0.3 * bc.sim.bar_velocity > 0
		if bc.sim.state != BreedChallengeSim.State.FAILED:
			return
	_auto_t += delta
	if _auto_t >= 1.3 and not _has_target and not _waiting_next and say_extra.visible and say_extra.get_child_count() > 0:
		_auto_t = 0.0
		print("AUTO extra ", say_extra.get_child(0).text)
		say_extra.get_child(0).pressed.emit()
		return
	if _auto_t < 1.3 or not (_has_target or _waiting_next) or (look_only and not _waiting_next):
		return
	_auto_t = 0.0
	if _waiting_next:
		print("AUTO next")
		_waiting_next = false
		return
	var t = target.call()
	if t is LineEdit:
		t.text = "관람객"
		print("AUTO name")
		t.text_submitted.emit(t.text)
	elif t is BaseButton:
		print("AUTO press ", t.text, " ", t.tooltip_text)
		t.pressed.emit()
	elif t is Vector2 and say_extra.visible and say_extra.get_child_count() > 0:
		print("AUTO extra ", say_extra.get_child(0).text)
		say_extra.get_child(0).pressed.emit()
	else:
		var at := _rect.get_center()
		print("AUTO click ", at, " ", t)
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			ev.position = at
			ev.global_position = at
			get_viewport().push_input(ev, true)


func _draw() -> void:
	_draw_hints()
	if not _has_target:
		return
	var vp := get_viewport_rect().size

	var pulse := 0.5 + 0.5 * sin(_bob * 5.0)
	var c := _rect.get_center()
	var tip: Vector2
	var dir: Vector2   # 화살표가 향하는 방향
	if arrow_side == "side" and _rect.size.x > 0:
		var right := _rect.end.x + 70 < vp.x
		dir = Vector2.LEFT if right else Vector2.RIGHT
		tip = Vector2(_rect.end.x + 8 if right else _rect.position.x - 8, c.y)
	else:
		var below := _rect.position.y < 130
		dir = Vector2.UP if below else Vector2.DOWN
		tip = Vector2(c.x, (_rect.end.y + 6) if below else (_rect.position.y - 6))
	tip -= dir * (8.0 + sin(_bob * 5.0) * 7.0 + 26.0 * sin(clampf(_bounce, 0.0, 0.45) / 0.45 * PI))
	tip.x = clampf(tip.x, 30, vp.x - 30)
	# 대상 강조: 둥근 테두리(크기 있는 UI) 또는 퍼지는 동그라미(화면 위 한 점)
	if _rect.size.x > 0:
		# 선택된 카드와 같은 노란 테두리 (UI의 「선택·강조」)
		var hl := StyleBoxFlat.new()
		hl.bg_color = Color(ARROW, 0.08 + 0.06 * pulse)
		hl.border_color = Color(ARROW, 0.95)
		hl.set_border_width_all(3)
		hl.set_corner_radius_all(18)
		hl.anti_aliasing = true
		draw_style_box(hl, _rect if _clipped else _rect.grow(5 + 2 * pulse))
	else:
		draw_circle(c, 16 + 10 * pulse, Color(ARROW, 0.22 * (1.0 - pulse) + 0.08))
		draw_arc(c, 14 + 8 * pulse, 0, TAU, 40, Color(ARROW, 0.95), 4.0, true)
	_draw_arrow(tip, dir)


## 화면 전체에 옅은 막, 지금 누를 곳 둘레만 뚫어 둠
func _draw_dim(vp: Vector2) -> void:
	var h := _hole().intersection(Rect2(Vector2.ZERO, vp))
	var col := Color(0.16, 0.10, 0.04, 0.20)
	draw_rect(Rect2(0, 0, vp.x, h.position.y), col)
	draw_rect(Rect2(0, h.end.y, vp.x, vp.y - h.end.y), col)
	draw_rect(Rect2(0, h.position.y, h.position.x, h.size.y), col)
	draw_rect(Rect2(h.end.x, h.position.y, vp.x - h.end.x, h.size.y), col)


func _hole() -> Rect2:
	if _rect.size.x > 0:
		return _rect.grow(8)
	return Rect2(_rect.position - Vector2(48, 48), Vector2(96, 96))


## 미니게임 설명 중: 내 고양이 카드 옆 「초록 칸」, 상대 카드 옆 「도망」 표시
func _draw_hints() -> void:
	if hint_icon == "" or not is_instance_valid(ui.breed_challenge):
		return
	var bc = ui.breed_challenge
	for card in [bc.father_card, bc.mother_card]:
		if not is_instance_valid(card):
			continue
		var is_target := _find(card, func(n): return n is Label and n.text == "상대") != null
		var kind := hint_icon
		if kind == "both":
			kind = "run" if is_target else "bar"
		elif (kind == "run") != is_target:
			continue
		var r: Rect2 = card.get_global_rect()
		var font := Fonts.title()
		var label := "초록 칸" if kind == "bar" else "도망"
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		# 아이콘 + 글자를 한 덩어리로 알약 가운데에 (가로·세로 모두)
		var icon_w := 24.0 if kind == "bar" else 20.0
		var content_w := icon_w + 6.0 + tw
		var w := content_w + 32.0
		var left_side: bool = r.get_center().x < get_viewport_rect().size.x / 2
		var x := r.position.x - w - 12 if left_side else r.end.x + 12
		var box := Rect2(x, r.get_center().y - 17, w, 34)
		var sb := UIKit.sb(UIKit.PANEL, 99, 2, UIKit.GOLD)
		sb.shadow_color = Color(0.25, 0.17, 0.08, 0.22)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(0, 3)
		draw_style_box(sb, box)
		var mid := box.get_center().y
		var left := box.position.x + (w - content_w) / 2
		if kind == "bar":
			var bar := StyleBoxFlat.new()
			bar.bg_color = Color(UIKit.GREEN)
			bar.set_corner_radius_all(5)
			draw_style_box(bar, Rect2(left, mid - 4.5, 24, 9))
		else:
			draw_texture_rect(UIKit.icon_tex("lightning"), Rect2(left, mid - 10, 20, 20), false, Color(UIKit.PEACH_D))
		var baseline := mid + (font.get_ascent(14) - font.get_descent(14)) / 2
		draw_string(font, Vector2(left + icon_w + 6, baseline), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(UIKit.INK))
		# 카드 쪽을 가리키는 작은 삼각형
		var tip_x := box.end.x + 7 if left_side else box.position.x - 7
		var base_x := box.end.x - 1 if left_side else box.position.x + 1
		var cy := box.get_center().y
		draw_colored_polygon(PackedVector2Array([Vector2(base_x, cy - 6), Vector2(tip_x, cy), Vector2(base_x, cy + 6)]), Color(UIKit.GOLD))


## 튜토리얼 중에는 화살표가 가리키는 곳(과 allow로 열어 둔 곳)만 눌림. 막힌 곳을 누르면 화살표가 통통
var _swallow_release := false
var click_layer: Control   # 게임과 같은 클릭 반짝임 (튜토리얼 화면 맨 위)
func _input(ev: InputEvent) -> void:
	# 게임 중과 같은 클릭 반짝임: 화면·UI 어디를 눌러도 (막힌 곳·프롤로그 포함)
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and is_instance_valid(click_layer):
		click_layer.move_to_front()
		var on_ui := get_viewport().gui_get_hovered_control() != null
		FxBurst.spawn(click_layer, ev.position, {"stars": 5 if on_ui else 4, "spread": 22 if on_ui else 16, "star_size": 10 if on_ui else 9, "life": 0.5 if on_ui else 0.4, "rings": 26.0 if on_ui else 0.0})
	if _tap_wait and ((ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed) or (ev is InputEventKey and ev.pressed and not ev.echo)):
		if skip_btn.is_visible_in_tree() and ev is InputEventMouseButton and skip_btn.get_global_rect().has_point(ev.position):
			return
		_tap_wait = false
		get_viewport().set_input_as_handled()
		return
	if not lock or skipping or is_instance_valid(ui.breed_challenge):
		return
	if ev is InputEventKey:
		if ev.pressed and not (get_viewport().gui_get_focus_owner() is LineEdit):
			get_viewport().set_input_as_handled()
		return
	var pos = null
	if ev is InputEventMouseButton and ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if not ev.pressed:
			if _swallow_release:
				_swallow_release = false
				get_viewport().set_input_as_handled()
			return
		pos = ev.position
	elif ev is InputEventScreenTouch:
		if not ev.pressed:
			if _swallow_release:
				_swallow_release = false
				get_viewport().set_input_as_handled()
			return
		pos = ev.position
	if pos == null or _click_ok(pos):
		return
	get_viewport().set_input_as_handled()
	_swallow_release = true
	if _has_target:
		_bounce = 0.45


func _click_ok(pos: Vector2) -> bool:
	if say_box.visible and say_box.get_global_rect().has_point(pos):
		return true
	if skip_btn.is_visible_in_tree() and skip_btn.get_global_rect().has_point(pos):
		return true
	var rb = get_parent().get("reset_btn")
	if rb is Control and rb.is_visible_in_tree() and rb.get_global_rect().has_point(pos):
		return true
	if _waiting_next:
		return false
	if _has_target and not look_only and _hole().has_point(pos):
		return true
	if allow.is_valid():
		for a in allow.call():
			if a is Control and is_instance_valid(a) and a.is_visible_in_tree() and a.get_global_rect().has_point(pos):
				return true
			if a is Rect2 and a.has_point(pos):
				return true
			if a is Vector2 and a.distance_to(pos) < 50:
				return true
	return false


## 납작한 노란 화살표: 한 색 + 테두리, 아래쪽 짙은 그림자(버튼 입술과 같은 느낌)
func _draw_arrow(tip: Vector2, dir: Vector2) -> void:
	var xf := Transform2D(dir.angle(), tip)
	var pts := PackedVector2Array()
	var lip := PackedVector2Array()
	var shadow := PackedVector2Array()
	for q in _rounded(ARROW_SHAPE, ARROW_RADII):
		var w: Vector2 = xf * q
		pts.append(w)
		lip.append(w + Vector2(0, 4))
		shadow.append(w + Vector2(0, 8))
	draw_colored_polygon(shadow, ARROW_SHADOW)
	draw_colored_polygon(lip, ARROW_LIP)
	draw_colored_polygon(pts, ARROW_FILL)
	var edge := PackedVector2Array(pts)
	edge.append(pts[0])
	draw_polyline(edge, ARROW_EDGE, 2.0, true)


## 꼭짓점마다 반지름 radii[i]로 둥글린 다각형 점 목록 (0이면 각진 그대로)
func _rounded(pts: Array, radii: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var p: Vector2 = pts[i]
		var r: float = radii[i]
		if r <= 0.0:
			out.append(p)
			continue
		var a: Vector2 = (pts[(i - 1 + n) % n] - p).normalized()
		var b: Vector2 = (pts[(i + 1) % n] - p).normalized()
		var half := a.angle_to(b) / 2.0
		var d := r / maxf(0.01, absf(sin(half)))
		var center := p + (a + b).normalized() * d
		var p1 := p + a * (r / maxf(0.01, absf(tan(half))))
		var p2 := p + b * (r / maxf(0.01, absf(tan(half))))
		var a1 := (p1 - center).angle()
		var a2 := (p2 - center).angle()
		var sweep := wrapf(a2 - a1, -PI, PI)
		for k in 7:
			out.append(center + Vector2.from_angle(a1 + sweep * k / 6.0) * r)
	return out


# ───── 도우미 ─────
## 한글은 글자 사이에서도 줄이 바뀌므로("높으/면"), 띄어쓰기에서만 줄이 바뀌도록 글자 사이에 단어 이음표(U+2060)를 넣음
static func keep_all(text: String) -> String:
	var out := ""
	var prev := " "
	for ch in text:
		if prev != " " and ch != " " and prev != "\n" and ch != "\n":
			out += "\u2060"
		out += ch
		prev = ch
	return out


func say(text: String, who := "", extra: Array = []) -> void:
	for ch in say_who.get_children():
		ch.queue_free()
	if who != "":
		say_who.add_child(UIKit.banner(who, "paw", 13))
	say_who.visible = who != ""
	say_text.text = keep_all(text)
	for ch in say_extra.get_children():
		ch.queue_free()
	for b in extra:
		say_extra.add_child(b)
	say_extra.visible = not extra.is_empty()
	say_box.visible = text != ""
	_place_say()
	_waiting_next = false
	next_btn.visible = false
	say_box.mouse_filter = Control.MOUSE_FILTER_IGNORE


## 대화(말하는 사람이 있는 대사)가 두 문장 이상이면 직접 읽고 「다음 ▶」을 눌러야 넘어감
func talk(text: String, who := "") -> void:
	say(text, who)
	if _sentences(text) >= 2:
		await _next()


## 이어지는 안내 대사: 두 문장 이상이면 「다음 ▶」, 한 문장이면 읽을 시간만큼 기다림
func line(text: String, who := "") -> void:
	say(text, who)
	if _sentences(text) >= 2:
		await _next()
	else:
		await _wait(clampf(text.length() * 0.07 + 1.2, 2.4, 4.5))


func _cards_in(root: Node) -> Array:
	var out: Array = []
	_collect_cards(root, out)
	return out


static func _collect_cards(n: Node, out: Array) -> void:
	for ch in n.get_children():
		if ch is CanvasItem and not ch.visible:
			continue
		if ch is Control and ch.get_meta("cat_id", "") != "":
			out.append(ch)
		_collect_cards(ch, out)


func _next() -> void:
	_waiting_next = true
	next_btn.visible = true
	say_box.mouse_filter = Control.MOUSE_FILTER_STOP
	await _until(func(): return not _waiting_next)
	_waiting_next = false
	next_btn.visible = false
	say_box.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _sentences(text: String) -> int:
	var re := RegEx.create_from_string("[.!?…]+(\\s|$)")
	return re.search_all(text.strip_edges()).size()


func _until(cond: Callable, timeout := -1.0) -> void:
	var t0 := Time.get_ticks_msec()
	while not skipping and not cond.call():
		if timeout > 0 and (Time.get_ticks_msec() - t0) / 1000.0 > timeout:
			return
		await _frame()


## 벽시계 기준 보간(웹에서 프레임이 느려도 제시간에 끝남). f(k), k = 0→1 (사인 가감속)
func _anim(sec: float, f: Callable) -> void:
	var t0 := Time.get_ticks_msec()
	while true:
		var k := clampf((Time.get_ticks_msec() - t0) / 1000.0 / sec, 0.0, 1.0)
		if skipping:
			k = 1.0
		f.call(0.5 - 0.5 * cos(PI * k))
		if k >= 1.0:
			return
		await _frame()


## 한 프레임 기다림. 「다시 보기」로 장면을 새로 불러오는 중이면(트리 밖) 튜토리얼을 멈춤
func _frame() -> void:
	if not is_inside_tree():
		skipping = true
		return
	await get_tree().process_frame


func _wait(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while not skipping and (Time.get_ticks_msec() - t0) / 1000.0 < sec:
		await _frame()


static func _find(root: Node, pred: Callable) -> Control:
	if root == null:
		return null
	for ch in root.get_children():
		if ch is CanvasItem and not ch.visible:
			continue
		if ch is Control and pred.call(ch):
			return ch
		var r := _find(ch, pred)
		if r != null:
			return r
	return null


func _btn(root: Node, text: String, exact := false) -> Control:
	return _find(root, func(n): return n is Button and not n.disabled and (n.text == text if exact else n.text.contains(text)))


func _tip(root: Node, tip: String) -> Control:
	return _find(root, func(n): return n is Button and n.tooltip_text == tip)


func _card(root: Node, id: String) -> Control:
	return _find(root, func(n): return n.get_meta("cat_id", "") == id)


func _modal_has(text: String) -> bool:
	return ui.modal.visible and _find(ui.modal_body, func(n): return n is Label and n.text.contains(text)) != null


func _modal_open() -> bool:
	return ui.modal.visible


func _cat_point(id: String):
	var p = world.cat_screen_pos(id, 0.9)
	return p if p is Vector2 else null


func _world_point(pos: Vector3):
	if world.camera.is_position_behind(pos):
		return null
	return world.camera.unproject_position(pos)


# ───── 진행 ─────
func _run() -> void:
	await _prologue()
	if skipping: return
	await _name_step()
	if skipping: return
	await _pet_step()
	if skipping: return
	await _first_breed()
	if skipping: return
	await _income_step()
	if skipping: return
	await _grandma_step()
	if skipping: return
	await _neighbor_step()
	if skipping: return
	await _village_step()
	if skipping: return
	_end()


func _end() -> void:
	target = Callable()
	allow = Callable()
	lock = false
	hint_icon = ""
	ui.tutorial_walk_text = false
	say("")
	caption_box.visible = false
	world.cinema = false
	ui.visible = true
	g.tutorial_next = ""
	g.tutorial_skip_challenge = false
	ui.quiet_match_toast = false
	ui._close_care()
	finished.emit()
	queue_free()


func skip() -> void:
	if skipping:
		return
	skipping = true
	lock = false
	ui.tutorial_walk_text = false
	if g.player_name == "":
		g.player_name = "방문객"
		g.save()
	ui.choosing_player_name = false
	ui._close_modal()
	world.player.visible = true
	if world.cinema:
		world.cinema = false
		world.snap_camera()
	world.enabled = true
	_end()


## 0. 프롤로그 · 3컷 약 10초 (화면을 누르면 다음 컷)
func _prologue() -> void:
	ui.visible = false
	world.enabled = false
	# 앞사람이 어디에 두고 갔든, 프로토타입처럼 내 집 앞 시작 자리에서
	var start: Dictionary = world.layout["places"]["player"]
	world.teleport(float(start["x"]), float(start["z"]))
	world.cinema = true
	var cam := world.camera
	var P: Vector3 = world.player.position
	world.snap_camera()
	var game_pose: Transform3D = cam.global_transform
	var to_cam := Vector3(game_pose.origin.x - P.x, 0, game_pose.origin.z - P.z).normalized()
	world.player.rotation.y = atan2(to_cam.x, to_cam.z)
	# ① 첫인사: 무릎 위까지 잡는 니샷, 인물이 화면 가운데(머리가 잘리지 않게 눈높이 근처에서 거의 수평으로)
	cam.global_transform = Transform3D(Basis(), P + to_cam * KNEE_DIST + Vector3(0, KNEE_CAM_H, 0)).looking_at(P + Vector3(0, KNEE_LOOK_H, 0))
	# 로딩이 끝나면 이 화면에서 기다렸다가, 화면을 누르면 시작(현장에서 설명할 시간을 둠)
	for i in 4:
		await _frame()
	_caption("화면을 누르면 시작해요")
	_tap_wait = true
	while _tap_wait and not skipping:
		caption_box.modulate.a = 0.55 + 0.45 * sin(Time.get_ticks_msec() / 300.0)
		if auto:
			_tap_wait = false
		await _frame()
	caption_box.modulate.a = 1.0
	if skipping:
		return
	if world.player.has_method("wave"):
		world.player.wave()
	_caption("안녕! 여기는 냥냥 빌리지예요.")
	await _wait(2.7)
	ui.audio.play("pet")
	await _wait(1.4)
	# ② 마당의 고양이들: 모두 카메라 쪽을 보게 하고 무리 전체를 낮게 잡은 뒤 살짝 다가감
	_caption("이 마을 고양이들은 마음에 드는 마당을 찾아 자유롭게 머문답니다.")
	var cats: Array = []
	for id in g.mine:
		var o = world.cat_objs.get(id)
		if o != null:
			cats.append(o["holder"])
	if not cats.is_empty():
		var mid := Vector3.ZERO
		for h in cats:
			mid += h.global_position
		mid /= cats.size()
		for h in cats:
			h.rotation.y = atan2(cam.global_position.x - h.global_position.x, cam.global_position.z - h.global_position.z)
		# 맵 배치에 따라 고양이가 카메라 쪽으로 튀어나와 있을 수 있으니, 가장 앞 고양이보다 충분히 뒤에서 찍음
		var front := 0.0
		var spread := 0.0
		for h in cats:
			var d: Vector3 = h.global_position - mid
			front = maxf(front, Vector3(d.x, 0, d.z).dot(to_cam))
			spread = maxf(spread, Vector2(d.x, d.z).length())
		var far := maxf(5.4, front + 3.8 + spread * 0.6)
		var near := maxf(4.2, front + 3.0 + spread * 0.4)
		var a := Transform3D(Basis(), mid + to_cam * far + Vector3(0, 4.0, 0)).looking_at(mid + Vector3(0, 0.45, 0))
		var b := Transform3D(Basis(), mid + to_cam * near + Vector3(0, 3.1, 0)).looking_at(mid + Vector3(0, 0.45, 0))
		world.player.visible = false   # 2컷은 고양이만: 플레이어가 앞을 가리지 않게 잠깐 숨김
		cam.global_transform = a
		await _anim(3.6, func(k: float): cam.global_transform = a.interpolate_with(b, k))
		await _wait(0.2)
		world.player.visible = true
	# ③ 새집: 천천히 멀어지며 높아져 실제 게임 구도에서 멈춤
	_caption("비어 있던 작은 집, 오늘부터 여기가 당신의 집이에요.")
	var from := cam.global_transform
	await _anim(3.0, func(k: float): cam.global_transform = from.interpolate_with(game_pose, k))
	await _wait(0.3)
	caption_box.visible = false
	world.cinema = false
	world.snap_camera()
	ui.visible = true


func _caption(text: String) -> void:
	caption.text = keep_all(text)
	caption_box.visible = true
	_place_caption()


## 1. 이름 입력 (화살표는 이름 칸에만. 「마을에 들어가기」는 화살표 없이 둠)
func _name_step() -> void:
	ui.show_player_name_prompt()
	say("")
	allow = func(): return [ui.modal_body]   # 이름 칸·「마을에 들어가기」(화살표 없음)
	target = func():
		var input := _find(ui.modal_body, func(n): return n is LineEdit)
		if input != null and input.text.strip_edges() == "":
			return input
		return null
	await _until(func(): return g.player_name != "")
	target = Callable()
	allow = Callable()
	ui.toast("%s 님, 냥냥 빌리지에 어서 오세요!" % g.player_name, true)
	await _wait(0.6)


## 2. 마당의 첫 고양이 · 쓰다듬기 → 지도
func _pet_step() -> void:
	world.enabled = true
	# 쓰담 1분 쿨다운이 튜토리얼을 막지 않도록: 이 단계 시작 시 쿨다운을 비우고,
	# 버튼 신호 대신 "이 단계 이후 실제로 쓰다듬었는지"로 판정(안내 문구 전에 먼저 눌러도 통과).
	var t0 := g.now()
	for id in g.mine:
		var c = g.cat(id)
		if c != null and c.get("wellbeing") is Dictionary:
			c["wellbeing"].erase("affection")
	var petted := func() -> bool:
		for id in g.mine:
			var li = g.cat(id).get("lastInteraction")
			if li is Dictionary and li.get("action") == "pet" and float(li.get("at", 0)) >= t0:
				return true
		return false
	say("마당에 고양이들이 놀고 있네요. 인사하고 싶은 친구에게 다가가 봐요.")
	var pick: String = white_f if white_f != "" else g.mine[0]
	target = func(): return _cat_point(pick)
	# 마당 고양이는 아무나 눌러도 되고, 열린 고양이 카드도 누를 수 있음
	allow = func():
		var a: Array = [ui.care_card]
		for id in g.mine:
			var pt = _cat_point(id)
			if pt != null: a.append(pt)
		return a
	await _until(func(): return ui.U["care"] != null or petted.call())
	if not petted.call():
		var cid = ui.U["care"]
		say("이 친구 이름은 %s! 살살 쓰다듬어 볼까요?" % g.cat(cid)["name"])
		target = func(): return _btn(ui.care_card, "쓰담")
		await _until(petted)
	await _wait(0.8)
	allow = Callable()
	target = Callable()
	var petted_name := ""
	for id in g.mine:
		var li = g.cat(id).get("lastInteraction")
		if li is Dictionary and li.get("action") == "pet" and float(li.get("at", 0)) >= t0:
			petted_name = g.cat(id)["name"]
	await line("인사가 마음에 들었나 봐요! %s의 기분이 아주 좋아 보여요." % petted_name)
	say("냥냥 빌리지에서는 두 고양이를 짝꿍으로 맺어 주는 교배를 해야 새로운 아기 고양이를 만날 수 있어요.")
	await _next()
	ui._close_care()
	say("교배는 마을의 사랑방에서 할 수 있답니다. 새 친구를 만나러 사랑방에 가 볼까요?")
	await _go_by_map("breed", "사랑방")
	await _until(func(): return ui.U["open"] and ui.U["tab"] == "breed", 1.5)
	if not (ui.U["open"] and ui.U["tab"] == "breed"):
		ui._open_panel("breed")


## 지도 → 장소 → 「이곳으로 이동」 → 도착까지. 걷는 동안은 대사·화살표 없이 이동 막대(「○○로 이동 중」)만
func _go_by_map(zone: String, place: String, label := "") -> void:
	if world.near_zone(zone):
		return
	target = func(): return ui.map_btn
	await _until(func(): return _find(ui.modal_body, func(n): return n is VillageMapView) != null)
	say("지도에서 %s 찾아보세요." % UIKit.josa(place, "을", "를"))
	target = func():
		if ui.U["mapSel"] != zone:
			return _btn(ui.modal_body, label if label != "" else place, true)
		return _btn(ui.modal_body, "이곳으로 이동")
	await _until(func(): return ui.journey_bar.visible or world.near_zone(zone))
	target = Callable()
	say("")
	await _until(func(): return world.near_zone(zone))


## 3. 사랑방 첫 방문 · 아빠(내 고양이) + 엄마(사랑방 손님) → 하트 → 미니게임
func _first_breed() -> void:
	ui._close_care()
	var B: Dictionary = ui.U["breed"]
	var father := black_m if black_m != "" else white_m
	say("먼저 우리 마당에서 아빠가 될 고양이를 골라 주세요.")
	target = func():
		if B["src"] != "mine": return _btn(ui.panel, "내 고양이", true)
		return _card(ui.panel, father)
	allow = func(): return _cards_in(ui.panel) if B["src"] == "mine" else []
	await _until(func(): return B["father"] != null and g.mine.has(B["father"]))
	# 엄마는 늘 커먼 손님 한 마리로 고정 (관람객마다 미니게임 난이도가 같게). 화살표가 가리키는 그 손님만 눌림
	var guest := g.seed_tutorial_guest(g.cat(B["father"]))
	_afford_guest(g.cat(B["father"]), guest)
	ui.render()
	say("오늘 사랑방에는 어떤 손님이 놀러 왔을까요? 엄마가 될 고양이를 골라 주세요.")
	target = func():
		if B["src"] != "shop": return _btn(ui.panel, "사랑방", true)
		return _card(ui.panel, guest) if guest != "" else null
	allow = Callable()
	await _until(func(): return B["mother"] != null and (B["mother"] == guest or (guest == "" and g.source_of(B["mother"]) == "shop")))
	allow = Callable()
	g.tutorial_next = "grade:1"   # 첫 아기는 언커먼
	var before := g.mine.size()
	say("두 고양이 사이의 하트를 눌러 주세요.")
	target = func():
		if _modal_has("선택한 두 고양이로"): return _btn(ui.modal_body, "교배하기", true)
		return _tip(ui.panel, "교배하기")
	await _until(func(): return is_instance_valid(ui.breed_challenge) or g.mine.size() > before)
	target = Callable()
	# 설명을 다 읽을 때까지 미니게임을 멈춰 둠. 내 고양이 카드 옆 「초록 칸」, 상대 카드 옆 「도망」을 차례로 표시
	if is_instance_valid(ui.breed_challenge):
		ui.breed_challenge.sim.pause()
		hint_icon = "both"
		say("내 고양이 등급이 높을수록 초록 칸은 길어지지만, 상대 등급이 높을수록 더 날쌔게 도망가요!")
		await _next()
		hint_icon = ""
		say("")
		if is_instance_valid(ui.breed_challenge):
			ui.breed_challenge._needs_release = true
			ui.breed_challenge.sim.resume()
	var pressed := [false]
	target = func():
		if not is_instance_valid(ui.breed_challenge): return null
		var bc := ui.breed_challenge
		if bc.sim.state == BreedChallengeSim.State.FAILED: return _btn(bc, "다시")
		if bc.sim.state == BreedChallengeSim.State.PLAYING and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): pressed[0] = true
		return null if pressed[0] else bc.paw
	await _until(func(): return g.mine.size() > before)
	var kid: String = g.mine[g.mine.size() - 1]
	await _born("아기 고양이가 태어났어요! 세상에 하나뿐인 이름을 지어 주세요!")
	await _care_step(kid)


## 교배 연출 중에는 아무 말도 하지 않고, 출생 창이 뜨면 다시 안내. 화살표는 버튼 옆에서 가리켜 이름 칸을 가리지 않음
func _born(line: String) -> void:
	target = Callable()
	say("")
	await _until(func(): return ui.modal.visible and _btn(ui.modal_body, "만나기") != null)
	say(line)
	if auto:
		var k = g.cat(g.mine[g.mine.size() - 1])
		print("AUTO born grade=", k["grade"], " ", k.get("catalogId", ""), " special=", k.get("special"), " costume=", k.get("costume"))
	arrow_side = "side"
	target = func(): return _btn(ui.modal_body, "만나기") if ui.modal.visible else null
	allow = func(): return [ui.modal_body]   # 이름 칸에 직접 입력
	await _until(func(): return not ui.modal.visible and not ui.U["busy"])
	target = Callable()
	allow = Callable()
	arrow_side = ""
	say("")


## 4-③ 아기 돌보기 · 출생 창을 닫으면 열리는 돌봄 창에서 네 버튼 중 하나
func _care_step(kid: String) -> void:
	var t0 := g.now()
	await _until(func(): return ui.U["care"] == kid, 1.5)
	if ui.U["care"] != kid:
		ui._open_care(kid)
	var cared := func() -> bool:
		var li = g.cat(kid).get("lastInteraction") if g.cat(kid) != null else null
		return li is Dictionary and float(li.get("at", 0)) >= t0
	say("아기 고양이를 정성껏 돌봐 주세요. 어떻게 돌보느냐에 따라 성격이 달라진답니다.")
	# 아기 돌봄 창은 「밥」 대신 「먹이」라서 둘 다 찾음
	target = func():
		if ui.U["care"] != kid: return null
		var b := _btn(ui.care_card, "먹이", true)
		return b if b != null else _btn(ui.care_card, "밥", true)
	allow = func(): return [ui.care_card]   # 밥·놀이·쓰담·청소 모두 누를 수 있음
	await _until(cared)
	target = Callable()
	allow = Callable()
	await _wait(1.0)
	ui._close_care()


## 4-④ 냥 벌기 · 리드미는 마당 카메라 연출이지만 피드백대로 「내 고양이」 → 상세정보의 수입 줄로 보여 줌
func _income_step() -> void:
	ui._close_care()
	ui._close_panel()
	# 마을의 내 마당으로 카메라를 옮겨, 마당 고양이들과 오른쪽 위 냥 잔액이 오르는 모습을 한 화면에
	var cam := world.camera
	var cats: Array = []
	for id in g.mine:
		var o = world.cat_objs.get(id)
		if o != null:
			cats.append(o["holder"])
	var shot_done := false
	if not cats.is_empty():
		var mid := Vector3.ZERO
		for h in cats:
			mid += h.global_position
		mid /= cats.size()
		world.cinema = true
		world.enabled = false
		var from := cam.global_transform
		var back := (from.origin - world.player.global_position)
		back.y = 0
		back = back.normalized() if back.length() > 0.1 else Vector3(0, 0, 1)
		var shot := Transform3D(Basis(), mid + back * 10.0 + Vector3(0, 6.5, 0)).looking_at(mid + Vector3(0, 0.4, 0))
		await _anim(1.2, func(k: float): cam.global_transform = from.interpolate_with(shot, smoothstep(0.0, 1.0, k)))
		shot_done = true
	await _wait(0.4)
	say("고양이들이 마당에서 지내는 동안 냥이 차곡차곡 쌓여요!")
	look_only = true
	target = func(): return ui.coins_btn
	# 그동안 모인 수입을 한꺼번에 받음(전시 모드 규칙과 같이 한 번에, 초마다 소리 없음)
	var start := int(g.coins)
	g.collect_income()
	var gain := int(g.coins) - start
	g.save()
	if gain > 0:
		ui.audio.play("income")
		ui.fx("🪙", 6)
		await _anim(1.4, func(k: float): ui.coins_btn.text = "%s냥" % ui._comma(start + int(round(gain * k))))
	await _wait(2.2)
	target = Callable()
	look_only = false
	say("")
	if shot_done:
		await _wait(0.4)
		world.cinema = false
		world.snap_camera()
		world.enabled = true


var _sitting := false
func _sit_with_grandma() -> void:
	var act = world.activities
	if _sitting:
		return
	if act == null or act.tea_seat == null:
		ui._show_matchmaker()
		return
	if act.seated == act.tea_seat:
		ui._show_matchmaker()
		return
	_sitting = true
	world.enabled = true
	var seat: Node3D = act.tea_seat
	var front: Vector3 = seat.to_global(Vector3(0, 0, -0.65))
	if world.player_xz().distance_to(Vector2(front.x, front.z)) > 1.2:
		for offset in [Vector3(0, 0, -0.65), Vector3(-0.5, 0, -0.65), Vector3(0.5, 0, -0.65), Vector3(-0.9, 0, -0.85), Vector3(0.9, 0, -0.85)]:
			var p: Vector3 = seat.to_global(offset)
			var free = Navigation.free_point(Vector2(p.x, p.z), world.colliders, WorldView.BOUNDS)
			if free != null and world.set_route(free):
				await _until(func(): return world.player_xz().distance_to(free) < 0.5, 8.0)
				break
	if act.seated == null:
		act._walk_to_tea_seat(seat)   # 의자에 앉은 뒤 상담 창이 저절로 열림
	await _until(func(): return _modal_has("어떤 친구의 짝을 찾아줄까?"), 3.0)
	if not _modal_has("어떤 친구의 짝을 찾아줄까?"):
		ui._show_matchmaker()
	_sitting = false


## 5. 사랑방 할머니 · 원하는 아기 모습으로 짝 추천받기
func _grandma_step() -> void:
	say("이번엔 어떤 모습의 아기를 만나고 싶나요? 사랑방 할머니께 여쭤봐요.")
	if not world.near_zone("breed"):
		await _wait(1.2)
		await _go_by_map("breed", "사랑방")
		say("이번엔 어떤 모습의 아기를 만나고 싶나요? 사랑방 할머니께 여쭤봐요.")
	ui._close_panel()
	# 의자 클릭·E키는 버전마다 달라서, 튜토리얼에서는 이 버튼으로만: 누르면 의자까지 걸어가 실제로 앉고 상담 창이 열림
	var sit := UIKit.button("할머니 앞에 앉기", _sit_with_grandma, "leaf", true)
	say("이번엔 어떤 모습의 아기를 만나고 싶나요? 사랑방 할머니께 여쭤봐요.", "", [sit])
	target = Callable()   # 화살표 없이 버튼만(화살표가 대사를 가림)
	await _until(func(): return _modal_has("어떤 친구의 짝을 찾아줄까?"))
	var own := white_m
	if own == "" or g.cat(own).get("personality") == null:
		for cid in g.mine:
			if g.cat(cid).get("personality") != null and g.cat(cid)["sex"] == "M": own = cid
	target = Callable()
	await talk("새로 이사 왔구나! 어서 오렴. 마침 오늘 놀러 온 친구들이 있는데, 너희 고양이한테도 짝꿍을 소개해 줄까?", "사랑방 할머니")
	say("어떤 아이의 짝을 찾아 줄까?", "사랑방 할머니")
	target = func(): return _card(ui.modal_body, own)
	allow = func(): return _cards_in(ui.modal_body)
	await _until(func(): return ui.match_owned != "")
	allow = Callable()
	var owned_name: String = g.cat(ui.match_owned)["name"]
	goal_key = ""
	for key in ui.match_choices:
		for pair in ui.match_choices[key]:
			if pair["partner"] == tutorial_partner and str(key).begins_with("calico:") and goal_key == "":
				goal_key = key
	if goal_key == "":
		for key in ui.match_choices:
			for pair in ui.match_choices[key]:
				if g.source_of(pair["partner"]).begins_with("npc:") and goal_key == "":
					goal_key = key
					tutorial_partner = pair["partner"]
	say("%s의 아기로는 어떤 친구를 만나고 싶니?" % owned_name, "사랑방 할머니")
	target = func(): return _find(ui.modal_body, func(n): return n.get_meta("match_goal", "") == goal_key)
	await _until(func(): return _btn(ui.modal_body, "이웃집으로 가기") != null)
	say("그렇다면 이 친구는 어떠니? 풍차 옆 집에 사는 아이란다.", "사랑방 할머니")
	target = func():
		var b := _find(ui.modal_body, func(n): return n is Button and n.get_meta("match_partner", "") == tutorial_partner)
		if b == null:
			b = _btn(ui.modal_body, "이웃집으로 가기")
		if b != null:
			ui.modal_scroll.ensure_control_visible(b)
		return b
	ui.quiet_match_toast = true   # 「이웃집에서 신청해 주세요」 알림 대신 할머니가 말함
	await _until(func(): return ui.recommended_cat != "")
	ui.quiet_match_toast = false
	tutorial_partner = ui.recommended_cat
	# 「이웃집으로 가기」를 누르면 바로 걸어가므로, 가는 동안은 자막 없이 이동 막대만. 도착하면 이웃 대사로 다시 시작
	target = Callable()
	say("")


## 6. 이웃 방문 · 추천받은 고양이에게 교배 신청 → 이웃이 바로 수락 → 특별한 아기(레어)
func _neighbor_step() -> void:
	var owner := "npc:" + ui.recommended_owner
	var my_cat := ui.match_owned
	await _until(func(): return world.near_zone(owner))
	await _until(func(): return ui.U["open"] and ui.U["tab"] == "npc", 1.5)
	if not (ui.U["open"] and ui.U["tab"] == "npc"):
		ui.U["npc"] = ui.recommended_owner
		ui._open_panel("npc")
	var neighbor_name := ""
	for n in g.npcs:
		if n["id"] == ui.recommended_owner: neighbor_name = n["name"]
	var partner_name: String = g.cat(tutorial_partner)["name"]
	await talk("안녕! 마을에 새로 이사 왔다고 들었어. 할머니가 우리 %s 소개해 주셨구나!" % UIKit.josa(partner_name, "을", "를"), neighbor_name)
	say("할머니가 소개해 준 친구, %s! 카드를 눌러 주세요." % partner_name)
	target = func(): return _card(ui.panel, tutorial_partner)
	await _until(func(): return ui.U["npcSel"] == tutorial_partner)
	say("")
	target = func(): return _btn(ui.panel_footer, "교배")
	await _until(func(): return ui.U["breed"].get("neighbor", "") != "" and ui.U["tab"] == "breed")
	target = Callable()
	var B: Dictionary = ui.U["breed"]
	B[B["slot"]] = my_cat
	g.tutorial_skip_challenge = true
	# 이웃 교배 아기는 늘 레어: 삼색(레어) 목표면 그 모습으로, 아니면 등급만 레어로 고정
	g.tutorial_next = goal_key if str(goal_key).begins_with("calico:") else "grade:2"
	ui.render()
	var before := g.mine.size()
	await talk("좋아! %s, 멋진 짝꿍을 만났네!" % partner_name, neighbor_name)
	# 이웃이 바로 수락: 첫 교배처럼 하트 → 교배 확인을 직접 누름
	say("두 고양이 사이의 하트를 눌러 주세요.")
	target = func():
		if _modal_has("선택한 두 고양이로"): return _btn(ui.modal_body, "교배하기", true)
		return _tip(ui.panel, "교배하기")
	await _until(func(): return g.mine.size() > before or ui.U["busy"])
	target = Callable()
	say("")
	await _until(func(): return g.mine.size() > before)
	newest = g.mine[g.mine.size() - 1]
	await _born("두 고양이 사이에서 특별한 아기가 태어났어요!")


## 7. 마을 구경 · 유전 도서관 도감 → 광장 게시판 → 자유 플레이
func _village_step() -> void:
	ui._close_care()
	ui._close_panel()
	say("특별한 아기 고양이가 도감에 새로 등록됐어요! 함께 보러 갈까요?")
	await _wait(1.0)
	await _go_by_map("dex", "유전 도서관", "도서관")
	await _until(func(): return ui.U["open"] and ui.U["tab"] == "dex", 1.5)
	if not (ui.U["open"] and ui.U["tab"] == "dex"):
		ui._open_panel("dex")
	var baby_name: String = g.cat(newest)["name"] if newest != "" and g.cat(newest) != null else "아기"
	await talk("유전 도서관에는 지금까지 만난 고양이들이 모두 기록돼요. 방금 태어난 %s도 여기 있네요!" % baby_name)
	await talk("아직 만나지 못한 고양이들은 회색 실루엣으로 기다리고 있어요. 하나씩 채워 가 봐요!")
	ui._close_panel()
	say("이번엔 광장 게시판에 들러 볼까요? 이웃들의 소식과 인기 고양이들이 모두 모여 있어요.")
	await _wait(1.0)
	await _go_by_map("board", "게시판")
	# 게시판 앞에 도착하면 게시판 화면을 바로 엶 (도착 판정이 늦을 때도)
	await _until(func():
		if not is_instance_valid(ui.board_view) and world.near_zone("board") and not ui.journey_bar.visible:
			ui._show_board()
		return is_instance_valid(ui.board_view))
	target = Callable()
	await talk("게시판에서는 인기 고양이 투표가 한창이에요. 마음에 드는 고양이에게 투표해 보세요!")
	say("자랑하고 싶은 고양이가 태어나면 언제든 게시판에 올리러 와 주세요!")
	target = func(): return _find(ui.board_view, func(n): return n.get_meta("board_close", false)) if is_instance_valid(ui.board_view) else null
	await _until(func(): return not is_instance_valid(ui.board_view))
	target = Callable()
	lock = false   # 게시판을 닫으면 모든 조작이 풀림
	say("마음 가는 대로 다니며 당신만의 고양이를 찾아보세요!")
	await _next()
	say("여기는 냥냥 빌리지예요!")
	await _next()


static func _can_uncommon(f: Dictionary, m: Dictionary) -> bool:
	var dist: Dictionary = Genetics.offspring_distribution(f["genome"], m["genome"])
	for id in dist:
		if float(dist[id]) > 0.0 and Genetics.PHENOTYPES[id]["grade"] == Genetics.GRADE_ORDER[1]:
			return true
	return false


## 시작 냥(200)으로 첫 사랑방 교배가 늘 가능하도록: 가장 싼 엄마 후보 교배비 + 미니게임 재도전(반값) 한 번까지 채워 둠
func _afford_guest(father: Dictionary, guest := "") -> void:
	var need := -1
	if guest != "" and g.cat(guest) != null:
		need = g.breed_cost(father, g.cat(guest))   # 정해 둔 커먼 엄마 교배비 기준
	for cid in ([] if need >= 0 else g.shop):
		var c = g.cat(cid)
		if c != null and c["sex"] == "F" and c.get("personality") != null:
			var cost := g.breed_cost(father, c)
			if need < 0 or cost < need:
				need = cost
	need += int(ceil(need / 2.0))
	if need > 0 and g.coins < need:
		g.coins = need
