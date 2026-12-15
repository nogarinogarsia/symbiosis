class_name GameUI
extends Control
## 게임 화면 UI (2026-12 개편 · MEOW VILLAGE 컨셉 시트).
## - 줄인 HUD: 왼쪽 위 로고, 오른쪽 위 냥(누르면 수입 받기)·설정, 왼쪽 아래 [내 고양이][지도] (+ 장소 근처면 장소 버튼)
## - 장소 패널(내 고양이·교배·사랑방·이웃·도감)은 오른쪽(가로) / 아래 시트(세로·모바일)
## - 돌봄 카드, 우리 관리 팝업, 수입 팝업, 확인창, 지도, 설정, 토스트
## - 크기: 컨셉 시트 화면을 기준(가로 900 / 세로 470 논리 px)으로 맞춰 컨셉 대비 약 90% 크기
## 게임 규칙·데이터는 GameState 그대로, 화면만 바뀜

const REF_LANDSCAPE := Vector2(1040, 585)
const REF_PORTRAIT_W := 420.0
const LOGO_PATH := "res://assets/ui/logo.png"
const STICK := 92.0
const KNOB := 38.0

var g: GameState
var world: WorldView
var audio: GameAudio
var dev := false
var U := {"tab": "home", "sel": null, "breed": {"father": null, "mother": null, "slot": "father", "src": "mine"},
	"open": false, "npc": null, "dexPage": 1, "dexGrade": -1, "dexSearch": "", "busy": false, "goalKey": "",
	"homeMode": "list", "detailTab": "look", "shopMode": "buy", "shopSel": null, "sellSel": null, "dexSel": null,
	"care": null, "npcSel": null, "mapSel": null, "settings": "sound"}
var match_owned := ""
var recommended_cat := ""
var recommended_owner := ""
var saved_scrolls := {}
var scroll_view := ""
var scroll_ticket := 0
var scroll_restoring := false
var dex_icon_size := 72
var income_paper: NotebookPaper
var modal_scroll_memory := {}
var modal_scroll_view := ""
var modal_pending_title := ""
var modal_scroll_revision := 0
var modal_scroll_restoring := false
var match_choices := {}
var match_pending_pair := {}   # 사랑방 할머니가 이어 준 내 고양이 + 이웃 고양이: 그 이웃집에 도착하면 교배 창에 둘 다 올림

func _show_matchmaker() -> void:
	if not (world.near_zone("breed") or world.near_zone("matchmaker") or (world.activities and world.activities.seated == world.activities.tea_seat and world.activities.tea_seat != null)):
		_navigate("matchmaker")
		return
	match_owned = ""
	if is_instance_valid(world.matchmaker_grandma): world.matchmaker_grandma.greet()
	var cards := []
	for cat in g.my_cats():
		var id: String = cat["id"]
		cards.append(_card(cat,{"compact":true,"display":80,"padding":8,"show_grade":true,"meta":"" if cat.get("personality") != null else "성장 중","dis":cat.get("personality") == null,"on":func(): _match_choose_owned(id)}))
	modal_width = 520
	_open_modal([_modal_head("leaf","사랑방 할머니"),UIKit.label("어떤 친구의 짝을 찾아줄까?",16,UIKit.INK,true),UIKit.grid_cols(cards,3,10)])

func _match_choose_owned(id: String) -> void:
	if not g.mine.has(id): return
	match_owned = id
	match_choices = Matchmaker.options(g,id)
	var cards := []
	for key in DexCatalogue.keys():
		if not match_choices.has(key): continue
		var goal: String = key
		var sample := DexCatalogue.preview(goal)
		var title: String = CatEngine.costume_name(goal.get_slice(":",1)) if goal.begins_with("costume:") else CatEngine.phenotype_name(sample)
		if goal.begins_with("calico:"): title += " · %d" % (int(goal.get_slice(":",1))+1)
		var best := 0.0
		for pair in match_choices[goal]: best = maxf(best,pair["chance"])
		var style := UIKit.sb("#fff5df",18,1,UIKit.LINE,Vector4(8,8,8,10))
		var tile := ClickCard.new().setup(style,style)
		tile.set_meta("match_goal",goal)
		tile.resized.connect(func(): tile.custom_minimum_size.y = roundf(tile.size.x))
		var portrait := _portrait(sample,80,not goal.begins_with("costume:"))
		var content := UIKit.vbox([portrait,UIKit.center_label(title,12,UIKit.INK,true),UIKit.center_label("최대 "+Matchmaker.percent(best),11,UIKit.GREEN_INK)],5)
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.alignment = BoxContainer.ALIGNMENT_CENTER
		tile.add_child(content)
		tile.pressed.connect(func(): _match_show_pairs(goal))
		cards.append(tile)
	var items := [_modal_head("leaf","원하는 고양이"),UIKit.label("%s의 아기로 어떤 친구를 만나고 싶니?" % g.cat(id)["name"],14,UIKit.INK,true),UIKit.hint("현재 사랑방과 이웃 고양이에게서 태어날 수 있는 친구들이란다. 확률은 아기 한 마리 기준이야.")]
	if cards.is_empty(): items.append(UIKit.label("지금은 맞는 짝이 없구나. 사랑방의 새 친구를 기다려 보렴.",13,UIKit.INK2))
	else: items.append(UIKit.grid_cols(cards,3,10))
	items.append(UIKit.button("내 고양이 다시 고르기",_show_matchmaker,"pale",true))
	modal_width = 520
	_open_modal(items)

func _match_show_pairs(goal: String) -> void:
	if not match_choices.has(goal): return
	var pairs: Array = match_choices[goal].duplicate()
	pairs.sort_custom(func(a,b): return a["chance"]>b["chance"])
	var items := [_modal_head("leaf","이 친구와 만나 보렴"),UIKit.hint("가능한 유전 결과를 계산한 확률이야. 원하는 모습이 반드시 태어나는 건 아니란다.")]
	for pair in pairs:
		var id: String = pair["partner"]
		var cat = g.cat(id)
		var identity := UIKit.vbox([UIKit.cat_tags(cat, 11, 7, false),UIKit.label(_src_label(cat),11,UIKit.INK2)],4)
		identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var summary := UIKit.hbox([_portrait(cat,58,true),identity,UIKit.label(Matchmaker.percent(pair["chance"]),14,UIKit.GREEN_INK,true,false)],10)
		var partner: String = id
		var action := UIKit.button("이웃집으로 가기" if g.source_of(id).begins_with("npc:") else "이 짝 선택",func(): _match_choose_pair(partner),"leaf",true)
		action.set_meta("match_partner",id)
		var own: Dictionary = g.cat(match_owned)
		var reason := CatEngine.can_breed(own if own["sex"] == "M" else cat,own if own["sex"] == "F" else cat,g.now())
		var content: Array = [summary]
		if reason != "": content.append(UIKit.label(reason,11,UIKit.INK2))
		content.append(action)
		items.append(UIKit.box(content,UIKit.PANEL_2,UIKit.LINE,16,1,10))
	items.append(UIKit.button("다른 모습 고르기",func(): _match_choose_owned(match_owned),"pale",true))
	modal_width = 500
	_open_modal(items)

func _match_choose_pair(id: String) -> void:
	var source := g.source_of(id)
	if not g.mine.has(match_owned) or source == "": return
	_close_modal()
	if source.begins_with("npc:"):
		recommended_cat = id
		recommended_owner = source.substr(4)
		U["npcSel"] = id
		match_pending_pair = {"own": match_owned, "partner": id, "owner": source.substr(4)}
		_navigate(source)
		if not quiet_match_toast: toast("%s와 %s의 교배는 이웃집에서 신청해 주세요" % [g.cat(match_owned)["name"],g.cat(id)["name"]])
	else:
		recommended_cat = ""
		recommended_owner = ""
		var own: Dictionary = g.cat(match_owned)
		U["breed"]["neighbor"] = ""
		U["breed"]["father"] = match_owned if own["sex"] == "M" else id
		U["breed"]["mother"] = match_owned if own["sex"] == "F" else id
		U["breed"]["src"] = "shop"
		_open_panel("breed")

# 노드
var hud: Control
var logo: Control
var coins_btn: Button
var settings_btn: Button
var cat_btn: Button
var quiet_match_toast := false   # 전시 튜토리얼이 할머니 대사로 대신 안내할 때
var tutorial_walk_text := false  # 전시 튜토리얼 중 이동 막대 문구
var map_btn: Button
var place_btn: Button
var seat_btn: Button   # 컴퓨터: 의자 앉기·일어나기는 F (장소 열기 E와 따로)
var place_stamp: VBoxContainer
var place_num: Label
var place_name: Label
var panel: PanelContainer
var panel_head: VBoxContainer
var panel_banner: Control
var panel_close: Button
var panel_rings: NotebookRings
var panel_paper: NotebookPaper
var home_summary: PanelContainer
var summary_paper: NotebookPaper
var cat_showcase: TextureRect
var live_showcase: LiveShowcase
var reference_view: ReferenceCollection
var home_layout := "notebook"
var cat_ground: CatGroundShadow
var preview_backdrop: ColorRect
var modal_banner: Control
var modal_close: Button
var modal_has_close := true
var choosing_player_name := false
var breed_challenge: BreedChallengeView
var modal_banner_set := false
var showcase := false   # 결과 화면(어두운 막 + 흰 글자)
var modal_dim: ColorRect
var modal_paper: NotebookPaper
var modal_band: WaveBand
var panel_scroll: ScrollContainer
var panel_body: VBoxContainer
var panel_footer: VBoxContainer
var board_view: VillageBoard
var care_card: PanelContainer
var pop: PanelContainer         # 수입·우리 관리 작은 팝업
var pop_kind := ""
var modal: Control
var modal_dialog: PanelContainer
var modal_scroll: ScrollContainer
var modal_body: VBoxContainer
var modal_width := 340.0
var toasts: VBoxContainer
var fx_layer: Control
var journey_bar: PanelContainer
var journey_label: Label
var watching_pill: PanelContainer
var watching_label: Label
var watching_back: Button
var watching_id = null
var pen_button: Button
var pen_anchor := {"x": 0.0, "y": 0.0, "visible": false}
var save_bar: PanelContainer
var guide: PanelContainer
var stick: Control
var stick_knob: Panel
var breed_overlay: Control
var breed_stage: BreedStage
var lab_layer: Control
var click_layer: Control   # 모든 창 위: 클릭 반짝임
var dev_row: HBoxContainer

var countdowns: Array = []       # {label, until, prefix, suffix}
var cooldown_buttons: Array = []  # {button, until}
var activity_labels: Array = []   # {label, id}
var litter_label: Label
var pending_confirm: Callable
var dex_timer: Timer
var stick_touch := -1
var narrow := false      # 세로(모바일) 배치
var mobile_forced := false


func setup(game: GameState, w: WorldView, a: GameAudio, development: bool) -> void:
	g = game
	world = w
	audio = a
	dev = development


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UIKit.base_theme()
	if OS.has_feature("web"):
		mobile_forced = str(JavaScriptBridge.eval("(window.NYANG_MOBILE ? '1' : '') + (location.search.indexOf('mobile=1') >= 0 ? '1' : '')", true)) != ""
	mobile_forced = mobile_forced or "--mobile" in OS.get_cmdline_user_args()
	_build_layout()
	audio.set_volumes(Preferences.load_audio(g.storage))
	world.movement_lock = blocks_movement
	world.hooks = {
		"on_pen_anchor": _on_pen_anchor,
		"on_zone": func(id, _clicked): _handle_zone(id),
		"on_activity": func(_data): _update_location_menus(),
		"on_matchmaker_seated": func(): _show_matchmaker(),
		"on_sound": func(effect): audio.play(effect),
		"on_location": func(_z): _update_location_menus(),
		"on_journey": func(id):
			journey_bar.visible = id != null
			journey_label.text = (UIKit.josa(_place_short(id), "으로", "로") + (" 걸어가고 있어요." if tutorial_walk_text else " 이동 중")) if id != null else " "
			_layout_bars(),
		"on_cat": _on_world_cat,
		"on_cat_hold": _cat_hold_fx,
		"on_arrive": func(_id):
			audio.play("arrive")
			# 도착: 집사 머리 위로 금색 선이 크게 퍼지고 발자국이 톡
			var sp: Vector2 = world.player_screen_pos(2.4)
			FxBurst.spawn(fx_layer, sp, {"stars": 8, "spread": 44, "star_size": 15, "life": 0.8, "icon": UIKit.icon_tex("pin_paw"), "icon_size": 30, "rise": 18}),
		"on_focus": func(id):
			watching_id = id
			watching_pill.visible = id != null
			watching_back.visible = id != null
			watching_label.text = "%s 관찰 중" % g.cat(id)["name"] if id != null else ""
			_refresh_hud(),
		"on_clean": func(id):
			var r := g.care_daily(id, "clean")
			if r["ok"]:
				audio.play("clean")
				fx("🧹")
				toast("깨끗해졌어요", true)
				render()
			else:
				toast(r["msg"]),
	}
	world.setup_npcs(g.npcs)
	world.check_zones()
	if U["sel"] == null or g.cat(U["sel"]) == null:
		U["sel"] = g.mine[0] if not g.mine.is_empty() else null
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.autostart = true
	timer.timeout.connect(_every_second)
	add_child(timer)
	dex_timer = Timer.new()
	dex_timer.one_shot = true
	dex_timer.wait_time = 0.18
	dex_timer.timeout.connect(func(): if U["open"] and U["tab"] == "dex": render())
	add_child(dex_timer)
	get_viewport().size_changed.connect(_on_resize)
	get_window().size_changed.connect(_apply_scale)
	_apply_scale()
	_on_resize()
	render()
	_show_capacity_notice()


## 창 크기에 맞춰 UI 배율을 정함: 가로 화면은 논리 900×506, 세로 화면은 논리 너비 470
## 상세보기 큰 고양이: 누른 채 좌우로 끌면 돌려 볼 수 있음
func _on_showcase_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		live_showcase.spin(e.relative.x)
		cat_showcase.accept_event()


func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		# 튜토리얼 중에는 튜토리얼이 같은 반짝임을 맨 위에 그림 (막힌 곳을 눌러도 나오게, 두 번 겹치지 않게)
		if is_instance_valid(tutorial): return
		# 창(게시판 등)이 나중에 추가돼도 반짝임이 항상 맨 위에 보이게
		click_layer.move_to_front()
		var on_ui := get_viewport().gui_get_hovered_control() != null
		# UI를 누를 때도 목적지 클릭처럼 흰색·금색 고리 + 별 (맵 클릭은 바닥 고리가 따로 있음)
		FxBurst.spawn(click_layer, e.position, {"stars": 5 if on_ui else 4, "spread": 22 if on_ui else 16, "star_size": 10 if on_ui else 9, "life": 0.5 if on_ui else 0.4, "rings": 26.0 if on_ui else 0.0})


## 돌봄 이펙트: 고양이 머리 위에서 하트가 톡 튀어 오르고 분홍·금색 선이 퍼짐 (컨셉 09)
func _care_fx(id: String, action: String) -> void:
	var sp = world.cat_screen_pos(id, 1.5)
	if sp == null:
		sp = get_viewport_rect().size / 2
	var icon_name := "heart_pink"
	FxBurst.spawn(fx_layer, sp, {"stars": 5, "spread": 34, "star_size": 13, "life": 0.95, "icon": UIKit.icon_tex(icon_name), "icon_size": 28, "rise": 34})


## 고양이 들기 이펙트 (돌봄·클릭과 같은 스티커 스타일)
## lift: 고양이 위로 하트가 톡 / carry: 들고 있는 동안 커서 주변에 작은 별이 반짝 / drop: 내려놓은 자리에 별이 퍼짐
func _cat_hold_fx(phase: String, id: String) -> void:
	var sp = world.cat_screen_pos(id, 1.5 if phase == "lift" else 0.6)
	if sp == null: return
	match phase:
		"lift":
			FxBurst.spawn(fx_layer, sp, {"stars": 5, "spread": 30, "star_size": 12, "life": 0.7, "icon": UIKit.icon_tex("heart_pink"), "icon_size": 24, "rise": 26})
		"carry":
			var at: Vector2 = get_viewport().get_mouse_position()
			FxBurst.spawn(fx_layer, at + Vector2(randf_range(-14, 14), randf_range(-10, 6)), {"stars": 3, "spread": 18, "star_size": 9, "life": 0.45})
		"drop":
			FxBurst.spawn(fx_layer, sp, {"stars": 6, "spread": 32, "star_size": 12, "life": 0.6})


func _apply_scale() -> void:
	var win := get_window()
	var phys := Vector2(win.size)
	if phys.x <= 0 or phys.y <= 0:
		return
	var portrait := phys.y > phys.x * 1.05 or (mobile_forced and phys.y >= phys.x * 0.9)
	var f: float
	if portrait:
		f = maxf(1.0,phys.x / REF_PORTRAIT_W)
	else:
		f = minf(phys.x / REF_LANDSCAPE.x, phys.y / REF_LANDSCAPE.y)
	f = clampf(f, 0.6, 5.0)*UIKit.UI_SCALE
	if absf(win.content_scale_factor - f) > 0.005:
		win.content_scale_factor = f


# ───────────────────────── 레이아웃 ─────────────────────────
func _hud_square(icon: String, cb: Callable, tip := "") -> Button:
	var b := Button.new()
	b.tooltip_text = tip
	var name: String = icon if UIKit.icon_tex(icon) != null else UIKit.split_icon(icon)[0]
	var st := UIKit.lip_style(UIKit.CREAM, "#dcc39c", 12, 3, UIKit.OUTLINE, Vector4(7, 7, 7, 7), 3)
	var hv := UIKit.lip_style("#fffdf5", "#dcc39c", 12, 3, UIKit.OUTLINE, Vector4(7, 7, 7, 7), 3)
	var pr := UIKit.lip_style("#f6ead2", "#dcc39c", 12, 3, UIKit.OUTLINE, Vector4(7, 8, 7, 6), 1)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", pr)
	b.add_theme_stylebox_override("focus", UIKit.sb(Color(0, 0, 0, 0), 12, 2, UIKit.GOLD))
	if name != "":
		b.icon = UIKit.icon_tex(name)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
			b.add_theme_color_override(k, Color(UIKit.INK))
	else:
		b.text = icon
	b.custom_minimum_size = Vector2(40, 40)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(cb)
	return b


func _hud_pill_button(text: String, cb: Callable, variant := "cream", key := "") -> Button:
	var b := Button.new()
	var parts := UIKit.split_icon(text)
	b.text = parts[1]
	var big := variant == "prompt"
	var pad := Vector4(12, 5, 14, 5) if not big else Vector4(14, 7, 15, 7)
	var st := UIKit.hud_style(99, pad)
	var hv := UIKit.hud_style(99, pad)
	hv.bg_color = Color(UIKit.YELLOW_BG)
	var pr := hv.duplicate()
	pr.shadow_offset = Vector2(0, 1)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", pr)
	b.add_theme_stylebox_override("focus", UIKit.sb(Color(0, 0, 0, 0), 99, 2, UIKit.GOLD, pad))
	b.add_theme_font_override("font", Fonts.title())
	b.add_theme_font_size_override("font_size", 14 if big else 12)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, Color(UIKit.INK))
	if parts[0] != "":
		b.icon = UIKit.icon_tex(parts[0])
		b.add_theme_constant_override("icon_max_width", 17 if big else 15)
		b.add_theme_constant_override("h_separation", 6)
		if parts[0] != "coin":
			for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
				b.add_theme_color_override(k, Color(UIKit.GREEN_INK))
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(cb)
	if key != "" and (big or not (mobile_forced or DisplayServer.is_touchscreen_available())):
		_add_key_hint(b, key, big)
	return b


func _add_key_hint(b: Button, key: String, left := false) -> void:
	var box := UIKit.key_badge(key)
	b.add_child(box)
	for k in ["normal", "hover", "pressed", "focus"]:
		var st: StyleBox = b.get_theme_stylebox(k)
		if st:
			st = st.duplicate()
			if left:
				st.content_margin_left += 23
			else:
				st.content_margin_right += 20
			b.add_theme_stylebox_override(k, st)
	var place := func():
		var bs := box.get_combined_minimum_size()
		box.size = bs
		box.position = Vector2(12 if left else b.size.x - bs.x - 9, (b.size.y - bs.y) / 2)
	b.resized.connect(place)
	place.call()


func handle_shortcut(e: InputEventKey) -> bool:
	if is_instance_valid(breed_challenge): return true
	if is_instance_valid(board_view): return true
	if not e.pressed or e.echo or U["busy"] or lab_layer.visible:
		return false
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return false
	match e.keycode:
		KEY_QUOTELEFT:
			_toggle_dev_panel()
			return true
		KEY_C:
			if not modal.visible:
				_goto_tab("home")
				return true
		KEY_M:
			if modal.visible:
				_close_modal()
			else:
				_act("mapguide")
			return true
		KEY_E:
			if not modal.visible and place_btn.visible:
				_open_place()
				return true
		KEY_F:
			if not narrow and not modal.visible and seat_btn.visible:
				_seat_action()
				return true
	return false


# ───── 개발자 패널 (` 키) ─────
var dev_panel: PanelContainer

func _toggle_dev_panel() -> void:
	if is_instance_valid(dev_panel):
		dev_panel.queue_free()
		dev_panel = null
		return
	dev_panel = PanelContainer.new()
	dev_panel.add_theme_stylebox_override("panel", UIKit.panel_style(16, Vector4(14, 12, 14, 14)))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.add_child(UIKit.label("DEV", 14, UIKit.INK, true, false))
	# 게임 모드(시간당 경제) / 전시 모드(과제전 숫자). 누르면 그 모드 저장으로 다시 시작
	col.add_child(UIKit.label("모드 · 지금 %s" % ("전시 모드" if Params.exhibition else "게임 모드"), 11, UIKit.INK2, true, false))
	col.add_child(UIKit.pair(UIKit.button("게임 모드", _dev_mode.bind("game"), "pale" if Params.exhibition else "leaf", true),
		UIKit.button("전시 모드", _dev_mode.bind("exhibition"), "leaf" if Params.exhibition else "pale", true)))
	col.add_child(UIKit.button("교배 리셋", _dev_action.bind("breed"), "leaf", true))
	col.add_child(UIKit.button("돈 99999", _dev_action.bind("coins"), "leaf", true))
	col.add_child(UIKit.button("돈 없애기", _dev_action.bind("nocoins"), "leaf", true))
	col.add_child(UIKit.button("모두 성체로", _dev_action.bind("grow"), "leaf", true))
	col.add_child(UIKit.button("우리 +5", _dev_action.bind("pen"), "leaf", true))
	if GameState.arcade:
		col.add_child(UIKit.label("전시 순위 · %d마리" % g.load_hall().size(), 11, UIKit.INK2, true, false))
		col.add_child(UIKit.pair(UIKit.button("순위 백업", _dev_action.bind("hall_backup"), "leaf", true),
			UIKit.button("순위 초기화", _dev_action.bind("hall_clear"), "peach", true)))
		col.add_child(UIKit.button("방명록 초기화 · %d개" % g.guestbook_entries().size(), _dev_action.bind("guestbook_clear"), "peach", true))
	dev_panel.add_child(col)
	add_child(dev_panel)
	dev_panel.reset_size()
	dev_panel.position = Vector2(16, (size.y - dev_panel.size.y) / 2)


func _dev_mode(mode: String) -> void:
	if (mode == "exhibition") == Params.exhibition: return
	Params.save_mode_pref(mode)
	g.save()
	get_tree().reload_current_scene()


func _dev_action(kind: String) -> void:
	match kind:
		"breed": g.dev_reset_breeding()
		"coins": g.dev_set_coins(99999)
		"nocoins": g.dev_set_coins(0)
		"pen": g.dev_add_pen(5)
		"hall_backup":
			var path := g.hall_backup()
			toast(("순위를 백업했어요 · " + path) if path != "" else "백업할 순위가 없어요", path != "")
		"guestbook_clear":
			g.guestbook_clear()
			toast("방명록을 비웠어요", true)
			if is_instance_valid(dev_panel): _toggle_dev_panel(); _toggle_dev_panel()
		"hall_clear":
			g.hall_clear()
			toast("전시 순위를 비웠어요", true)
			if is_instance_valid(dev_panel): _toggle_dev_panel(); _toggle_dev_panel()
		"grow":
			for c in g.dev_grow_all():
				toast("%s의 성격은 \"%s\"!" % [c["name"], Personality.PERSONALITIES[c["personality"]]["name"]], true)
	render()


static func make_logo(height: float) -> Control:
	if ResourceLoader.exists(LOGO_PATH):
		var t := TextureRect.new()
		t.texture = load(LOGO_PATH)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		var asp: float = float(t.texture.get_width()) / maxf(1.0, float(t.texture.get_height()))
		t.custom_minimum_size = Vector2(height * asp, height)
		t.size = t.custom_minimum_size
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return t
	var l := UIKit.label("MEOW\nVILLAGE", int(height * 0.38), "#f3b73c", true, false)
	l.add_theme_color_override("font_outline_color", Color("#6b4a2a"))
	l.add_theme_constant_override("outline_size", 4)
	return l


func _build_layout() -> void:
	preview_backdrop = ColorRect.new()
	preview_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var backdrop_mat := ShaderMaterial.new()
	backdrop_mat.shader = preload("res://shaders/preview_backdrop.gdshader")
	preview_backdrop.material = backdrop_mat
	preview_backdrop.visible = false
	add_child(preview_backdrop)
	hud = Control.new()
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)
	logo = make_logo(44)
	hud.add_child(logo)
	coins_btn = _hud_pill_button("🪙 0냥", func(): _toggle_pop("income"))
	coins_btn.focus_mode = Control.FOCUS_NONE
	coins_btn.add_theme_font_size_override("font_size", 13)
	coins_btn.tooltip_text = "내 고양이가 벌어온 냥"   # 마우스를 올렸을 때만 보임 (모바일은 툴팁 없음)
	coins_btn.icon = UIKit.icon_tex("coin")
	coins_btn.add_theme_constant_override("icon_max_width", 18)
	coins_btn.add_theme_constant_override("h_separation", 6)
	hud.add_child(coins_btn)
	settings_btn = UIKit.icon_button("gear", _show_settings, 30, UIKit.PANEL, UIKit.INK)
	var gst := UIKit.hud_style(99, Vector4(7, 7, 7, 7))
	settings_btn.add_theme_stylebox_override("normal", gst)
	var ghv := gst.duplicate()
	ghv.bg_color = Color(UIKit.YELLOW_BG)
	settings_btn.add_theme_stylebox_override("hover", ghv)
	settings_btn.add_theme_stylebox_override("pressed", ghv)
	settings_btn.tooltip_text = "설정"
	hud.add_child(settings_btn)
	cat_btn = _hud_square("cat", func(): if not U["busy"] and not modal.visible: _goto_tab("home"), "내 고양이 · C")
	hud.add_child(cat_btn)
	map_btn = _hud_square("map", func(): _act("mapguide"), "지도 · M")
	hud.add_child(map_btn)
	place_btn = _hud_pill_button("", func(): _open_place(), "prompt", "E")
	place_btn.custom_minimum_size = Vector2(0, 36)
	place_btn.add_theme_constant_override("icon_max_width", 17)
	place_btn.add_theme_constant_override("h_separation", 6)
	for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		place_btn.add_theme_color_override(k, Color(UIKit.GREEN_INK))
	place_btn.visible = false
	hud.add_child(place_btn)
	seat_btn = _hud_pill_button("", func(): _seat_action(), "prompt", "F")
	seat_btn.custom_minimum_size = Vector2(0, 36)
	seat_btn.visible = false
	hud.add_child(seat_btn)
	place_stamp = VBoxContainer.new()
	place_stamp.add_theme_constant_override("separation", -4)
	place_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place_num = UIKit.label("01", 24, "#f6a43b", true, false)
	place_name = UIKit.label("", 12, "#ffffff", true, false)
	for l in [place_num, place_name]:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.4))
		l.add_theme_constant_override("shadow_offset_y", 2)
		l.add_theme_constant_override("shadow_outline_size", 3)
		place_stamp.add_child(l)
	place_stamp.visible = false
	hud.add_child(place_stamp)
	if dev:
		dev_row = HBoxContainer.new()
		dev_row.modulate.a = 0.75
		for d in [["+1시간", func(): _dev("1h")], ["+1일", func(): _dev("1d")]]:
			dev_row.add_child(UIKit.button(d[0], d[1], "gray", true))
		hud.add_child(dev_row)

	# 월드 위 우리 관리 표지 (문 옆)
	pen_button = Button.new()
	var pst := UIKit.hud_style(99, Vector4(10, 3, 12, 3))
	var phv := UIKit.hud_style(99, Vector4(10, 3, 12, 3))
	phv.bg_color = Color(UIKit.YELLOW_BG)
	pen_button.add_theme_stylebox_override("normal", pst)
	pen_button.add_theme_stylebox_override("hover", phv)
	pen_button.add_theme_stylebox_override("pressed", phv)
	pen_button.add_theme_stylebox_override("focus", pst)
	pen_button.add_theme_font_override("font", Fonts.title())
	pen_button.add_theme_font_size_override("font_size", 12)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		pen_button.add_theme_color_override(k, Color(UIKit.INK))
	pen_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 이름 앞 나뭇잎: 글자와 위아래 가운데 맞춤
	pen_button.icon = UIKit.icon_tex("leaf_fill")   # 속이 채워진 초록 나뭇잎
	pen_button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	pen_button.add_theme_constant_override("icon_max_width", 13)
	pen_button.add_theme_constant_override("h_separation", 4)
	for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		pen_button.add_theme_color_override(k, Color.WHITE)
	pen_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pen_button.pressed.connect(func(): _toggle_pop("pen"))
	pen_button.visible = false
	add_child(pen_button)

	# 장소 패널
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(30, Vector4(32, 64, 28, 24)))
	panel.visible = false
	add_child(panel)
	panel_banner = Control.new()
	panel_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel_banner)
	panel_paper = NotebookPaper.new()
	panel_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel_paper)
	move_child(panel_paper, panel.get_index())
	summary_paper = NotebookPaper.new()
	summary_paper.kind = "card"
	summary_paper.visible = false
	add_child(summary_paper)
	home_summary = PanelContainer.new()
	home_summary.add_theme_stylebox_override("panel", UIKit.sb(Color.TRANSPARENT, 0, 0, "#ffffff", Vector4(20, 15, 20, 15)))
	home_summary.visible = false
	add_child(home_summary)
	cat_ground = CatGroundShadow.new()
	cat_ground.visible = false
	add_child(cat_ground)
	cat_showcase = TextureRect.new()
	cat_showcase.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cat_showcase.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cat_showcase.mouse_filter = Control.MOUSE_FILTER_STOP
	cat_showcase.mouse_default_cursor_shape = Control.CURSOR_DRAG
	cat_showcase.gui_input.connect(_on_showcase_input)
	cat_showcase.visible = false
	add_child(cat_showcase)
	live_showcase = LiveShowcase.new()
	add_child(live_showcase)
	reference_view = ReferenceCollection.new()
	reference_view.visible = false
	reference_view.action.connect(_reference_action)
	add_child(reference_view)
	panel_close = UIKit.icon_button("close", _close_panel, 34, "#fff3d5", UIKit.INK)
	add_child(panel_close)
	panel_rings = NotebookRings.new()
	panel_rings.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel_rings)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 16)
	panel.add_child(pv)
	panel_head = VBoxContainer.new()
	panel_head.add_theme_constant_override("separation", 12)
	pv.add_child(panel_head)
	panel_scroll = ScrollContainer.new()
	panel_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv.add_child(panel_scroll)
	panel_body = VBoxContainer.new()
	panel_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_body.add_theme_constant_override("separation", 10)
	panel_scroll.add_child(panel_body)
	panel_footer = VBoxContainer.new()
	panel_footer.add_theme_constant_override("separation", 6)
	panel_footer.visible = false
	pv.add_child(panel_footer)

	# 돌봄 카드 · 작은 팝업
	care_card = PanelContainer.new()
	care_card.add_theme_stylebox_override("panel", UIKit.panel_style(18, Vector4(10, 9, 10, 10)))
	care_card.visible = false
	add_child(care_card)
	pop = PanelContainer.new()
	pop.add_theme_stylebox_override("panel", UIKit.panel_style(16, Vector4(12, 10, 12, 10)))
	pop.visible = false
	add_child(pop)
	income_paper = NotebookPaper.new()
	income_paper.kind = "card"
	income_paper.visible = false
	add_child(income_paper)
	move_child(income_paper,pop.get_index())
	pop.visibility_changed.connect(func(): income_paper.visible = pop.visible and pop_kind=="income")

	# 관찰 중 · 이동 중
	watching_pill = PanelContainer.new()
	watching_pill.add_theme_stylebox_override("panel", UIKit.dark_style(99, Vector4(12, 4, 16, 4)))
	watching_label = UIKit.label("", 13, UIKit.INK, true, false)
	watching_label.add_theme_font_size_override("font_size", 13)
	watching_pill.add_child(UIKit.hbox([watching_label], 6))
	watching_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	watching_pill.visible = false
	add_child(watching_pill)
	watching_back = _hud_pill_button("←  돌아가기", func(): world.stop_watching())
	watching_back.custom_minimum_size = Vector2(0, 34)
	watching_back.visible = false
	add_child(watching_back)
	journey_bar = PanelContainer.new()
	journey_bar.add_theme_stylebox_override("panel", UIKit.dark_style(99, Vector4(16, 4, 5, 4)))
	journey_label = UIKit.label("", 13, UIKit.INK, true, false)
	var jx := UIKit.icon_button("close", func(): world.cancel_journey(), 24, UIKit.ROW, UIKit.INK)
	journey_bar.add_child(UIKit.hbox([journey_label, jx], 8))
	journey_bar.visible = false
	add_child(journey_bar)

	# 저장 실패 안내
	save_bar = PanelContainer.new()
	save_bar.add_theme_stylebox_override("panel", UIKit.panel_style(99, Vector4(14, 5, 6, 5)))
	save_bar.add_child(UIKit.hbox([UIKit.label("⚠  저장하지 못했어요", 12, UIKit.INK, true, false),
		UIKit.button("백업 저장", _backup, "leaf", true), UIKit.button("다시 저장", func(): g.save(); render(), "gray", true)], 8))
	save_bar.visible = false
	add_child(save_bar)

	# 첫 안내 말풍선
	guide = PanelContainer.new()
	guide.add_theme_stylebox_override("panel", UIKit.dark_style(99, Vector4(14, 5, 6, 5)))
	var gx := UIKit.icon_button("close", func(): guide.visible = false; _mark_guide_seen(), 20, Color(0, 0, 0, 0), UIKit.INK2)
	var touch := mobile_forced or DisplayServer.is_touchscreen_available()
	guide.add_child(UIKit.hbox([UIKit.label("고양이를 눌러 만나보세요 · " + ("조이스틱·터치로 이동" if touch else "WASD·클릭으로 이동"), 12, UIKit.INK, true, false), gx], 6))
	guide.visible = false
	add_child(guide)

	# 효과·토스트
	fx_layer = Control.new()
	fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fx_layer)
	toasts = VBoxContainer.new()
	toasts.alignment = BoxContainer.ALIGNMENT_END
	toasts.add_theme_constant_override("separation", 6)
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toasts)

	# 터치 조이스틱 (모바일)
	stick = Panel.new()
	stick.custom_minimum_size = Vector2(STICK, STICK)
	stick.size = Vector2(STICK, STICK)
	stick.add_theme_stylebox_override("panel", UIKit.sb(Color(1, 1, 1, 0.35), int(STICK / 2), 2, Color(1, 1, 1, 0.7)))
	stick_knob = Panel.new()
	stick_knob.size = Vector2(KNOB, KNOB)
	stick_knob.position = Vector2((STICK - KNOB) / 2, (STICK - KNOB) / 2)
	stick_knob.add_theme_stylebox_override("panel", UIKit.sb(Color("#ffffffee"), int(KNOB / 2), 1, "#e8dcc4", Vector4(0, 0, 0, 0), 2))
	stick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stick.add_child(stick_knob)
	stick.gui_input.connect(_on_stick_input)
	add_child(stick)

	# 교배 연출
	breed_overlay = Control.new()
	breed_overlay.visible = false
	var grad_tex := GradientTexture2D.new()
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.62, 0.6201, 1.0])
	grad.colors = PackedColorArray([Color("#eef7e6"), Color("#fff8e8"), Color("#ead9b8"), Color("#ead9b8")])
	grad_tex.gradient = grad
	grad_tex.fill_from = Vector2(0, 0)
	grad_tex.fill_to = Vector2(0, 1)
	var bg := TextureRect.new()
	bg.texture = grad_tex
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	breed_overlay.add_child(bg)
	var breed_video := VideoStreamPlayer.new()
	breed_video.stream = load("res://assets/video/breeding_bg.ogv")
	breed_video.expand = true
	breed_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	breed_overlay.add_child(breed_video)
	var svc := SubViewportContainer.new()
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	svc.stretch = true
	breed_stage = BreedStage.new()
	breed_stage.video = breed_video
	breed_stage.cue.connect(func(name: String): audio.play(name))
	svc.add_child(breed_stage)
	breed_overlay.add_child(svc)
	var skip := _hud_pill_button("⏩  건너뛰기", func(): breed_stage.clear())
	skip.custom_minimum_size = Vector2(0, 34)
	breed_overlay.add_child(skip)
	breed_overlay.resized.connect(func():
		var k := maxf(breed_overlay.size.x / BreedStage.VIDEO_SIZE.x, breed_overlay.size.y / BreedStage.VIDEO_SIZE.y)
		breed_video.size = BreedStage.VIDEO_SIZE * k
		breed_video.position = (breed_overlay.size - breed_video.size) / 2.0
		skip.position = breed_overlay.size - skip.get_combined_minimum_size() - Vector2(16, 16))
	add_child(breed_overlay)

	# 모달
	modal = Control.new()
	modal.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.25, 0.2, 0.12, 0.28)
	modal_dim = dim
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_close_modal())
	modal.add_child(dim)
	modal_paper = NotebookPaper.new()
	modal_paper.kind = "card"
	modal.add_child(modal_paper)
	modal_dialog = PanelContainer.new()
	modal_dialog.add_theme_stylebox_override("panel", UIKit.sb(Color.TRANSPARENT, 0, 0, Color.TRANSPARENT, Vector4(28,88,28,34)))
	modal_scroll = ScrollContainer.new()
	modal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	modal_dialog.add_child(modal_scroll)
	modal_body = VBoxContainer.new()
	modal_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_body.add_theme_constant_override("separation", 16)
	modal_scroll.add_child(modal_body)
	modal.add_child(modal_dialog)
	modal_band = WaveBand.new()
	modal_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal_band.wave = 3.0
	modal.add_child(modal_band)
	modal_banner = Control.new()
	modal_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal.add_child(modal_banner)
	modal_close = UIKit.icon_button("close", func(): _close_modal(), 28, Color(1, 1, 1, 0.75), UIKit.GREEN_INK)
	modal.add_child(modal_close)
	add_child(modal)

	lab_layer = Control.new()
	lab_layer.visible = false
	add_child(lab_layer)
	click_layer = Control.new()
	click_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(click_layer)


func _on_resize() -> void:
	var vp := get_viewport_rect().size
	var space := vp*UIKit.UI_SCALE
	position = Vector2.ZERO
	size = vp
	for full in [modal, breed_overlay, lab_layer, fx_layer, hud, click_layer]:
		full.position = Vector2.ZERO
		full.size = vp
	narrow = vp.x < 600 or vp.y > vp.x * 1.05
	Fonts.set_narrow(narrow)
	GameState.batch_income = not narrow
	if world: world.walk_auto_open = narrow
	var m := 12.0
	# HUD
	var lh := 44.0 if narrow else 64.0
	var logo_aspect: float = logo.texture.get_size().aspect() if logo is TextureRect else 1.8
	logo.custom_minimum_size = Vector2(lh*logo_aspect,lh)
	logo.size = logo.custom_minimum_size
	logo.position = Vector2(m - 2, m - 4)
	var sb_s := settings_btn.get_combined_minimum_size()
	settings_btn.size = sb_s
	settings_btn.position = Vector2(vp.x - m - sb_s.x, m)
	coins_btn.size = coins_btn.get_combined_minimum_size()
	coins_btn.size.y = sb_s.y
	coins_btn.position = Vector2(settings_btn.position.x - 8 - coins_btn.size.x, m)
	# 작은 화면에서도 아이콘 버튼의 실제 터치 영역은 유지합니다.
	var nav_size := 56.0 if narrow else 40.0
	cat_btn.custom_minimum_size = Vector2(nav_size, nav_size)
	map_btn.custom_minimum_size = Vector2(nav_size, nav_size)
	var cs := cat_btn.get_combined_minimum_size()
	var ms := map_btn.get_combined_minimum_size()
	cat_btn.size = cs
	map_btn.size = ms
	place_btn.size = place_btn.get_combined_minimum_size()
	seat_btn.size = seat_btn.get_combined_minimum_size()
	var by := vp.y - m - cs.y
	if narrow:
		# 세로: 오른쪽 아래 [고양이][지도], 왼쪽 아래 조이스틱
		map_btn.position = Vector2(vp.x - m - ms.x, by)
		cat_btn.position = Vector2(map_btn.position.x - 8 - cs.x, by)
		place_btn.position = Vector2((vp.x - place_btn.size.x) / 2, by - 12 - place_btn.size.y)
	else:
		map_btn.position = Vector2(vp.x-m-ms.x, by)
		cat_btn.position = Vector2(map_btn.position.x-8-cs.x, by)
		var pan_left: float = panel.position.x if U["open"] else vp.x
		# 의자(F)와 장소(E) 버튼이 함께 뜨면 나란히 가운데
		var both := seat_btn.visible and place_btn.visible
		var total: float = place_btn.size.x + (seat_btn.size.x + 10 if both else 0.0)
		var left: float = clampf((vp.x - total) / 2, m, pan_left - total - m)
		place_btn.position = Vector2(left, vp.y - m - 8 - place_btn.size.y)
		if seat_btn.visible:
			seat_btn.position = Vector2(left + place_btn.size.x + 10 if both else clampf((vp.x - seat_btn.size.x) / 2, m, pan_left - seat_btn.size.x - m), vp.y - m - 8 - seat_btn.size.y)
	place_stamp.position = Vector2(m + 2, logo.position.y + logo.size.y + 6)
	if dev_row:
		dev_row.position = Vector2(logo.position.x + logo.size.x + 10, m + 4)
	panel_head.get_parent().add_theme_constant_override("separation",8 if U["tab"] == "dex" else 10 if U["tab"] == "home" or U["tab"] == "npc" else 16)
	panel_head.add_theme_constant_override("separation",6 if U["tab"] == "dex" else 12)
	var inset := panel.get_theme_stylebox("panel")
	var groups := 1+int(panel_head.visible)+int(panel_footer.visible)
	var content_h: float = (panel_head.get_combined_minimum_size().y if panel_head.visible else 0)+panel_body.get_combined_minimum_size().y+(panel_footer.get_combined_minimum_size().y if panel_footer.visible else 0)+inset.get_content_margin(SIDE_TOP)+inset.get_content_margin(SIDE_BOTTOM)+maxi(0,groups-1)*panel_head.get_parent().get_theme_constant("separation")
	if narrow:
		var home_collection: bool = U["tab"] == "home" and U["homeMode"] == "list" and not g.mine.is_empty()
		var h := minf(maxf(560 if home_collection else 300,content_h),space.y-100)
		if U["tab"]=="npc": h = vp.y-48
		if U["tab"] == "dex":
			h = space.y-112
			panel.size = Vector2(space.x-36,h)
			panel.position = (vp-panel.size)/2
		else:
			panel.position = Vector2((vp.x-(space.x-36))/2,(vp.y-h)/2)
			panel.size = Vector2(space.x-36,h)
	else:
		var pocket: bool = U["tab"] == "dex" and U["dexSel"] == null
		if pocket:
			panel.size = Vector2(minf(620,space.x-80),space.y-56)
			panel.position = (vp-panel.size)/2
		else:
			var preferred: float = {"home":460.0,"shop":480.0,"breed":460.0,"npc":360.0}.get(U["tab"],430.0)
			var w := minf(space.x - 100, preferred)
			var taller: bool = U["tab"] in ["home","npc","breed"]
			var h := minf(maxf(520 if taller else 320, content_h), space.y - (24 if taller else 92))
			if U["tab"]=="npc": h = minf(maxf(600,content_h),vp.y-48)
			if U["tab"]=="breed": h = minf(620,vp.y-48)
			panel.size = Vector2(w, h)
			panel.position = (vp-panel.size)/2
	if U["tab"]=="home" and U["homeMode"]=="detail":
		panel.size = Vector2(minf(440,space.x-36),minf(620,vp.y-48))
		panel.position = (vp-panel.size)/2
	if _person_panel():
		panel.position = Vector2(vp.x-panel.size.x-18,(vp.y-panel.size.y)/2)
	elif not narrow and cat_showcase.visible:
		panel.position = Vector2(vp.x-panel.size.x-24,(vp.y-panel.size.y)/2)
	if home_summary.visible:
		home_summary.size = Vector2(panel.size.x,180) if narrow else Vector2(770, 275) * vp / Vector2(1672, 941)
		home_summary.position = panel.position + Vector2(0,panel.size.y-180) if narrow else Vector2(830, 640) * vp / Vector2(1672, 941)
		summary_paper.position = home_summary.position
		summary_paper.size = home_summary.size
		summary_paper.queue_redraw()
	if cat_showcase.visible:
		cat_showcase.position = Vector2(110, 355) * vp / Vector2(1672, 941)
		cat_showcase.size = Vector2(640, 530) * vp / Vector2(1672, 941)
	_layout_showcase_ground()
	_layout_care_card()
	_layout_pop()
	_layout_bars()
	_layout_panel_deco()
	stick.position = Vector2(18, vp.y - STICK - 22)
	_fit_modal()
	_layout_reference_view()


func _person_panel() -> bool:
	return U["tab"] == "npc" or (U["tab"] == "breed" and str(U["breed"].get("neighbor","")) != "")


func _layout_bars() -> void:
	var vp := get_viewport_rect().size
	var jm := journey_bar.get_combined_minimum_size()
	journey_bar.size = jm
	journey_bar.position = Vector2((vp.x - jm.x) / 2, vp.y - 20 - jm.y - (52.0 if narrow else 0.0))
	var wm := watching_pill.get_combined_minimum_size()
	watching_pill.size = wm
	watching_pill.position = Vector2(12, 12)
	var bm := watching_back.get_combined_minimum_size()
	watching_back.size = bm
	watching_back.position = Vector2((vp.x - bm.x) / 2, vp.y - bm.y - 20)
	var sm := save_bar.get_combined_minimum_size()
	save_bar.size = sm
	save_bar.position = Vector2((vp.x - sm.x) / 2, vp.y - sm.y - 60)
	var gm := guide.get_combined_minimum_size()
	guide.size = gm
	guide.position = Vector2((vp.x - gm.x) / 2, vp.y - gm.y - (120.0 if narrow else 64.0))
	toasts.alignment = BoxContainer.ALIGNMENT_BEGIN
	toasts.size = Vector2(vp.x, 200)
	toasts.position = Vector2(0, 56.0)


func _fit_modal() -> void:
	var vp := get_viewport_rect().size
	var space := vp*UIKit.UI_SCALE
	var dw := minf(modal_width, space.x - 24)
	var content_h: float = modal_body.get_combined_minimum_size().y + 122
	var top_room := 6.0
	var h := minf(content_h, space.y - 24 - top_room)
	modal_dialog.size = Vector2(dw, h)
	modal_dialog.position = Vector2((vp.x - dw) / 2, (vp.y - h) / 2 + top_room / 2)
	if modal.get_meta("at_person",false): modal_dialog.position = Vector2(vp.x-dw-12,(vp.y-h)/2)
	modal_paper.visible = not showcase
	modal_paper.position = modal_dialog.position
	modal_paper.size = modal_dialog.size
	modal_paper.queue_redraw()
	var band_h := 74.0
	for b in modal_banner.get_children():
		var bs: Vector2 = b.get_combined_minimum_size()
		for ch in b.get_children():
			if ch is Label:
				ch.clip_text = true
				ch.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				ch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				ch.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if modal_has_close else HORIZONTAL_ALIGNMENT_CENTER
		b.size = Vector2(dw-(138 if dw >= 420 else 128) if modal_has_close else dw-68, maxf(bs.y, 30))
		b.position = Vector2(modal_dialog.position.x+34, modal_dialog.position.y + (21.0 if choosing_player_name else 22.0))
	modal_band.visible = not showcase
	modal_band.position = modal_dialog.position
	modal_band.size = Vector2(dw, band_h)
	modal_band.round_top_left = 22
	modal_band.queue_redraw()
	modal_close.visible = modal_has_close and not showcase
	modal_close.size = modal_close.custom_minimum_size
	modal_close.position = modal_dialog.position + Vector2(dw-modal_close.size.x-18,20)


func _panel_width() -> float:
	var style := panel.get_theme_stylebox("panel")
	return maxf(0,panel.size.x-style.get_content_margin(SIDE_LEFT)-style.get_content_margin(SIDE_RIGHT)-8)


func _refresh_hud() -> void:
	hud.visible = not U["busy"] and not is_instance_valid(board_view)
	var watching: bool = watching_id != null
	var busy: bool = U["busy"]
	logo.visible = not watching
	cat_btn.visible = not watching and not (narrow and (U["open"] or U["care"] != null))
	map_btn.visible = cat_btn.visible
	coins_btn.visible = not watching
	settings_btn.visible = not watching
	hud.visible = not busy and not is_instance_valid(board_view)
	stick.visible = (narrow or DisplayServer.is_touchscreen_available()) and not U["open"] and not busy and not modal.visible and not watching and U["care"] == null and not is_instance_valid(board_view)
	guide.visible = guide.visible and not U["open"] and not modal.visible


# ───────────────────────── 공통 ─────────────────────────
func toast(msg: String, ok := false) -> void:
	if ok: return
	audio.play("error")
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.hud_style(99,Vector4(18,10,18,10)))
	var row := UIKit.hbox([], 8)
	if ok:
		row.add_child(UIKit.icon("sparkle_gold", 12))
		row.add_child(UIKit.icon("stamp", 20))
	row.add_child(UIKit.label(msg, 12, UIKit.INK, true, false))
	if ok:
		row.add_child(UIKit.icon("sparkle_gold", 12))
	p.add_child(row)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.add_child(p)
	while toasts.get_child_count() > 3:
		toasts.get_child(0).free()
	p.modulate.a = 0
	var tw := create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.25)
	get_tree().create_timer(2.8).timeout.connect(func():
		if is_instance_valid(p):
			var t2 := create_tween()
			t2.tween_property(p, "modulate:a", 0.0, 0.3)
			t2.tween_callback(p.queue_free))


func fx(emoji: String, n := 5) -> void:
	var r := get_viewport_rect().size
	for i in n:
		var l := UIKit.label(emoji, 26, UIKit.INK, false, false)
		l.position = Vector2(r.x * (0.38 + randf() * 0.24), r.y * (0.45 + randf() * 0.2))
		l.modulate.a = 0
		l.scale = Vector2(0.6, 0.6)
		fx_layer.add_child(l)
		var tw := create_tween()
		tw.tween_interval(i * 0.08)
		tw.tween_property(l, "modulate:a", 1.0, 0.2)
		tw.parallel().tween_property(l, "scale", Vector2(1.0, 1.0), 0.2)
		tw.parallel().tween_property(l, "position:y", l.position.y - 16, 0.2)
		tw.tween_property(l, "position:y", l.position.y - 110, 1.0)
		tw.parallel().tween_property(l, "modulate:a", 0.0, 1.0)
		tw.tween_callback(l.queue_free)


func _personality_name(c: Dictionary) -> String:
	if c.get("personality") == null:
		return "성장 중"
	var p: Dictionary = Personality.PERSONALITIES[c["personality"]]
	return "%s %s" % [p["emoji"], p["name"]]


func _personality_chip(c: Dictionary) -> Control:
	return UIKit.chip("🍼 성장 중" if c.get("personality") == null else _personality_name(c))


func _tags(c: Dictionary) -> Array:
	var t := []
	if c.get("special") != null:
		t.append(UIKit.chip("⭐ " + CatEngine.SPECIALS[c["special"]]))
	if c.get("fantasy") != null:
		t.append(UIKit.chip("✨ " + CatEngine.FANTASY[c["fantasy"]]))
	if c.get("costume") != null:
		t.append(UIKit.chip("👒 " + CatEngine.skin_name(c) + " · " + c["skinRarity"]))
	return t


func _badge(c: Dictionary) -> Control:
	return UIKit.badge(CatEngine.grade_label(c), CatEngine.grade_color(c))


## 미시컬(스페셜 털) 고양이는 일반 털색·무늬(치즈·단색 등) 대신 미시컬 털 이름만 보여줌 (컴퓨터 화면)
func _mythic(c: Dictionary) -> bool:
	return c.get("special") != null and not narrow


func _coat_rows(c: Dictionary) -> Array:
	if _mythic(c): return [["🎨", "털", CatEngine.SPECIALS[c["special"]]]]
	return [["🎨", "털색", _coat_text(c)], ["◐", "무늬", _pattern_text(c)]]


func _coat_info_rows(c: Dictionary) -> Array:
	return _coat_rows(c).map(func(r): return UIKit.info_row(r[0], r[1], r[2], 11))


func _desc(c: Dictionary) -> String:
	if _mythic(c):
		return CatEngine.SPECIALS[c["special"]] + (" · " + CatEngine.FANTASY[c["fantasy"]] if c.get("fantasy") != null else "")
	var s := ""
	if c.get("special") != null:
		s += CatEngine.SPECIALS[c["special"]] + " · "
	if c.get("fantasy") != null:
		s += CatEngine.FANTASY[c["fantasy"]] + " · "
	return s + CatEngine.phenotype_name(c)


const BASE_KO := {"white":"화이트", "cheese":"치즈", "calico":"삼색", "siamese":"샴", "ragdoll":"랙돌","black": "검정", "blue": "블루(회색)", "chocolate": "초콜릿", "lilac": "라일락"}


func _coat_text(c: Dictionary) -> String:
	return BASE_KO.get(c["ph"]["base"], str(c["ph"]["base"]))


func _pattern_text(c: Dictionary) -> String:
	return "바이컬러(흰 반점)" if c["ph"]["bicolor"] else "단색"


## 고양이 카드 (실제 모델 썸네일 · 이름+성별 · 등급, 아래 한 줄)
func _card(c: Dictionary, opts := {}) -> Control:
	var sel: bool = opts.get("sel", false)
	var dis: bool = opts.get("dis", false)
	var compact: bool = opts.get("compact", false)
	var inset: int = opts.get("padding",14)
	var normal := UIKit.sb("#f9e2ba" if opts.get("recommended",false) else ("#e1e8bb" if sel else "#fff5df"), 18, 2 if sel else 1, UIKit.GREEN if sel else UIKit.LINE, Vector4(inset,inset,inset,inset))
	# 마우스를 올려도 여백이 같아야 카드 크기가 안 바뀜 (예전엔 8/8/8/9라 올릴 때마다 한 픽셀씩 늘어남)
	var hover := UIKit.sb(UIKit.SAGE, 22, 0, UIKit.GOLD, Vector4(inset, inset, inset, inset))
	var card := ClickCard.new().setup(normal, hover, dis)
	card.resized.connect(func(): card.custom_minimum_size.y = roundf(card.size.x*.94))
	card.set_meta("cat_id", c["id"])   # 전시 튜토리얼 화살표가 카드를 찾을 때 씀
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(opts.get("separation",7)))
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var img := PanelContainer.new()
	img.add_theme_stylebox_override("panel", UIKit.sb(Color.TRANSPARENT, 12))
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var display := (82 if compact else 128) if not narrow else int(clampf((_panel_width()-40)/2-24,64,84 if compact else 88))
	display = int(opts.get("display",display))
	cc.add_child(_portrait(c,display,compact))
	img.add_child(cc)
	v.add_child(img)
	v.add_child(UIKit.cat_tags(c, 10 if compact else 11, 5 if compact else 7))
	if opts.has("meta_node"):
		v.add_child(opts["meta_node"])
	elif opts.get("meta", "") != "":
		if opts.get("meta_title", false):
			var price := PanelContainer.new()
			price.add_theme_stylebox_override("panel", UIKit.lip_style("#f6d475","#dfbd5e",99,0,"#f6d475",Vector4(9,2,10,3),1))
			var pl := UIKit.ilabel(opts["meta"],12,UIKit.INK)
			if pl is HBoxContainer:
				pl.alignment = BoxContainer.ALIGNMENT_CENTER
			price.add_child(pl)
			price.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			price.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.add_child(price)
		else:
			v.add_child(UIKit.cat_caption(opts["meta"],11))
	_add_breed_timer(v,c)
	card.add_child(v)
	if opts.has("corner_node"):
		# 가격처럼 모서리에 붙는 표시: 나머지 배치는 그대로, 오른쪽 위 테두리에서 조금 떨어뜨려 둔다
		var corner: Control = opts["corner_node"]
		corner.size_flags_horizontal = Control.SIZE_SHRINK_END
		corner.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var corner_box := MarginContainer.new()
		corner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		corner_box.add_theme_constant_override("margin_top", 3)
		corner_box.add_theme_constant_override("margin_right", 3)
		corner_box.add_child(corner)
		card.add_child(corner_box)
	if sel:
		var chk := UIKit.icon("stamp", 20)
		chk.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if opts.has("corner_node") else Control.SIZE_SHRINK_END
		chk.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		card.add_child(chk)
	if opts.has("on"):
		card.pressed.connect(opts["on"])
	return card


func _countdown(until: float, prefix := "", suffix := "", size := 10, color := UIKit.INK2) -> Label:
	var l := UIKit.label(prefix + UIKit.fmt(maxf(0, until - g.now())) + suffix, size, color, false, false)
	countdowns.append({"label": l, "until": until, "prefix": prefix, "suffix": suffix})
	return l


func _litter_summary(state: Dictionary) -> String:
	if state["total"]:
		return "🧹 화장실 청소 %d개 · 우리 안 화장실을 눌러 치워 주세요" % state["total"]
	return ""


func _place_short(id) -> String:
	var n := Locations.destination_name(id, g.npcs)
	var sp := n.find(" ")
	return n.substr(sp + 1) if sp >= 0 and sp < 4 else n


## 패널 머리: [← ] 아이콘 제목 ……… [×]
func _head(icon: String, title: String, back: Callable = Callable()) -> void:
	for ch in panel_banner.get_children():
		panel_banner.remove_child(ch)
		ch.queue_free()
	var band := WaveBand.new()
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_banner.add_child(band)
	var ic: String = UIKit.split_icon(icon)[0] if icon != "" else ""
	var t := HBoxContainer.new()
	t.add_theme_constant_override("separation", 7)
	t.alignment = BoxContainer.ALIGNMENT_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ic != "":
		t.add_child(UIKit.icon(ic, 24, UIKit.GREEN_INK))
	t.set_meta("ui_title",true)
	t.add_child(UIKit.display_label(title,32,UIKit.INK))
	panel_banner.add_child(t)
	if back.is_valid():
		var bb := UIKit.icon_button("back", back, 30, Color(1, 1, 1, 0.75), UIKit.GREEN_INK)
		bb.set_meta("back", true)
		panel_banner.add_child(bb)
	_layout_panel_deco()


func _layout_panel_deco() -> void:
	panel_banner.visible = panel.visible
	panel_close.visible = panel.visible
	panel_rings.visible = false
	panel_paper.visible = panel.visible
	var collection: bool = U["tab"] == "home" and U["homeMode"] == "list" and not g.mine.is_empty()
	var home: bool = U["tab"] == "home"
	var detail_look: bool = home and U["homeMode"] == "detail" and U["detailTab"] == "look"
	var pad := Vector4(32 if narrow else 36,108 if narrow else (104 if U["tab"] == "npc" else 112),32 if narrow else 36,40)
	if U["tab"]=="dex" and not narrow: pad = Vector4(32,88,32,24)
	panel.add_theme_stylebox_override("panel", UIKit.sb(Color.TRANSPARENT, 0, 0, "#ffffff", pad))
	if not panel.visible: return
	panel_paper.reserve_header_end = home
	panel_paper.header_rule_y = 88 if narrow else 86
	panel_paper.kind = "pocket" if U["tab"] == "dex" and U["dexSel"] == null else "notebook"
	panel_paper.pocket_checker = narrow
	panel_paper.position = panel.position
	panel_paper.size = panel.size
	panel_paper.queue_redraw()
	var has_back := panel_banner.get_children().any(func(ch): return ch.has_meta("back"))
	var capacity_width := 0.0
	for item in panel_banner.get_children():
		if item.has_meta("capacity"): capacity_width = item.get_combined_minimum_size().x + 16
	var header_left := (72.0 if has_back else 46.0) if narrow else (82.0 if has_back else 44.0)
	var header_top := 42.0 if narrow else 40.0
	var right_inset := (34.0 if home else 54.0) if narrow else 82.0
	for b in panel_banner.get_children():
		if b is WaveBand:
			b.visible = false
		elif b.has_meta("capacity"):
			b.size = b.get_combined_minimum_size()
			b.position = panel.position + Vector2(panel.size.x - b.size.x - right_inset, header_top + 5)
		elif b.has_meta("back"):
			b.size = b.custom_minimum_size
			b.position = panel.position + Vector2(24 if narrow else 40,header_top)
		else:
			var available := maxf(70, panel.size.x - header_left - right_inset - capacity_width)
			for label_node in b.get_children():
				if label_node is Label:
					label_node.clip_text = true
					label_node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
					label_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					label_node.add_theme_font_size_override("font_size", UIKit.MOBILE_TITLE_SIZE if narrow else UIKit.WEB_TITLE_SIZE)
			b.size = Vector2(available, 38)
			b.position = panel.position + Vector2(header_left, header_top)
	panel_close.size = Vector2(34,34) if narrow else Vector2(28,28)
	panel_close.position = panel.position+Vector2(panel.size.x-44,25) if narrow else panel.position+Vector2(panel.size.x-58,34)



func _layout_reference_view() -> void:
	if is_instance_valid(board_view):
		hud.visible = false
		if reference_view: reference_view.visible = false
		return
	if reference_view == null: return
	var applicable := false # All collection screens use the shared notebook outline and safe insets.
	reference_view.visible = applicable
	if not applicable:
		if not cat_showcase.visible: preview_backdrop.visible = false
		if not U["busy"]: hud.visible = true
		return
	var mode: String = "showcase" if U["homeMode"] == "detail" else home_layout
	reference_view.show_data(g,mode,str(U["sel"]),get_viewport_rect().size)
	for control in [panel,panel_paper,panel_banner,panel_close,panel_rings,home_summary,summary_paper,cat_showcase,cat_ground]:
		control.visible = false
	hud.visible = false
	preview_backdrop.visible = mode == "showcase"
	preview_backdrop.size = get_viewport_rect().size


func _reference_action(key: String, id: String) -> void:
	if U["busy"]: return
	match key:
		"close": _close_panel()
		"income": _toggle_pop("income")
		"select": U["sel"] = id; render()
		"inspect": U["homeMode"] = "detail"; U["detailTab"] = "look"; render()
		"family": U["homeMode"] = "detail"; U["detailTab"] = "family"; render()
		"observe": world.focus_cat(id); _close_panel()
		"details": _show_detail(id,false)
		"care": _open_care(id)
		"send": _sell(id)


func _layout_showcase_ground() -> void:
	if reference_view != null and reference_view.visible:
		cat_ground.visible = false
		preview_backdrop.visible = reference_view.mode == "showcase"
		preview_backdrop.size = get_viewport_rect().size
		return
	cat_ground.visible = cat_showcase.visible and U["open"]
	preview_backdrop.visible = cat_ground.visible
	preview_backdrop.size = get_viewport_rect().size
	if not cat_ground.visible: return
	cat_ground.position = Vector2.ZERO
	cat_ground.size = get_viewport_rect().size
	var side := minf(cat_showcase.size.x, cat_showcase.size.y)
	var origin := cat_showcase.position + (cat_showcase.size - Vector2.ONE * side) / 2
	var c = g.cat(U["sel"])
	if c == null: return
	var bounds := Thumbnails.body_bounds(c)
	var center := origin + Vector2(bounds.get_center().x, bounds.end.y) * side
	var width := bounds.size.x * side * 1.12
	cat_ground.accent = origin + Vector2(bounds.position.x + 0.10, bounds.position.y + 0.08) * side
	cat_ground.footprint = Rect2(center - Vector2(width/2, width*0.075), Vector2(width, width*0.15))
	cat_ground.queue_redraw()


## 제목 앞 아이콘 없이 (집 관련 창은 울타리 아이콘을 쓰지 않음)
const NO_ICON := "-"
func _modal_head(icon: String, title: String, close := true) -> Control:
	modal_pending_title = title
	for ch in modal_banner.get_children():
		modal_banner.remove_child(ch)
		ch.queue_free()
	var ic: String = UIKit.split_icon(icon)[0] if icon != "" else ""
	var t := HBoxContainer.new()
	t.add_theme_constant_override("separation", 7)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon != NO_ICON: t.add_child(UIKit.icon(ic if ic != "" else "paw", 16, UIKit.GREEN_INK))
	t.set_meta("ui_title",true)
	t.add_child(UIKit.display_label(title,UIKit.MOBILE_TITLE_SIZE if narrow else UIKit.WEB_TITLE_SIZE,UIKit.INK))
	modal_banner.add_child(t)
	modal_has_close = close
	modal_banner_set = true
	return null


func _modal_title_center(icon: String, title: String) -> Control:
	modal_pending_title = title
	return _modal_head(icon, title)


func _fit_compact_grid() -> void:
	if narrow or not U["open"]: return
	var compact_home: bool = U["tab"]=="home" and U["homeMode"]=="list" and g.mine.size()<=4
	var compact_dex := false # Catalogue cards keep one fixed size for every filter.
	var compact_npc: bool = U["tab"]=="npc"
	if not compact_home and not compact_dex and not compact_npc: return
	var grids: Array = panel_body.find_children("*","GridContainer",true,false)
	for grid in panel_body.get_children():
		if grid is GridContainer and not grids.has(grid): grids.append(grid)
	for grid in grids:
		if not grid is GridContainer: continue
		if compact_npc and grid.get_child_count()>grid.columns: continue
		var rows := maxi(1,ceili(grid.get_child_count()/float(grid.columns)))
		var gap: int = grid.get_theme_constant("v_separation")
		var surrounding := 0.0
		if compact_npc: surrounding = maxf(0,panel_body.get_combined_minimum_size().y-grid.get_combined_minimum_size().y)
		var cell: float = (panel_scroll.size.y-surrounding-2-(rows-1)*gap)/rows
		# 칸 폭도 넘지 않게: 높이만 보고 키우면 창이 세로로 길 때 그림이 칸보다 넓어져
		# 세 번째 칸·아래 버튼이 창 밖으로 밀려남 (공개 링크 오류 제보)
		var col_gap: int = grid.get_theme_constant("h_separation")
		var column: float = (panel_scroll.size.x-(grid.columns-1)*col_gap)/grid.columns
		for card in grid.get_children():
			var images: Array = card.find_children("*","TextureRect",true,false)
			if images.is_empty(): continue
			var image: TextureRect = images[0]
			var other: float = image.get_parent().get_combined_minimum_size().y-image.get_combined_minimum_size().y+12 if compact_home else card.get_combined_minimum_size().y-image.get_combined_minimum_size().y
			var target := clampf(cell-other,28,72 if compact_dex else 62 if compact_npc else 128)
			if column > 0:
				var side_pad: float = card.get_combined_minimum_size().x-image.get_combined_minimum_size().x
				target = maxf(28,minf(target,floorf(column-side_pad)-2))
			image.custom_minimum_size = Vector2(target,target)


func _scroll_key() -> String:
	return str(U["tab"])+"|"+str(U["homeMode"] if U["tab"]=="home" else U["npc"] if U["tab"]=="npc" else str(U["dexGrade"])+str(U["dexSearch"])+str(U["dexPage"]) if U["tab"]=="dex" else "")


func _restore_scroll(key: String,value: int,ticket: int) -> void:
	for frame in 3: await get_tree().process_frame
	if ticket != scroll_ticket: return
	_on_resize()
	await get_tree().process_frame
	if ticket != scroll_ticket: return
	_fit_compact_grid()
	await get_tree().process_frame
	if ticket != scroll_ticket: return
	panel_scroll.scroll_vertical = value
	saved_scrolls[key] = panel_scroll.scroll_vertical
	scroll_restoring = false


func render() -> void:
	if not scroll_restoring and scroll_view != "": saved_scrolls[scroll_view] = panel_scroll.scroll_vertical
	scroll_view = _scroll_key()
	var wanted_scroll: int = saved_scrolls.get(scroll_view,0)
	scroll_ticket += 1
	var ticket := scroll_ticket
	scroll_restoring = true
	panel_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	panel_footer.visible = false
	for child in panel_footer.get_children():
		panel_footer.remove_child(child)
		child.queue_free()
	home_summary.visible = false
	summary_paper.visible = false
	cat_showcase.visible = false
	cat_ground.visible = false
	preview_backdrop.visible = false
	for child in home_summary.get_children():
		home_summary.remove_child(child)
		child.queue_free()
	_update_location_menus()
	coins_btn.text = "%s냥" % _comma(int(g.coins))
	save_bar.visible = g.save_error != "" and not g.save_error.begins_with("기존 저장을 보호")
	countdowns = countdowns.filter(func(c): return is_instance_valid(c["label"]) and c["label"].is_inside_tree() and not panel.is_ancestor_of(c["label"]) and not care_card.is_ancestor_of(c["label"]) and not pop.is_ancestor_of(c["label"]))
	cooldown_buttons = cooldown_buttons.filter(func(c): return is_instance_valid(c["button"]) and not panel.is_ancestor_of(c["button"]) and not care_card.is_ancestor_of(c["button"]))
	activity_labels = activity_labels.filter(func(c): return is_instance_valid(c["label"]) and not panel.is_ancestor_of(c["label"]))
	if not U["open"]:
		panel.visible = false
		_layout_panel_deco()
	else:
		for ch in panel_head.get_children():
			panel_head.remove_child(ch)
			ch.queue_free()
		for ch in panel_body.get_children():
			panel_body.remove_child(ch)
			ch.queue_free()
		panel_body.size_flags_vertical = Control.SIZE_FILL   # 가계도(컴퓨터)만 남는 높이를 채움
		panel.visible = true
		match U["tab"]:
			"home":
				_home_view()
			"breed":
				_breed_view()
			"dex":
				_dex_view()
			"shop":
				_shop_view()
			"npc":
				_npc_view()
		panel_head.visible = panel_head.get_child_count() > 0
		_layout_panel_deco()
		await get_tree().process_frame
		_on_resize()
	_render_care_card()
	if pop.visible:
		_render_pop()
	_refresh_hud()
	_layout_reference_view()
	if is_instance_valid(board_view): hud.visible = false
	_sync_world()
	_layout_bars()
	_restore_scroll(scroll_view,wanted_scroll,ticket)


static func _comma(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


func _sync_world() -> void:
	var pen := g.pen_status()
	world.sync_pen(pen["level"], pen["capacity"], pen["count"])
	pen_button.text = g.player_display_name()+"의 집"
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
	world.sync_litter(Wellbeing.litter_state(g.my_cats(), g.now()))


func _on_pen_anchor(p: Dictionary) -> void:
	pen_anchor = p
	if pop.visible and pop_kind == "pen" and (not world.at_gate(3.8) or not p["visible"]): pop.visible = false
	pen_button.visible = p["visible"] and world.at_gate() and not U["open"] and not U["busy"] and not modal.visible and watching_id == null and not (narrow and U["care"] != null)
	var s := pen_button.get_combined_minimum_size()
	pen_button.size = s
	pen_button.position = Vector2(p["x"] - s.x / 2, p["y"] - s.y)
	if pop.visible and pop_kind == "pen":
		_layout_pop()


func _current_goal(cats: Array = []) -> Dictionary:
	if cats.is_empty():
		cats = g.my_cats().duplicate()
		cats.reverse()
	var baby = null
	for c in cats:
		if c.get("personality") == null:
			baby = c["id"]
			break
	var ready := false
	for f in cats:
		if f["sex"] != "M":
			continue
		for m in cats:
			if m["sex"] == "F" and g.check_breed(f, m) == "":
				ready = true
	return Locations.next_step(g.pen_status(), int(g.coins), g.pending_income(), baby, ready)


# ───── 내 고양이 (목록 · 상세 · 유전 · 가계도) ─────
## Large portrait cards use the actual model rendered under a separate studio rig.
func _portrait(c: Dictionary, display: int, face := false) -> TextureRect:
	var view := TextureRect.new()
	view.texture = Thumbnails.get_portrait(c, maxi(256, display * 2)) if face else Thumbnails.get_texture(c, maxi(256, display * 2))
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.custom_minimum_size = Vector2(display, display)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return view


func _collection_tile(c: Dictionary, face := false, small := false) -> Control:
	var selected: bool = c["id"] == U["sel"]
	var normal := UIKit.sb("#e8eacb" if selected else "#fff9eb", 22, 3 if selected else 1, "#94a45c" if selected else "#eedfbf", Vector4(7, 5, 7, 6))
	var tile := ClickCard.new().setup(normal, UIKit.sb("#e8eacb", 22, 2, "#94a45c", Vector4(7, 5, 7, 6)))
	if not small:
		tile.resized.connect(func(): tile.custom_minimum_size.y = roundf(tile.size.x*.94))
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.add_child(_portrait(c, 58 if small else (76 if narrow else (72 if g.mine.size()<=4 else (80 if face else 100))), face))
	var tile_tags := UIKit.cat_tags(c, 9 if small else 10, 4 if small else 5)
	if narrow:
		v.add_child(tile_tags)
	else:
		# 컴퓨터: 이름표 폭이 칸의 최소 폭을 정하지 않게 — 글자가 조금만 넓게 그려져도(웹·긴 이름)
		# 3칸이 창보다 넓어져 오른쪽 칸·보내기 버튼이 창 밖으로 밀려나던 문제. 넘치면 이름표만 양옆이 잘림
		var holder := Control.new()
		holder.clip_contents = true
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.add_child(tile_tags)
		var place := func():
			var need := tile_tags.get_combined_minimum_size()
			holder.custom_minimum_size.y = need.y
			tile_tags.size = need
			tile_tags.position = Vector2(roundf((holder.size.x - need.x) / 2), 0)
		holder.resized.connect(place)
		tile_tags.minimum_size_changed.connect(place)
		place.call_deferred()
		v.add_child(holder)
	if not face and not small: tile.custom_minimum_size.y = 0 if not narrow and g.mine.size()<=4 else 138
	_add_breed_timer(v,c)
	tile.add_child(v)
	if selected:
		var stamp := UIKit.icon("check_badge", 24 if not small else 17)
		stamp.size_flags_horizontal = Control.SIZE_SHRINK_END
		stamp.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		tile.add_child(stamp)
	tile.pressed.connect(func(): U["sel"] = c["id"]; render())
	tile.set_meta("cat_id", c["id"])   # 전시 튜토리얼 화살표가 찾을 때 씀
	return tile


func _add_breed_timer(parent: Control,c: Dictionary) -> void:
	if CatEngine.breed_cooldown_remaining(c,g.now()) <= 0: return
	var timer := _countdown(float(c["lastBreedAt"])+Params.cooldown_ms(),"교배 · ","",10,UIKit.INK2)
	timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer.clip_text = true
	timer.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	timer.tooltip_text = "다음 교배까지 남은 시간"
	parent.add_child(timer)


func _age_label(c: Dictionary) -> Label:
	var label := UIKit.label(("아기" if c.get("personality") == null else "성묘") + " · %d세대" % int(c.get("generation", 1)), 12, UIKit.INK2, false, false)
	label.size_flags_horizontal = Control.SIZE_SHRINK_END
	return label


func _bounded_name(c: Dictionary) -> Label:
	var label := UIKit.display_label(c["name"]+(" ♂" if c["sex"] == "M" else " ♀"),20 if narrow else 24)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.tooltip_text = c["name"]
	return label


func _name_ribbon(text: String) -> PanelContainer:
	var ribbon := PanelContainer.new()
	ribbon.add_theme_stylebox_override("panel", UIKit.sb(Color.TRANSPARENT, 0, 0, "#ffffff", Vector4(18,5,18,6)))
	var title := UIKit.center_label(text,20 if narrow else 23,"#fff9e8",true)
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ribbon.add_child(title)
	var art: Texture2D = load("res://assets/ui/reference/name-ribbon.svg")
	ribbon.draw.connect(func(): ribbon.draw_texture_rect(art,Rect2(Vector2.ZERO,ribbon.size),false))
	ribbon.tooltip_text = text
	ribbon.custom_minimum_size.x = 138
	ribbon.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ribbon.resized.connect(ribbon.queue_redraw)
	return ribbon


func _home_view() -> void:
	var cats := g.my_cats()
	var pen := g.pen_status()
	var c = g.cat(U["sel"])
	if c == null and not cats.is_empty():
		c = cats[0]
		U["sel"] = c["id"]
	if U["homeMode"] == "detail" and c != null:
		_home_detail(c)
		return
	U["homeMode"] = "list"
	_head("🐾", "내 고양이")
	var capacity := UIKit.chip("%d / %d" % [pen["count"], pen["capacity"]])
	capacity.set_meta("capacity", true)
	panel_banner.add_child(capacity)
	U["goalKey"] = JSON.stringify(_current_goal())
	if cats.is_empty():
		panel_body.add_child(UIKit.illustration("empty-bed",184,142))
		panel_body.add_child(UIKit.center_label("새 가족을 기다리는 자리",18,UIKit.INK,true))
		panel_body.add_child(UIKit.button("백업 불러오기", _restore, "gray"))
		panel_body.add_child(UIKit.button("새 게임", _new_game_modal, "leaf"))
		return
	if pen["over"] > 0:
		panel_head.add_child(UIKit.label("정원 %d마리 초과 · 보내기 또는 확장이 필요해요" % pen["over"], 11, UIKit.RED))
	if g.save_error != "": panel_head.add_child(UIKit.label(g.save_error, 11, UIKit.RED))
	var cards := []
	for cat in cats: cards.append(_collection_tile(cat, true))
	panel_body.add_child(UIKit.grid_cols(cards, 3, 12))
	var id: String = c["id"]
	var small := get_viewport_rect().size.x*UIKit.UI_SCALE < 360
	var name_ribbon := UIKit.cat_tags(c, 11 if small else 12, 6 if small else 9, false)
	var price := UIKit.chip("🪙 %d냥" % CatEngine.sell_price(c))
	var identity := UIKit.hbox([name_ribbon,price],6)
	var info := UIKit.vbox([identity],2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_breed_timer(info,c)
	var portrait := _portrait(c,28 if small else 36,true)
	var header := UIKit.hbox([portrait,info],8)
	var observe := UIKit.button("상세정보",func(): _show_detail(id,false),"yellow",true)
	var send := UIKit.button("보내기",func(): _sell(id),"pale",true)
	send.tooltip_text = "사랑방으로 보내기 · %d냥" % CatEngine.sell_price(c)
	var actions := UIKit.hbox([observe,send],8)
	for button in [observe,send]:
		button.custom_minimum_size.x = 0
		button.custom_minimum_size.y = 32 if small else 36
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if small: button.add_theme_font_size_override("font_size",10)
	var summary := UIKit.vbox([header,actions],6)
	summary.name = "OwnedCatSummary"
	panel_footer.add_child(summary)
	panel_footer.visible = true




func _home_detail(c: Dictionary) -> void:
	panel_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var id: String = c["id"]
	_head("", "내 고양이", func(): U["homeMode"] = "list"; render())
	if narrow:   # 컴퓨터: 상세보기에는 마리 수 / 정원 숫자를 띄우지 않음 (목록 화면에만)
		var pen := g.pen_status()
		var capacity := UIKit.chip("%d / %d" % [pen["count"], pen["capacity"]])
		capacity.set_meta("capacity", true)
		panel_banner.add_child(capacity)
	if not narrow:
		var still := Thumbnails.get_showcase_texture(c, 900)
		if live_showcase.cat_id != c["id"]: cat_showcase.texture = still
		cat_showcase.visible = true
		live_showcase.show_cat(c, cat_showcase)   # 구도가 잡히면 제자리에서 움직이는 화면으로 바뀐다
	var head_tags := UIKit.cat_tags(c, 13, 10 if narrow else 12, false)   # 컴퓨터: 이름 최대 12자를 다 보여줌
	head_tags.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_head.add_child(UIKit.hbox([_portrait(c,62,true),head_tags],12))
	panel_head.add_child(UIKit.segmented([["look","외형"],["gene","유전"],["family","가계도"]],U["detailTab"],func(k): U["detailTab"]=k; render()))
	if U["detailTab"] in ["look","gene"]:
		var top_gap := Control.new()
		top_gap.custom_minimum_size.y = 18
		panel_body.add_child(top_gap)
	match U["detailTab"]:
		"gene": panel_body.add_child(_gene_table(c,true))
		"family": panel_body.add_child(_family_tree(c, not narrow))
		"look":
			panel_body.add_child(UIKit.row([_personality_chip(c)]+_tags(c),4))
			for entry in [["성장","아기" if Personality.growth_remaining(c,g.now())>0 else "성묘"],["세대","%d세대" % int(c.get("generation",1))]] + _coat_rows(c).map(func(r): return [r[1], r[2]]) + [[Params.income_label(),Params.income_text(CatEngine.income_per_hour(c))]]:
				var info_row := _aligned_cat_info(entry[0],entry[1])
				info_row.set_meta("info", entry[0])   # 전시 튜토리얼: 수입 줄 가리키기
				panel_body.add_child(info_row)
			for kv in [["whisker","수염 길이"],["ear","귀 크기"],["face","얼굴 둥글기"],["bulk","살찐 정도"]]:
				var name_label := UIKit.label(kv[1],11,UIKit.INK2,false,false)
				name_label.custom_minimum_size.x = 86
				var meter := UIKit.bar(float(c["body"][kv[0]]),8)
				meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				var percent := UIKit.label("%d%%" % roundi(float(c["body"][kv[0]])*100),11,UIKit.INK,true,false)
				percent.custom_minimum_size.x = 42
				percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				panel_body.add_child(UIKit.hbox([name_label,meter,percent],10))
			_add_breed_timer(panel_body,c)
	if narrow:
		var preview := CenterContainer.new()
		preview.add_child(_portrait(c,120))
		panel_body.add_child(preview)


func _aligned_cat_info(title: String,value: String) -> Control:
	var key := UIKit.label(title,12,UIKit.INK2,false,false)
	key.custom_minimum_size.x = 86
	var text := UIKit.label(value,12,UIKit.INK,true,false)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return UIKit.hbox([key,text],10)


const LOCI_KO := {"B": "털색 B (검정/초콜릿)", "D": "농도 D (진함/희석)", "S": "흰반점 S (단색/바이컬러/화이트)", "C": "포인트 C (샴/랙돌)", "O": "주황 O (X연관)"}
const REC := {"B": ["b"], "D": ["d"], "S": ["s"], "C": ["cs"], "O": ["o"]}


func _gene_table(c: Dictionary, owned: bool) -> Control:
	var rows := [UIKit.section("유전자형")]
	for loc in Genetics.LOCI:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var key := PanelContainer.new()
		key.add_theme_stylebox_override("panel", UIKit.sb(UIKit.SAGE, 6, 0, "#ffffff", Vector4(7, 0, 7, 0)))
		key.custom_minimum_size.x = 30
		key.add_child(UIKit.center_label(loc,12,UIKit.GREEN_INK,true))
		h.add_child(key)
		var nm := UIKit.label(LOCI_KO[loc],11,UIKit.INK2,false,true)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nm)
		var al: Array = c["genome"][loc]
		var txt := ("/".join(al) + (" · XY" if loc == "O" and al.size() == 1 else "")) if owned else "?/?"
		var rec: bool = owned and al.any(func(a): return a in REC[loc])
		var alleles := UIKit.label(txt,12,"#c0485f" if rec else UIKit.INK,true,false)
		alleles.custom_minimum_size.x = 64
		alleles.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(alleles)
		rows.append(h)
		rows.append(UIKit.divider())
	rows.pop_back()
	var b := UIKit.box(rows, "#ffffff", UIKit.LINE, 14, 1, 10)
	var hint := "S: ss 단색 / Ss 바이컬러 / SS 화이트. C: cs/cs 포인트. O는 X연관이며 아들의 O는 엄마에게서만 와요. 보인자 %d개." % c["carriers"] if owned else "🔒 유전자 정보는 내 고양이만 확인할 수 있어요."
	return UIKit.vbox([b, UIKit.hint(hint)], 6)


## 컴퓨터 가계도 칸: 모두 같은 정사각형, 성별은 테두리 색, 안에는 얼굴·이름·등급만
const PED_SIDE := 88.0

func _ped_square(id, label_text := "", is_self := false) -> Control:
	var c = g.cat(id) if id != null else null
	var border: String = UIKit.LINE if c == null else UIKit.SEX_COLORS.get(c["sex"], UIKit.LINE)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIKit.sb("#f3f4e7" if is_self else "#fffdf7", 10, 3 if is_self else (1 if c == null else 2), border, Vector4(3, 3, 3, 7)))
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.custom_minimum_size = Vector2(PED_SIDE, PED_SIDE)
	box.clip_contents = true
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	box.add_child(v)
	if c == null:
		v.add_child(UIKit.center_label("?", 20, "#cdbb9d", true))
		v.add_child(UIKit.center_label(label_text if label_text != "" else "알 수 없음", 9, UIKit.INK2))
		return box
	# 고양이는 칸 가운데(54), 이름·등급은 칸 아래쪽 — 겹치면 이름표가 위(그림은 뒤)
	v.queue_free()
	box.remove_child(v)
	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(UIKit.thumb(c, 128, 54))
	box.add_child(cc)
	var bottom := VBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tags := UIKit.cat_tags(c, 8, 5, true, false)
	tags.add_theme_constant_override("separation", 2)
	bottom.add_child(tags)
	box.add_child(bottom)
	box.tooltip_text = str(c["name"])
	return box


func _ped_cell(id, label_text := "") -> Control:
	if not narrow: return _ped_square(id, label_text)
	var c = g.cat(id) if id != null else null
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIKit.sb("#fffdf7", 10, 1, UIKit.LINE, Vector4(3, 3, 3, 3)))
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.custom_minimum_size = Vector2(72,72)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	box.add_child(v)
	if c == null:
		v.add_child(UIKit.center_label("?", 20, "#cdbb9d", true))
		v.add_child(UIKit.center_label(label_text if label_text != "" else "알 수 없음", 9, UIKit.INK2))
		return box
	var cc := CenterContainer.new()
	cc.add_child(UIKit.thumb(c, 96, 40))
	v.add_child(cc)
	v.add_child(UIKit.cat_tags(c, 8, 4))
	return box


func _family_tree(c: Dictionary, fill := false) -> Control:
	var f = g.cat(c.get("fatherId")) if c.get("fatherId") != null else null
	var m = g.cat(c.get("motherId")) if c.get("motherId") != null else null
	var gp := UIKit.hbox([_ped_cell(f.get("fatherId") if f != null else null), _ped_cell(f.get("motherId") if f != null else null),
		_ped_cell(m.get("fatherId") if m != null else null), _ped_cell(m.get("motherId") if m != null else null)], 4)
	# 컴퓨터: 아빠·엄마를 위쪽 조부모 두 쌍의 가운데에 오도록 간격 = 칸 + 8 (조부모 간격 4 기준)
	var pr := UIKit.hbox([_ped_cell(c.get("fatherId"), "아빠"), _ped_cell(c.get("motherId"), "엄마")], 8 if narrow else int(PED_SIDE) + 8)
	var me := HBoxContainer.new()
	me.add_child(UIKit.expand())
	var self_cell := _ped_cell(c["id"]) if narrow else _ped_square(c["id"], "", true)
	if narrow:
		self_cell.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		self_cell.custom_minimum_size = Vector2(72, 72)
		self_cell.add_theme_stylebox_override("panel", UIKit.sb("#f3f4e7", 10, 2, UIKit.GREEN, Vector4(3, 3, 3, 3)))
	me.add_child(self_cell)
	me.add_child(UIKit.expand())
	gp.alignment = BoxContainer.ALIGNMENT_CENTER
	pr.alignment = BoxContainer.ALIGNMENT_CENTER
	var tag := func(t: String) -> Control: return UIKit.badge(t, "#b08a5a")
	var ancestors := FamilyLinks.new()
	ancestors.pairs = 2
	var parents := FamilyLinks.new()
	if narrow:
		return UIKit.vbox([tag.call("조부모"),gp,ancestors,tag.call("부모"),pr,parents,tag.call("본인"),me],6)
	# 컴퓨터: 1세대는 조부모 줄 없이 부모·본인만
	var first_gen := int(c.get("generation", 1)) <= 1
	parents.link(pr.get_children(), [self_cell])
	var rows: Array = [tag.call("부모"),pr,parents,tag.call("본인"),me]
	if not first_gen:
		ancestors.link(gp.get_children(), pr.get_children())
		rows = [tag.call("조부모"),gp,ancestors] + rows
	var tree := UIKit.vbox(rows,6)
	if not fill: return tree
	# 내 고양이 창: 남는 높이 안에서 위아래 가운데
	tree.alignment = BoxContainer.ALIGNMENT_CENTER
	panel_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return tree


# ───── 돌봄 카드 (월드에서 고양이를 누르면) ─────
func _open_care(id: String) -> void:
	var voice = g.cat(id)
	audio.play("baby" if voice != null and Personality.growth_remaining(voice,g.now())>0 else "care")
	U["care"] = id
	if world.fx:
		world.fx.focus_cat(id, true)
	U["sel"] = id
	if narrow:
		U["open"] = false
	elif U["open"] and U["tab"] == "home":
		pass
	pop.visible = false
	render()


func _close_care() -> void:
	U["care"] = null
	render()


func _render_care_card() -> void:
	if world.fx and world.fx.cat_id != U["care"]:
		world.fx.focus_cat(U["care"], false)
	for ch in care_card.get_children():
		care_card.remove_child(ch)
		ch.queue_free()
	var c = g.cat(U["care"]) if U["care"] != null else null
	if c == null or g.source_of(c["id"]) != "mine" or U["busy"] or watching_id != null:
		U["care"] = null if c == null or g.source_of(c["id"]) != "mine" else U["care"]
		care_card.visible = false
		return
	var id: String = c["id"]
	var t := g.now()
	var gr := Personality.growth_remaining(c, t)
	_render_care_round(c, gr, t)
	call_deferred("_layout_care_card")

## 가로 화면 돌봄: 패널 없이 이름 리본 + 둥근 반투명 버튼 (Piece by Piece 오른쪽 원형 버튼처럼)
func _render_care_round(c: Dictionary, gr: float, t: float) -> void:
	var id: String = c["id"]
	care_card.add_theme_stylebox_override("panel", UIKit.paper_style(18))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	care_card.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	var portrait := TextureRect.new()
	portrait.texture = Thumbnails.get_portrait(c,128)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = Vector2(40,40)
	head.add_child(portrait)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 0)
	nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nv.add_child(UIKit.cat_tags(c, 10, 6, false))
	nv.add_child(UIKit.label("아기 · 성격 만드는 중" if gr > 0 else _personality_name(c), 10, UIKit.INK2, false, true))
	head.add_child(nv)
	head.add_child(UIKit.icon_button("close", _close_care, 24, UIKit.ROW, UIKit.INK))
	v.add_child(head)
	if gr > 0:
		var pill := PanelContainer.new()
		pill.add_theme_stylebox_override("panel", UIKit.sb(UIKit.YELLOW_BG, 99, 0, "#ffffff", Vector4(10, 1, 12, 2)))
		pill.add_child(UIKit.hbox([UIKit.icon("clock", 12, UIKit.INK), _countdown(float(c["birthTime"]) + Params.growth_ms(), "성장까지 ", "", 11, UIKit.INK)], 4))
		v.add_child(pill)
	_add_breed_timer(v,c)
	v.add_child(UIKit.divider())
	var acts := []
	if gr > 0:
		for a in Personality.CARE_ACTIONS:
			acts.append({"icon": CARE_ICON.get(a["id"], "paw"), "name": _short_care(a["name"]), "cd": Personality.care_cooldown(c, a["id"], t), "cb": (func(aid): return func(): _do_care(id, aid)).call(a["id"]), "sub": ""})
	for a in Wellbeing.comfort(c, t):
		if gr > 0 and a["id"] != "clean":
			continue
		acts.append({"icon": CARE_ICON.get(a["id"], "paw"), "name": _short_care(a["name"]), "cd": 0.0, "cb": (func(aid): return func(): _do_daily(id, aid)).call(a["id"]), "sub": "%d%%" % a["value"]})
	for a in acts:
		var cd: float = a["cd"]
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 32)
		var pad := Vector4(36, 3, 10, 3)
		var st := UIKit.sb(Color(0, 0, 0, 0), 99, 0, "#ffffff", pad)
		var hv := UIKit.sb(UIKit.YELLOW_BG, 99, 0, "#ffffff", pad)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("focus", st)
		b.add_theme_stylebox_override("hover", hv)
		b.add_theme_stylebox_override("pressed", hv)
		b.add_theme_stylebox_override("disabled", st)
		b.text = a["name"]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_override("font", Fonts.title())
		b.add_theme_font_size_override("font_size", 13)
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, Color(UIKit.INK))
		b.add_theme_color_override("font_disabled_color", Color(UIKit.INK2))
		b.disabled = cd > 0
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(a["cb"])
		var dot := Panel.new()
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.add_theme_stylebox_override("panel", UIKit.sb(UIKit.GREEN if cd <= 0 else "#d9cfbd", 99))
		dot.position = Vector2(6, 4)
		dot.size = Vector2(24, 24)
		var ic := UIKit.icon(a["icon"] if cd <= 0 else "clock", 14, "#ffffff")
		ic.position = Vector2(5, 5)
		ic.size = Vector2(14, 14)
		dot.add_child(ic)
		b.add_child(dot)
		var side := UIKit.label(UIKit.fmt(cd) if cd > 0 else a["sub"], 10, UIKit.INK2, false, false)
		side.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		b.add_child(side)
		b.resized.connect(func():
			side.size = Vector2(60, b.size.y)
			side.position = Vector2(b.size.x - 70, 0)
			side.vertical_alignment = VERTICAL_ALIGNMENT_CENTER)
		if cd > 0:
			cooldown_buttons.append({"button": b, "until": t + cd})
		v.add_child(b)
	v.add_child(UIKit.divider())
	if g.mine.has(id):
		var walking := world.activities.followers.has(id)
		v.add_child(UIKit.button("산책 그만하기" if walking else "산책가기", func(): world.activities.toggle_follow(id); _close_care(), "pale", true))
	var more := UIKit.button("상세 보기", func(): U["sel"] = id; U["homeMode"] = "detail"; _open_panel("home"), "pale", true)
	more.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(more)
	care_card.visible = true
	_layout_care_card()


func _short_care(name: String) -> String:
	return {"밥 채워 주기": "밥", "털실 놀이": "놀이", "쓰다듬기": "쓰담", "화장실 치우기": "청소", "털실로 놀아주기": "놀이",
		"먹이 주기": "먹이", "새 물건 보여주기": "새 물건", "가만히 두기": "가만히"}.get(name, name)


const CARE_ICON := {"feed": "bowl", "yarn": "yarn", "pet": "hand", "clean": "broom", "novel": "gift", "quiet": "moon"}


func _care_btn(icon_name: String, name: String, cooldown: float, cb: Callable) -> Button:
	var b := Button.new()
	b.text = name if cooldown <= 0 else UIKit.fmt(cooldown)
	b.icon = UIKit.icon_tex(icon_name if cooldown <= 0 else "clock")
	b.add_theme_constant_override("icon_max_width", 20)
	b.add_theme_constant_override("h_separation", 8)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var on := narrow
	if narrow:
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size = Vector2(0, 58)
	var pad := Vector4(10, 6, 10, 6)
	var st := UIKit.lip_style(UIKit.GREEN if on else "#fffaf0", UIKit.GREEN_D if on else "#e2cfac", 14, 2, UIKit.GREEN_D if on else UIKit.LINE, pad, 3)
	var hv := UIKit.lip_style(Color(UIKit.GREEN).lightened(0.035) if on else Color("#f0f2e3"), UIKit.GREEN_D if on else "#e2cfac", 14, 2, UIKit.GREEN_D if on else UIKit.GREEN, pad, 3)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	b.add_theme_stylebox_override("focus", st)
	b.add_theme_stylebox_override("disabled", UIKit.lip_style("#efe6d4", "#ddd0b6", 14, 2, "#ddd0b6", pad, 3))
	b.add_theme_font_override("font", Fonts.title())
	b.add_theme_font_size_override("font_size", 14)
	var col := Color.WHITE if on else Color(UIKit.INK)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, col)
	for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		b.add_theme_color_override(k, col)
	b.add_theme_color_override("font_disabled_color", Color(UIKit.INK2))
	b.add_theme_color_override("icon_disabled_color", Color(UIKit.INK2))
	b.disabled = cooldown > 0
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(cb)
	return b


func _layout_care_card() -> void:
	if not care_card.visible:
		return
	var vp := get_viewport_rect().size
	var width := minf(280,vp.x-24) if narrow else 224.0
	var content := care_card.get_child(0) as Control
	var height := content.get_combined_minimum_size().y+44
	care_card.size = Vector2(width,height)
	care_card.position = Vector2((vp.x-width)/2,vp.y-height-12) if narrow else Vector2(14,(vp.y-height)/2)



# ───── 작은 팝업: 수입 받기 · 우리 관리 ─────
var income_scroll := 0

func _keep_income_scroll(scroll: ScrollContainer, at: int) -> void:
	if at <= 0: return
	await get_tree().process_frame   # 목록 크기가 정해진 뒤에 내린 자리로
	if is_instance_valid(scroll): scroll.scroll_vertical = at

func _toggle_pop(kind: String) -> void:
	if U["busy"] or modal.visible:
		return
	if pop.visible and pop_kind == kind:
		pop.visible = false
		return
	pop_kind = kind
	pop.visible = true
	income_scroll = 0
	for ch in pop.get_children():
		pop.remove_child(ch)
		ch.queue_free()
	_render_pop()


func _render_pop() -> void:
	# 다시 그려도 수입 목록을 내린 자리 그대로 두기
	var kept := pop.find_children("*", "ScrollContainer", true, false)
	if not kept.is_empty(): income_scroll = kept[0].scroll_vertical
	for ch in pop.get_children():
		pop.remove_child(ch)
		ch.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation",12)
	pop.add_theme_stylebox_override("panel",UIKit.sb(Color.TRANSPARENT,0,0,UIKit.LINE,Vector4(24,32,24,28)) if pop_kind=="income" else UIKit.paper_style(18))
	pop.add_child(v)
	var x := UIKit.icon_button("×", func(): pop.visible = false, 22, Color(0, 0, 0, 0), UIKit.INK2, 12)
	if pop_kind == "income":
		# 건의 04: 지금 얼마를 버는지 — 고양이마다 얼굴·이름·등급·시간당 냥, 맨 아래 합계 (수입은 자동으로 모임)
		var tl := UIKit.label("우리 고양이 수입" if narrow else "내 고양이가 벌어온 냥",15,UIKit.INK,true,false)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(UIKit.hbox([UIKit.icon("coin",18), tl, x], 6))
		var cats: Array = g.my_cats()
		cats.sort_custom(func(a, b): return CatEngine.income_per_hour(a) > CatEngine.income_per_hour(b))
		var list := VBoxContainer.new()
		list.add_theme_constant_override("separation",6)
		for c in cats:
			var face := TextureRect.new()
			face.texture = Thumbnails.get_portrait(c,96)
			face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			face.custom_minimum_size = Vector2(40,40)
			# 등급은 이름 왼쪽, 이름은 크게
			var nm := UIKit.label(str(c["name"]),16,UIKit.INK,true,false)
			nm.clip_text = true
			nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			var gi := int(c["grade"])
			var grade := UIKit.badge(Params.GRADES[gi],Params.GRADE_COLORS[gi])
			grade.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var amt := UIKit.label("%s냥" % _comma(roundi(CatEngine.income_per_hour(c) / (60.0 if Params.exhibition else 1.0))),15,UIKit.INK,true,false)
			amt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			var row := PanelContainer.new()
			row.add_theme_stylebox_override("panel",UIKit.sb("#fbf3e3",12,0,"#ffffff",Vector4(8,4,12,4)))
			var tags := UIKit.cat_tags(c, 11, 8, false)
			tags.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var line := UIKit.hbox([face,tags,amt],8)
			line.alignment = BoxContainer.ALIGNMENT_BEGIN
			row.add_child(line)
			list.add_child(row)
		if cats.is_empty(): list.add_child(UIKit.center_label("아직 고양이가 없어요",12,UIKit.INK2,false))
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size.y = minf(cats.size()*58.0, 290.0)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
		v.add_child(scroll)
		_keep_income_scroll(scroll, income_scroll)
		var total_l := UIKit.label("합계 (%d마리)" % cats.size(),13,UIKit.INK2,true,false)
		total_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var total_box := PanelContainer.new()
		total_box.add_theme_stylebox_override("panel",UIKit.sb("#e7ebd2",12,0,"#ffffff",Vector4(12,8,12,8)))
		total_box.add_child(UIKit.hbox([total_l,UIKit.label(("분당 %s냥" % _comma(roundi(g.income_per_hour_total() / 60.0))) if Params.exhibition else ("시간당 %s냥" % _comma(roundi(g.income_per_hour_total()))),16,UIKit.GREEN_INK,true,false)],8))
		v.add_child(total_box)
	else:
		var pen := g.pen_status()
		var title := UIKit.label(g.player_display_name()+"의 집",17,UIKit.INK,true,false)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.clip_text = true
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		# 그림·아이콘 없이 깔끔하게: 제목 / 단계·마릿수 가운데 / 다음 정원 / 버튼
		v.add_child(UIKit.hbox([title,x],8))
		var level_badge := UIKit.badge("Lv.%d" % pen["level"],UIKit.GREEN)
		level_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(UIKit.vbox([level_badge,UIKit.center_label("%d / %d마리" % [pen["count"],pen["capacity"]],20,UIKit.INK,true)],6))
		if pen["next"] != null:
			var next: Dictionary = pen["next"]
			v.add_child(UIKit.box([UIKit.info_row("sprout","다음 정원","%d마리" % next["capacity"],12),UIKit.info_row("coin","확장 비용","%s냥" % _comma(next["cost"]),12)],UIKit.PANEL_2,UIKit.PANEL_2,14,0,10))
			v.add_child(UIKit.button("집 확장",func(): pop.visible = false; _act("upgradepen"),"leaf"))
		else: v.add_child(UIKit.center_label("최대 확장",14,UIKit.GREEN_INK,true))
		v.add_child(UIKit.button("확장 단계",func(): pop.visible = false; _show_pen_levels(),"pale",true))
	_layout_pop()


func _layout_pop() -> void:
	if is_instance_valid(income_paper): income_paper.visible = pop.visible and pop_kind=="income"
	if pop_kind == "pen" and not world.at_gate(3.8): pop.visible = false
	if not pop.visible:
		return
	var vp := get_viewport_rect().size
	var w := minf(268,vp.x-32) if pop_kind == "pen" else minf(300,vp.x-32)
	pop.size = Vector2(w, 0)
	pop.size = Vector2(w, pop.get_combined_minimum_size().y)
	if pop_kind == "income":
		income_paper.visible = true
		pop.position = Vector2(clampf(coins_btn.position.x + coins_btn.size.x - w, 8, vp.x - w - 8), coins_btn.position.y + coins_btn.size.y + 6)
	else:
		var p := Vector2(pen_anchor["x"] + 24, pen_anchor["y"] - pop.size.y * 0.5)
		pop.position = Vector2(clampf(p.x, 8, vp.x - w - 8), clampf(p.y, 56, vp.y - pop.size.y - 8))
	if pop_kind=="income":
		income_paper.position = pop.position
		income_paper.size = pop.size
		income_paper.queue_redraw()


# ───── 교배 (부모 선택) ─────
func _candidate_list(slot: String, src: String) -> Array:
	var need := "M" if slot == "father" else "F"
	var other = g.cat(U["breed"]["mother"] if slot == "father" else U["breed"]["father"])
	var t := g.now()
	var list: Array
	if src == "mine":
		list = g.my_cats()
	elif src == "shop":
		list = g.shop_cats()
	else:
		list = []
		for n in g.npcs:
			for id in n["cats"]:
				list.append(g.cat(id))
	var out := []
	for c in list:
		if c == null or c["sex"] != need:
			continue
		var reason := ""
		if c.get("personality") == null:
			reason = "성장 중"
		elif CatEngine.breed_cooldown_remaining(c,t) > 0:
			reason = "쉬는 중"
		elif other != null and CatEngine.is_forbidden_pair(c, other) != "":
			reason = "가족"
		out.append({"c": c, "reason": reason})
	return out


func _src_label(c: Dictionary) -> String:
	var s := g.source_of(c["id"])
	if s == "mine":
		return "내 고양이"
	if s == "shop":
		return "사랑방 · %d냥" % CatEngine.shop_breed_price(c)
	if s.begins_with("npc"):
		for n in g.npcs:
			if "npc:" + n["id"] == s:
				return n["name"] + "의 고양이"
	return ""


func _breed_view() -> void:
	panel_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	var B: Dictionary = U["breed"]
	var neighbor: String = B.get("neighbor","")
	if neighbor != "" and not B.get("pick_npc",false):
		var fixed = g.cat(B.get("neighborCat"))
		if fixed != null:
			B["npc_slot"] = "father" if fixed["sex"] == "M" else "mother"
			B[B["npc_slot"]] = fixed["id"]
			B["slot"] = "mother" if fixed["sex"] == "M" else "father"
		B["src"] = "mine"
	elif B["src"] == "npc": B["src"] = "mine"
	var f = g.cat(B["father"])
	var m = g.cat(B["mother"])
	_head("🐾", "부모 선택")
	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation",12)
	slots.alignment = BoxContainer.ALIGNMENT_CENTER
	slots.add_child(_slot("father", f, "아빠"))
	var heart := UIKit.button("",_confirm_breed,"leaf",true,f == null or m == null or g.check_breed(f,m) != "")
	heart.custom_minimum_size = Vector2(48,48)
	heart.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heart.add_theme_font_size_override("font_size",26)
	heart.tooltip_text = "교배하기"
	var heart_center := CenterContainer.new()
	heart_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heart.add_child(heart_center)
	heart_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	heart_center.add_child(UIKit.icon("heart",24,"#b5a78e" if heart.disabled else "#ffffff"))
	slots.add_child(heart)
	slots.add_child(_slot("mother", m, "엄마"))
	panel_head.add_child(slots)
	var pen := g.pen_status()
	if pen["count"] >= pen["capacity"]:
		var full := ClickCard.new().setup(UIKit.sb(UIKit.PEACH_BG, 12, 0, "#ffffff", Vector4(10, 6, 10, 6)), UIKit.sb("#fcd8c8", 12, 0, "#ffffff", Vector4(10, 6, 10, 6)))
		var fl := UIKit.label("⚠ 빈자리가 없어요 (%d/%d) · 눌러서 정리하기" % [pen["count"], pen["capacity"]], 11, UIKit.RED, true)
		full.add_child(fl)
		full.pressed.connect(_show_full_notice)
		panel_head.add_child(full)
	var msg := g.check_breed(f, m) if f != null and m != null else ""

	if msg != "":
		panel_head.add_child(UIKit.label(msg, 11, UIKit.RED))
	if neighbor != "":
		var gap := Control.new()
		gap.custom_minimum_size.y = 2
		panel_head.add_child(gap)
	if B.get("pick_npc",false):
		var owner_name := ""
		for owner in g.npcs:
			if owner["id"] == neighbor: owner_name = owner["name"]
		panel_head.add_child(UIKit.section(owner_name+"의 고양이"))
		var neighbors := []
		for owner in g.npcs:
			if owner["id"] != neighbor: continue
			for cat_id in owner["cats"]:
				var candidate = g.cat(cat_id)
				if candidate == null or candidate["sex"] != ("M" if B.get("npc_slot","father")=="father" else "F"): continue
				var selected_id: String = cat_id
				neighbors.append(_card(candidate,{"compact":true,"display":76,"padding":6,"on":func(): _choose_npc_parent(selected_id)}))
		panel_body.add_child(UIKit.grid_cols(neighbors,3,10))
		return
	panel_head.add_child(UIKit.section("%s가 될 고양이" % ("아빠" if B["slot"] == "father" else "엄마")))
	if neighbor != "":
		panel_head.add_child(UIKit.label("내 고양이",12,UIKit.INK2,true,false))
	else:
		panel_head.add_child(UIKit.folder_tabs([["mine","내 고양이"],["shop","사랑방"]],B["src"],func(k): B["src"]=k; render(),12))
	var list := _candidate_list(B["slot"], B["src"])
	var cards := []
	for e in list:
		var c: Dictionary = e["c"]
		var id: String = c["id"]
		var price := CatEngine.shop_breed_price(c) if B["src"]=="shop" else CatEngine.sell_price(c)
		var price_badge := UIKit.badge("%d냥" % price,"#d5a847")
		cards.append(_card(c, {"compact": true, "display": 62 if CatEngine.breed_cooldown_remaining(c,g.now())>0 else 76, "padding": 6, "dis": e["reason"] != "", "sel": id == B[B["slot"]], "corner_node": price_badge, "on": func():
			B[B["slot"]] = id
			if B["mother" if B["slot"] == "father" else "father"] == null:
				B["slot"] = "mother" if B["slot"] == "father" else "father"
			render()}))
	if list.is_empty():
		panel_body.add_child(UIKit.center_label("함께할 수 있는 고양이가 없어요.", 11, UIKit.INK2))
	else:
		panel_body.add_child(_fixed_parent_grid(cards))
	if B["src"] == "shop" and neighbor == "":
		# 맨 아래: 사랑방 고양이를 모두 보내고 새 고양이로 채우기
		panel_body.add_child(UIKit.button("새로 불러오기 · %d냥" % Params.shop_reroll_cost(), func():
			var err := g.reroll_shop()
			if err != "":
				toast(err)
				return
			for key in ["father", "mother"]:
				if B[key] != null and g.cat(B[key]) == null: B[key] = null
			audio.play("buy")
			_sync_world()
			# 새 고양이들은 맨 위부터 보이게
			panel_scroll.scroll_vertical = 0
			saved_scrolls[_scroll_key()] = 0
			render(), "sage"))



func _fixed_parent_grid(cards: Array) -> Control:
	var cells := []
	for card in cards:
		# The grid measures only this fixed cell, never portrait/name/grade widths.
		var cell := Control.new()
		cell.custom_minimum_size = Vector2(0,120)
		cell.resized.connect(func(): cell.custom_minimum_size.y = roundf(cell.size.x))
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(card)
		card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cells.append(cell)
	while cells.size()%3 != 0:
		var empty := Control.new()
		empty.custom_minimum_size = Vector2(0,120)
		empty.resized.connect(func(): empty.custom_minimum_size.y = roundf(empty.size.x))
		empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cells.append(empty)
	return UIKit.grid_cols(cells,3,10)


func _clear_parent(key: String) -> void:
	var B: Dictionary = U["breed"]
	var old = g.cat(B[key])
	B[key] = null
	B["slot"] = key
	if B.get("neighbor","")!="" and key==B.get("npc_slot",""):
		B["neighborCat"] = null
		B["pick_npc"] = true
	elif B.get("neighbor","")!="":
		B["pick_npc"] = false
	render()

func _choose_npc_parent(id: String) -> void:
	var cat = g.cat(id)
	if cat == null: return
	var B: Dictionary = U["breed"]
	if B.get("neighbor","")!="" and g.source_of(id)!="npc:"+B["neighbor"]: return
	B["pick_npc"] = false
	B["neighbor"] = g.source_of(id).substr(4)
	B["neighborCat"] = id
	var key := "father" if cat["sex"]=="M" else "mother"
	B["npc_slot"] = key
	B[key] = id
	B["slot"] = "mother" if key=="father" else "father"
	B["src"] = "mine"
	render()


func _slot(key: String, c, title: String) -> Control:
	var B: Dictionary = U["breed"]
	var on: bool = B["slot"] == key
	var st := UIKit.sb("#f3f4e7" if on else "#fffdf7", 999, 2, UIKit.GREEN if on else UIKit.LINE, Vector4(6, 6, 6, 6))
	if c == null:
		st.border_color = Color(UIKit.GREEN) if on else Color("#dccfb5")
	var card := ClickCard.new().setup(st, st)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.custom_minimum_size = Vector2(140,140)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if c != null:
		var cc := CenterContainer.new()
		cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cc.add_child(_portrait(c,82,true))
		v.add_child(cc)
		v.add_child(UIKit.cat_tags(c, 9, 4, true, false))   # 부모 자리: 아빠·엄마 표시가 있으니 성별은 빼고 이름·등급만
	else:
		v.add_child(UIKit.icon("cat",32,"#b4be84"))
		v.add_child(UIKit.center_label("선택하기", 11, UIKit.INK2, true))
	card.add_child(v)
	if c != null:
		var dismiss := UIKit.button("×",func(): _clear_parent(key),"pale",true)
		dismiss.custom_minimum_size = Vector2(24,24)
		dismiss.size_flags_horizontal = Control.SIZE_SHRINK_END
		dismiss.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		dismiss.modulate.a = 0
		card.add_child(dismiss)
		card.mouse_entered.connect(func(): dismiss.modulate.a=1)
		card.mouse_exited.connect(func(): if not dismiss.is_hovered(): dismiss.modulate.a=0)
		dismiss.mouse_entered.connect(func(): dismiss.modulate.a=1)
		dismiss.mouse_exited.connect(func(): dismiss.modulate.a=0)
	card.pressed.connect(func():
		B["slot"] = key
		if B.get("neighbor","")!="": B["pick_npc"] = key==B.get("npc_slot","")
		render())
	var contents: Array = []
	if B.get("neighbor","") != "":
		var source_title := "내 고양이"
		if key==B.get("npc_slot",""):
			for owner in g.npcs:
				if owner["id"]==B["neighbor"]: source_title = owner["name"]+"의 고양이"
		contents.append(UIKit.center_label(source_title,11,UIKit.INK2))
	contents.append(card)
	contents.append(UIKit.tab_pill(title,UIKit.GREEN if key == "father" else "#bcc795"))
	var wrapper := UIKit.vbox(contents,5)
	wrapper.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return wrapper


func _confirm_breed() -> void:
	if not world.near_zone(_breeding_zone()):
		_navigate(_breeding_zone())
		return
	var B: Dictionary = U["breed"]
	var f = g.cat(B["father"])
	var m = g.cat(B["mother"])
	if f == null or m == null:
		return
	var blocked := g.check_breed(f,m)
	if blocked != "": toast(blocked); return
	var pen := g.pen_status()
	if pen["count"] >= pen["capacity"]:
		_show_full_notice()
		return
	var cost := g.breed_cost(f, m)
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 10)
	for e in [[f, "아빠", UIKit.GREEN], [m, "엄마", "#bcc795"]]:
		var col := UIKit.vbox([UIKit.tab_pill(e[1], e[2]), _portrait(e[0],76,true), UIKit.cat_tags(e[0], 10, 5, true, false)], 4)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var frame := PanelContainer.new()
		frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		frame.add_theme_stylebox_override("panel",UIKit.sb("#fff9eb",999,1,UIKit.LINE,Vector4(12,14,12,12)))
		frame.add_child(col)
		frame.custom_minimum_size = Vector2(160,160)
		pair.add_child(frame)

	var btns := UIKit.pair(UIKit.button("취소", _close_modal, "gray"), UIKit.button("교배하기", func(): _close_modal(); _run_breed(), "leaf", false, g.coins < cost))
	modal_width = 390
	_open_modal([_modal_head("🐾", "교배 확인"), UIKit.center_label("선택한 두 고양이로 교배를 진행할까요?", 11, UIKit.INK2), pair, btns])


func _open_owned_first() -> void:
	_close_modal()
	U["homeMode"] = "list"
	for key in saved_scrolls.keys():
		if str(key).begins_with("home|list|"): saved_scrolls.erase(key)
	scroll_view = ""
	_open_panel("home")
	panel_scroll.scroll_vertical = 0


func _show_full_notice() -> void:
	# 집 관리 팝업(○○의 집)과 같은 배치: 제목 / 단계·마릿수 / 다음 정원·비용 / 집 확장 / 내 고양이
	var pen := g.pen_status()
	modal_width = 340
	_modal_head(NO_ICON, g.player_display_name()+"의 집")   # 제목은 닫기 버튼과 같은 줄에
	var level_badge := UIKit.badge("Lv.%d" % pen["level"],UIKit.GREEN)
	level_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var items: Array = [UIKit.vbox([level_badge,UIKit.center_label("%d / %d마리" % [pen["count"],pen["capacity"]],20,UIKit.INK,true),UIKit.center_label("빈자리가 없어요",12,"#c0603f",true)],6)]
	if pen["next"] != null:
		var next: Dictionary = pen["next"]
		items.append(UIKit.box([UIKit.info_row("sprout","다음 정원","%d마리" % next["capacity"],12),UIKit.info_row("coin","확장 비용","%s냥" % _comma(next["cost"]),12)],UIKit.PANEL_2,UIKit.PANEL_2,14,0,10))
		items.append(UIKit.button("집 확장",func(): _close_modal(); _act("upgradepen"),"leaf"))
	else:
		items.append(UIKit.center_label("최대 확장",14,UIKit.GREEN_INK,true))
	items.append(UIKit.button("내 고양이",_open_owned_first,"pale"))
	_open_modal(items)


func _start_breed_challenge(retry := false) -> void:
	var B: Dictionary = U["breed"]
	var attempt := g.begin_breed_challenge(B["father"],B["mother"],retry)
	if attempt.has("error"):
		if is_instance_valid(breed_challenge): _end_breed_challenge(true)
		toast(attempt["error"])
		return
	if is_instance_valid(breed_challenge):
		remove_child(breed_challenge)
		breed_challenge.queue_free()
	U["busy"] = true
	U["care"] = null
	_close_care()
	world.cancel_journey()
	world.keys.clear()
	stick_release()
	world.enabled = false
	world.suspended = true
	hud.visible = false
	pop.visible = false
	breed_challenge = BreedChallengeView.new().setup(attempt["sim"],g.cat(B["father"]),g.cat(B["mother"]),g.cat(attempt["target"]),mobile_forced or narrow)
	breed_challenge.cancelled.connect(func(): _end_breed_challenge(true))
	breed_challenge.retry_base_cost = g.breed_cost(g.cat(B["father"]),g.cat(B["mother"]))
	breed_challenge.retry_cost = ceili(breed_challenge.retry_base_cost/2.0)
	breed_challenge.retry_requested.connect(func(): _start_breed_challenge(true))
	breed_challenge.succeeded.connect(func():
		_end_breed_challenge(false)
		_run_breed())
	add_child(breed_challenge)


func _end_breed_challenge(cancelled: bool) -> void:
	if cancelled: g.cancel_breed_challenge()
	if is_instance_valid(breed_challenge):
		remove_child(breed_challenge)
		breed_challenge.queue_free()
	breed_challenge = null
	U["busy"] = false
	world.enabled = true
	world.suspended = false
	render()


func _run_breed() -> void:
	if U["busy"]:
		return
	if not world.near_zone(_breeding_zone()):
		_navigate(_breeding_zone())
		return
	var B: Dictionary = U["breed"]
	var f = g.cat(B["father"])
	var m = g.cat(B["mother"])
	if f == null or m == null:
		g.cancel_breed_challenge()
		toast("고양이 목록이 바뀌었어요. 부모 고양이를 다시 골라 주세요")
		return
	if g.requires_breed_challenge(B["father"],B["mother"]) and not g.breed_challenge_passed(B["father"],B["mother"]):
		_start_breed_challenge()
		return
	var r := g.do_breed(B["father"], B["mother"])
	if r.has("error"):
		toast(r["error"])
		return
	audio.duck_for_breeding(true)
	U["busy"] = true
	U["care"] = null
	pop.visible = false
	world.enabled = false
	world.suspended = true
	U["open"] = false
	render()
	breed_overlay.visible = true
	breed_stage.play_breed(f, m, r["kitten"])
	await breed_stage.finished
	audio.duck_for_breeding(false)
	breed_overlay.visible = false
	U["busy"] = false
	world.enabled = true
	world.suspended = false
	B["father"] = null
	B["mother"] = null
	B["slot"] = "father"
	U["sel"] = r["kitten"]["id"]
	U["tab"] = "home"
	U["homeMode"] = "list"
	render()
	_show_result(r, breed_stage.kitten_cued())


## 새 가족 (+ 새 도감이면 보상)
func _show_result(r: Dictionary, kitten_cried := false) -> void:
	if recommended_cat in [r["father"]["id"],r["mother"]["id"]]:
		recommended_cat = ""
		recommended_owner = ""
	if not kitten_cried: audio.play("birth")
	var k: Dictionary = r["kitten"]
	var pen := g.pen_status()
	var items := [_modal_head("🐱", "새 가족이 태어났어요")]
	var stage := PanelContainer.new()
	stage.add_theme_stylebox_override("panel", UIKit.sb(UIKit.PANEL_2, 18, 0, "#ffffff", Vector4(8, 8, 8, 8)))
	var sc := CenterContainer.new()
	var grade_badge := CenterContainer.new()
	grade_badge.add_child(UIKit.cat_tags(k, 12, 8))
	sc.add_child(UIKit.vbox([UIKit.thumb(k,256,132),grade_badge],4))
	stage.add_child(sc)
	var stamp := UIKit.icon("stamp", 46)
	stamp.size_flags_horizontal = Control.SIZE_SHRINK_END
	stamp.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	stage.add_child(stamp)
	items.append(stage)
	items.append(UIKit.center_label("이름을 지어 주세요", 14, UIKit.INK, true))
	var name_input := HangulImeFix.attach(LineEdit.new())
	name_input.text = k["name"]
	name_input.placeholder_text = "이름 · 1~12자"
	name_input.max_length = 12
	name_input.custom_minimum_size.y = 44
	name_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	items.append(name_input)
	var name_error := UIKit.center_label("", 11, UIKit.RED)
	name_error.visible = false
	items.append(name_error)
	var par := HBoxContainer.new()
	par.alignment = BoxContainer.ALIGNMENT_CENTER
	par.add_theme_constant_override("separation", 6)
	par.add_child(UIKit.label("부모", 11, UIKit.INK2, true, false))
	par.add_child(UIKit.thumb(r["father"], 96, 30))
	par.add_child(UIKit.label("×", 12, UIKit.INK2, true, false))
	par.add_child(UIKit.thumb(r["mother"], 96, 30))
	items.append(par)
	if r["reward"]:
		audio.play("discover")
		var rw := PanelContainer.new()
		rw.add_theme_stylebox_override("panel", UIKit.sb(UIKit.YELLOW_BG, 99, 0, "#ffffff", Vector4(14, 3, 16, 3)))
		rw.add_child(UIKit.hbox([UIKit.icon("book", 14, UIKit.INK), UIKit.label("새 도감 등록!", 12, UIKit.INK, true, false), UIKit.icon("coin", 14), UIKit.label("+%d냥" % r["reward"], 12, UIKit.INK, true, false)], 6))
		rw.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		items.append(rw)
	if pen["over"] > 0:
		items.append(UIKit.center_label("정원을 %d마리 초과했어요. 보내거나 확장해야 추가 교배할 수 있어요." % pen["over"], 11, UIKit.RED, true))
	var kid: String = k["id"]
	var accept_name := func():
		var error := g.rename_cat(kid, name_input.text)
		if error != "":
			name_error.text = error
			name_error.visible = true
			name_input.grab_focus()
			return
		_close_modal()
		render()
		_open_care(kid)
	var go := UIKit.button("이름 저장하고 만나기", accept_name, "leaf")
	name_input.text_submitted.connect(func(_text): accept_name.call())
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	items.append(go)
	modal_width = 360
	await _open_modal(items)
	# 축하: 창 위로 별 스티커가 톡톡
	var c := modal_dialog.position + Vector2(modal_dialog.size.x / 2, 120)
	FxBurst.spawn(click_layer, c, {"stars": 12, "spread": 140, "star_size": 18, "life": 1.1})


func _dex_view() -> void:
	var tot := g.dex_totals()
	var total_kinds: int = DexCatalogue.keys().size()
	if U["dexSel"] != null and g.cat(U["dexSel"]) != null:
		_dex_detail(g.cat(U["dexSel"]))
		return
	U["dexSel"] = null
	var keys := g.dex.keys()
	var entries := DexCatalogue.entries(g)
	U["dexSearch"] = ""   # 도감 검색 기능은 없앴다
	var filtered: bool = not (U["dexGrade"] is int and U["dexGrade"] == -1)
	if U["dexGrade"] is int and U["dexGrade"] >= 0:
		entries = entries.filter(func(e): return not e["costume"] and e["grade"] == U["dexGrade"])
	if U["dexGrade"] is String and U["dexGrade"] == "S":
		entries = entries.filter(func(e): return e["costume"])
	var shown := entries
	panel_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	_head("📖", "고양이 도감")
	var chips := [UIKit.chip("전체", U["dexGrade"] is int and U["dexGrade"] == -1, func(): U["dexGrade"] = -1; U["dexPage"] = 1; render())]
	for i in Params.GRADES.size():
		var gi := i
		var grade_chip := UIKit.chip(Params.GRADES[i], U["dexGrade"] is int and U["dexGrade"] == i, func(): U["dexGrade"] = gi; U["dexPage"] = 1; render())
		if not narrow: _grade_chip_colors(grade_chip, i, U["dexGrade"] is int and U["dexGrade"] == i)
		chips.append(grade_chip)

	var special_chip := UIKit.chip("스페셜",U["dexGrade"] is String and U["dexGrade"] == "S",func(): U["dexGrade"] = "S"; U["dexPage"] = 1; render())
	special_chip.add_theme_stylebox_override("normal",UIKit.sb("#d9b48b" if U["dexGrade"] is String else "#efd5bb",99,0,UIKit.LINE,Vector4(10,3,10,3)))
	if narrow:
		chips.append(special_chip)
		panel_head.add_child(UIKit.row(chips, 4))
	else:
		# 등급 필은 왼쪽, 스페셜 필은 오른쪽 끝
		var push := Control.new()
		push.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		push.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel_head.add_child(UIKit.hbox(chips + [push, special_chip], 4))
	var discovered: int = entries.filter(func(e): return e["known"]).size()
	panel_head.add_child(UIKit.label("발견 %d / %d종" % [discovered,entries.size()],11,UIKit.INK2,true))
	if entries.is_empty() and filtered:
		panel_body.add_child(UIKit.vbox([UIKit.illustration("discovery-notes",132,106), UIKit.center_label("아직 발견하지 못했어요",15,UIKit.INK,true),UIKit.label("등급을 바꿔 다른 기록을 찾아보세요.",12,UIKit.INK2),
			UIKit.button("▽  필터 초기화", func(): U["dexGrade"] = -1; U["dexSearch"] = ""; U["dexPage"] = 1; render(), "leaf")], 6))
	else:
		var cols := 2 if narrow else 5
		dex_icon_size = 72
		var cards := []
		for entry in shown: cards.append(_dex_catalogue_tile(entry))
		while cards.size()%cols!=0:
			var spacer := Control.new()
			spacer.custom_minimum_size.x = 84
			spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cards.append(spacer)
		panel_body.add_child(UIKit.grid_cols(cards, cols, 8 if not narrow else 12))

	var prog := HBoxContainer.new()
	prog.add_theme_constant_override("separation", 8)
	prog.add_child(UIKit.ilabel("📖 도감 달성도",11,UIKit.INK))
	prog.add_child(UIKit.bar(float(discovered) / maxf(1, entries.size()), 8))
	prog.add_child(UIKit.label("%d / %d종" % [discovered, entries.size()], 10, UIKit.INK2, true, false))
	prog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prog.tooltip_text = "일반 외형 %d/15 · 미시컬 %d/4 · 스페셜 의상 %d/%d" % [tot["normal"],tot["special"],tot["costumes"],Genetics.COSTUMES.size()]
	var footer := [prog]
	footer.append(UIKit.button("🧪 실험실", _open_lab, "pale", true))
	panel_footer.add_child(UIKit.hbox(footer,8))
	panel_footer.visible = true


## 도감 등급 필: 고양이 정보의 등급 필(UIKit.cat_tags)과 같은 색. 고른 등급은 진하게 + 테두리
func _grade_chip_colors(chip: Button, gi: int, on: bool) -> void:
	var col := Color(Params.GRADE_COLORS[gi])
	var st := UIKit.sb(col.lerp(Color("#fff8ea"), 0.35 if on else 0.7), 99, 2, col.darkened(0.15) if on else col.lerp(Color("#fff8ea"), 0.7), Vector4(10, 1, 10, 1))
	for k in ["normal", "hover", "pressed", "focus"]:
		chip.add_theme_stylebox_override(k, st)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		chip.add_theme_color_override(k, col.darkened(0.45 if on else 0.3))


func _dex_catalogue_tile(entry: Dictionary) -> Control:
	var cat: Dictionary = entry["c"]
	var style := UIKit.sb("#fff5df" if entry["known"] else UIKit.PANEL_2,18,1,UIKit.LINE,Vector4(6,4,6,5))
	var card := ClickCard.new().setup(style,style)
	card.set_meta("dex_key",entry["k"])
	card.set_meta("discovered",entry["known"])
	var image := _portrait(cat,72 if narrow else dex_icon_size,not entry["costume"])
	if not entry["known"]:
		var gray := ShaderMaterial.new()
		gray.shader = preload("res://shaders/undiscovered.gdshader")
		image.material = gray
	var caption := UIKit.center_label(entry["label"] if entry["known"] else "미발견",11,UIKit.INK if entry["known"] else UIKit.INK2,true)
	caption.autowrap_mode = TextServer.AUTOWRAP_OFF
	caption.clip_text = true
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.tooltip_text = entry["label"] if entry["known"] else "아직 발견하지 못한 고양이"
	var content := UIKit.vbox([image,caption],4)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(content)
	if entry["known"]:
		card.pressed.connect(func(): U["dexSel"] = cat["id"]; render())
	return card

func _dex_detail(c: Dictionary) -> void:
	_head("", "도감 상세", func(): U["dexSel"] = null; render())
	var big := CenterContainer.new()
	big.add_child(UIKit.thumb_bg(c,256,152,22))
	panel_body.add_child(big)
	panel_body.add_child(UIKit.rich("[center][b]%s[/b][/center]" % CatEngine.phenotype_name(c), 16))
	var done := PanelContainer.new()
	done.add_theme_stylebox_override("panel", UIKit.sb("#eff1df", 99, 0, "#ffffff", Vector4(10, 1, 10, 1)))
	done.add_child(UIKit.ilabel("✔ 발견 완료",12,UIKit.GREEN_INK))
	done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel_body.add_child(done)
	var feats := UIKit.row(([] if _mythic(c) else [UIKit.chip(_coat_text(c)), UIKit.chip(_pattern_text(c))]) + [_badge(c)] + _tags(c), 4)
	feats.alignment = FlowContainer.ALIGNMENT_CENTER
	panel_body.add_child(UIKit.section("털 특징"))
	panel_body.add_child(feats)
	panel_body.add_child(UIKit.info_row("", "대표 고양이", "%s (%s)" % [c["name"], _src_label(c) if _src_label(c) != "" else "기록"], 11))
	panel_body.add_child(UIKit.button("자세히 보기", func(): _show_detail(c["id"], true), "gray", true))


# ───── 사랑방 (교배 상대 · 보내기) ─────
func _shop_view() -> void:
	if U["shopMode"] == "buy" and U["shopSel"] != null and g.cat(U["shopSel"]) != null and g.source_of(U["shopSel"]) == "shop":
		_shop_detail(g.cat(U["shopSel"]))
		return
	U["shopSel"] = null
	_head("🏪", "사랑방")
	panel_head.add_child(UIKit.segmented([["buy", "🐱 교배 상대"], ["sell", "🏷 보내기"]], U["shopMode"], func(k): U["shopMode"] = k; render()))
	if U["shopMode"] == "buy":
		var line := UIKit.hbox([UIKit.expand(), UIKit.label("🔄 목록 갱신", 10, UIKit.INK2, true, false), _countdown(g.shop_refresh_at, "", "", 10, UIKit.INK), UIKit.expand()], 5)
		panel_body.add_child(line)
		var cards := []
		for c in g.shop_cats():
			var id: String = c["id"]
			cards.append(_card(c, {"meta": "🪙 %d냥" % CatEngine.shop_breed_price(c), "meta_title": true, "show_grade": true, "meta_color": UIKit.INK, "on": func(): U["shopSel"] = id; render()}))
		panel_body.add_child(UIKit.grid_cols(cards, 2, 14))
		panel_body.add_child(UIKit.hint("태어난 아기는 우리집으로 와요. 교배 상대는 6시간마다 새로 만나요."))
	else:
		panel_body.add_child(UIKit.center_label("함께할 가족을 천천히 골라 주세요", 12, UIKit.INK2))
		var cards := []
		for c in g.my_cats():
			var id2: String = c["id"]
			var meta := UIKit.vbox([UIKit.center_label("🪙 %d냥" % CatEngine.sell_price(c), 11, UIKit.INK, true), UIKit.center_label("📈 " + Params.income_short(CatEngine.income_per_hour(c)), 9, UIKit.INK2)], 0)
			cards.append(_card(c, {"compact": true, "show_name": true, "sel": U["sellSel"] == id2, "meta_node": meta, "on": func(): U["sellSel"] = id2; render()}))
		panel_body.add_child(UIKit.grid_cols(cards, 2, 14))
		var s = g.cat(U["sellSel"]) if U["sellSel"] != null else null
		if s != null and g.source_of(s["id"]) == "mine":
			var sid: String = s["id"]
			var identity := UIKit.vbox([UIKit.cat_tags(s, 11, 7, false),UIKit.label(CatEngine.SPECIALS[s["special"]] if _mythic(s) else "%s · %s" % [_coat_text(s),_pattern_text(s)],11,UIKit.INK2)],5)
			identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var summary := UIKit.hbox([UIKit.thumb(s,96,50),identity],12)
			var price := UIKit.vbox([UIKit.label("%d냥" % CatEngine.sell_price(s),15,UIKit.INK,true),UIKit.label("수입 " + Params.income_short(CatEngine.income_per_hour(s)),10,UIKit.INK2)],4)
			price.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var action := UIKit.button("🏷 보내기",func(): _sell(sid),"peach")
			action.custom_minimum_size.x = 110
			var prev := UIKit.box([summary,UIKit.hbox([price,action],14)],"#ffffff",UIKit.LINE,14,1,16)
			panel_footer.add_child(prev)
			panel_footer.visible = true



func _shop_detail(c: Dictionary) -> void:
	var id: String = c["id"]
	_head("🏪", "교배 상대 상세", func(): U["shopSel"] = null; render())
	var top: BoxContainer = VBoxContainer.new() if narrow else HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.add_child(UIKit.thumb_bg(c,192,120 if narrow else 100,14))
	var right := UIKit.vbox([UIKit.cat_tags(c, 12, 9, false), UIKit.row(_tags(c), 4)] + _coat_info_rows(c), 4)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(right)
	panel_body.add_child(top)
	panel_body.add_child(UIKit.box([UIKit.label("🔒 유전자 정보", 11, UIKit.INK, true), UIKit.hint("내 고양이만 확인할 수 있어요%s" % (" · 숨은 열성 보인자 %d개 (가격에 반영)" % c["carriers"] if c["carriers"] else ""))], UIKit.PANEL_2, UIKit.PANEL_2, 12, 0, 8))
	var cost := UIKit.box([UIKit.center_label("교배 비용", 10, UIKit.INK2), UIKit.center_label("🪙 %d냥" % CatEngine.shop_breed_price(c), 15, UIKit.INK, true)], "#ffffff", UIKit.LINE, 12, 1, 6)
	var pick := UIKit.button("💞  교배 상대 선택", func():
		var B: Dictionary = U["breed"]
		B["father" if c["sex"] == "M" else "mother"] = id
		B["slot"] = "mother" if c["sex"] == "M" else "father"
		B["src"] = "mine"
		U["shopSel"] = null
		toast("%s을(를) 교배 상대로 골랐어요. 사랑방에서 마저 골라 주세요" % c["name"])
		_goto_tab("breed"), "leaf")
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel_body.add_child(UIKit.vbox([cost,pick],12) if narrow else UIKit.hbox([cost,pick],14))


# ───── 이웃 방문 ─────
func _npc_index(npc_id) -> int:
	for i in g.npcs.size():
		if g.npcs[i]["id"] == npc_id:
			return i
	return 0


## 이웃 이름표 아래 한마디 (이웃 id → 글)
const NPC_STATUS := {"n1": "진짜 너무너무 자고 싶다...", "n2": "침대밖은 위험해", "n3": "와 종강!", "n4": "다들 종강하시고 좋은 연말되세요"}

func _npc_view() -> void:
	panel_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var n: Dictionary = g.npcs[_npc_index(U["npc"])] if U["npc"] != null else g.npcs[0]
	var nid: String = n["id"]
	_head("", "이웃 방문")
	var face := PanelContainer.new()
	face.add_theme_stylebox_override("panel", UIKit.sb(UIKit.PANEL_2, 18, 0, "#ffffff", Vector4(2, 2, 2, 0)))
	face.add_child(UIKit.npc_portrait(_npc_index(nid), 192, 64 if narrow else 60))
	var name_pill := UIKit.banner(n["name"],"",14)
	name_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_pill.custom_minimum_size.x = 90
	for label_node in name_pill.find_children("*","Label",true,false):
		label_node.clip_text = true
		label_node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label_node.tooltip_text = n["name"]
	var talk := UIKit.vbox([name_pill],5)
	var status: String = NPC_STATUS.get(nid, "")
	if status != "":
		# 이웃 한마디: 이름표 아래 작게
		var status_label := UIKit.label(status, 12, UIKit.INK2, false, true)
		var status_box := MarginContainer.new()
		status_box.add_theme_constant_override("margin_left", 10)
		status_box.add_child(status_label)
		talk.add_child(status_box)
	talk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	talk.alignment = BoxContainer.ALIGNMENT_CENTER
	panel_head.add_child(UIKit.hbox([face, talk], 10))
	if U["npcSel"] == null or not (U["npcSel"] in n["cats"]):
		U["npcSel"] = n["cats"][0] if not n["cats"].is_empty() else null
	var cards := []
	for id in n["cats"]:
		var c = g.cat(id)
		if c == null:
			continue
		var cid: String = id
		cards.append(_card(c, {"compact": true, "display": 84 if narrow else 82, "padding":8, "sel": cid == U["npcSel"], "recommended": cid == recommended_cat and n["id"] == recommended_owner, "on": func(): U["npcSel"] = cid; render()}))
	var owner_label := MarginContainer.new()   # 테두리에서 조금 떨어지게
	owner_label.add_theme_constant_override("margin_left", 6)
	owner_label.add_theme_constant_override("margin_top", 3)
	owner_label.add_child(UIKit.label("%s의 고양이" % n["name"], 11, UIKit.INK2, true))
	var cat_list := UIKit.box([owner_label, UIKit.grid_cols(cards,2,12)], UIKit.PANEL_2, UIKit.PANEL_2, 14, 0, 8 if narrow else 5)
	cat_list.name = "NeighborCats"
	panel_body.add_child(cat_list)
	var sel = g.cat(U["npcSel"]) if U["npcSel"] != null else null
	if sel != null:
		var sid: String = sel["id"]
		var info := UIKit.vbox([UIKit.cat_tags(sel, 11, 8, false), UIKit.label(_desc(sel), 11, UIKit.INK2, false, true)], 2)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel_footer.add_child(UIKit.hbox([UIKit.thumb(sel,96,40 if narrow else 32),info],10))
		panel_footer.visible = true
		var breed_action := UIKit.button("💗 교배" if get_viewport_rect().size.x < 350 else "💗 교배 신청",func(): _npc_breed(sid),"gray")
		breed_action.tooltip_text = "이 고양이와 교배 신청"
		var detail_action := UIKit.button("자세히 보기", func(): _show_detail(sid, true), "pale", true)
		if narrow:
			panel_footer.add_child(breed_action)
			panel_footer.add_child(detail_action)
		else:
			var actions := UIKit.pair(breed_action,detail_action)
			actions.name = "NeighborActions"
			panel_footer.add_child(actions)


# ───────────────────────── 모달 ─────────────────────────
func show_player_name_prompt() -> void:
	choosing_player_name = true
	var input := HangulImeFix.attach(LineEdit.new())
	input.placeholder_text = "이름을 알려주세요 (1~12자)"
	input.max_length = 12
	input.custom_minimum_size.y = 52
	input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	input.add_theme_font_override("font",Fonts.title())
	input.add_theme_font_size_override("font_size",18)
	input.add_theme_stylebox_override("normal",UIKit.sb("#ffffff",14,2,UIKit.LINE,Vector4(14,8,14,8)))
	input.add_theme_stylebox_override("focus",UIKit.sb("#ffffff",14,2,UIKit.GREEN,Vector4(14,8,14,8)))
	var error_label := UIKit.center_label("",13,UIKit.RED)
	error_label.visible = false
	var confirm := func():
		var error := g.set_player_name(input.text)
		if error != "":
			error_label.text = error
			error_label.visible = true
			return
		choosing_player_name = false
		_close_modal()
		render()
	input.text_submitted.connect(func(_text): confirm.call())
	modal_width = 340
	var enter := UIKit.button("마을에 들어가기",confirm,"leaf")
	enter.custom_minimum_size.y = 48
	enter.add_theme_font_size_override("font_size",16)
	_modal_head(NO_ICON,"",false)
	for ch in modal_banner.get_children():
		modal_banner.remove_child(ch)
		ch.queue_free()
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(make_logo(64))
	modal_banner.add_child(head)
	_open_modal([input,error_label,enter])
	input.call_deferred("grab_focus")


func _restore_modal_scroll(key: String,revision: int) -> void:
	for frame in 4: await get_tree().process_frame
	if revision != modal_scroll_revision: return
	modal_scroll.scroll_vertical = modal_scroll_memory.get(key,0)
	modal_scroll_restoring = false


func _open_modal(items: Array, at_person := false) -> void:
	if not modal_scroll_restoring and modal_scroll_view!="": modal_scroll_memory[modal_scroll_view] = modal_scroll.scroll_vertical
	modal_scroll_view = modal_pending_title
	modal_pending_title = ""
	modal_scroll_revision += 1
	var revision := modal_scroll_revision
	modal_scroll_restoring = true
	modal.set_meta("at_person",at_person)
	pending_confirm = Callable()
	stick_release()
	world.keys = {}
	world.cancel_journey()
	pop.visible = false
	if not modal_banner_set:
		for ch in modal_banner.get_children():
			modal_banner.remove_child(ch)
			ch.queue_free()
		modal_has_close = true
	modal_banner_set = false
	for ch in modal_body.get_children():
		modal_body.remove_child(ch)
		ch.queue_free()
	for it in items:
		if it != null:
			modal_body.add_child(it)
	modal.visible = true
	world.enabled = false
	pen_button.visible = false
	_refresh_hud()
	_update_location_menus()
	_fit_modal()
	await get_tree().process_frame
	_fit_modal()
	_restore_modal_scroll(modal_scroll_view,revision)


func _close_modal() -> void:
	if choosing_player_name: return
	if not modal.visible:
		return
	if not modal_scroll_restoring: modal_scroll_memory[modal_scroll_view] = modal_scroll.scroll_vertical
	modal.visible = false
	if showcase:
		showcase = false
		modal_dim.color = Color(0.25, 0.2, 0.12, 0.28)
		modal_dialog.add_theme_stylebox_override("panel", UIKit.sb(Color.TRANSPARENT, 0, 0, Color.TRANSPARENT, Vector4(28,88,28,34)))
	modal_width = 340
	for ch in modal_body.get_children():
		ch.queue_free()
	pending_confirm = Callable()
	if not U["busy"]:
		world.enabled = true
	_refresh_hud()
	_update_location_menus()


## 확인창: 제목 · 설명 · (경고) · [취소][확인]
func _confirm(title: String, message: String, action: Callable, ok_text := "확인", variant := "leaf", warn := "") -> void:
	var items := [_modal_title_center("", title), UIKit.center_label(message, 12, UIKit.INK)]
	if warn != "":
		items.append(UIKit.box([UIKit.center_label("⚠ " + warn, 11, UIKit.RED, true)], UIKit.PEACH_BG, UIKit.PEACH_BG, 10, 0, 6))
	items.append(UIKit.pair(UIKit.button("취소", _close_modal, "gray"), UIKit.button(ok_text, func():
		var a := pending_confirm
		_close_modal()
		if a.is_valid():
			a.call(), variant)))
	modal_width = 350
	await _open_modal(items)
	pending_confirm = action


func _show_capacity_notice() -> void:
	var pen := g.pen_status()
	if pen["over"] <= 0:
		return
	modal_width = 290
	_open_modal([UIKit.center_label("집 정원 안내", 15, UIKit.INK, true),
		UIKit.box([UIKit.center_label("⚠ %d/%d마리 · %d마리 초과" % [pen["count"], pen["capacity"], pen["over"]], 12, UIKit.RED, true)], UIKit.PEACH_BG, UIKit.PEACH_BG, 10, 0, 6),
		UIKit.center_label("고양이는 보존돼요.\n정리하거나 확장해 주세요.", 11, UIKit.INK),
		UIKit.pair(UIKit.button("🐱 내 고양이", _open_owned_first, "leaf"), UIKit.button("나중에", _close_modal, "gray"))])


## 장소 이용 제한: 그 장소에서만 할 수 있는 일
func _place_notice(zone: String) -> void:
	modal_width = 340
	var name := _place_short(zone)
	var icons := {"shop": "🏪", "breed": "💞", "dex": "📖"}
	var head := [UIKit.center_label(icons[zone], 30, UIKit.INK)] if icons.has(zone) else []
	_open_modal(head + [
		UIKit.box([UIKit.center_label("ⓘ  %s에서 이용할 수 있어요" % name, 12, UIKit.RED, true)], UIKit.PEACH_BG, UIKit.PEACH_BG, 99, 0, 6),
		UIKit.pair(UIKit.button("📍 이동하기", func(): _navigate(zone), "leaf"), UIKit.button("닫기", _close_modal, "gray"))])


# ───── 마을 지도 ─────
func _show_map() -> void:
	if U["mapSel"] == null or U["mapSel"] == "shop": U["mapSel"] = "dex"
	var map := VillageMapView.new().setup(world.pens,world.zones,world.player_xz(),g.npcs)
	map.selected = U["mapSel"]
	map.custom_minimum_size = Vector2(0,224 if narrow else 324)
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation",14)
	side.custom_minimum_size = Vector2(174 if not narrow else 0,0)
	var fill_side := func():
		for child in side.get_children():
			side.remove_child(child)
			child.queue_free()
		var zid = U["mapSel"]
		var zone = null
		for candidate in world.zones:
			if candidate["id"] == zid: zone = candidate
		var destinations := []
		for candidate in world.zones:
			var id: String = candidate["id"]
			if id in ["home","matchmaker"]: continue
			destinations.append(UIKit.button(map._label_text(id),func():
				U["mapSel"] = id
				_show_map(),"yellow" if id == zid else "pale",true))
		side.add_child(UIKit.button("내 집 찾기",func():
			U["mapSel"] = "home"
			_show_map(),"leaf" if zid == "home" else "pale"))
		side.add_child(UIKit.section("어디로 갈까요?"))
		side.add_child(UIKit.grid_cols(destinations,2,8))
		if zone != null:
			var here: bool = world.near_zone(zid)
			var dist := roundi(world.player_xz().distance_to(Vector2(zone["x"],zone["z"])))
			var summary := UIKit.vbox([UIKit.center_label(map._label_text(zid),17,UIKit.INK,true),UIKit.center_label("지금 있는 곳" if here else "여기서 %dm" % dist,11,UIKit.INK2)],6)
			side.add_child(UIKit.box([summary],"#ffffff"))
			side.add_child(UIKit.button(("내 고양이 보기" if zid == "home" else "열기") if here else ("집으로 이동" if zid == "home" else "이곳으로 이동"),func():
				if here:
					_close_modal()
					_handle_zone(zid)
				else: _navigate(zid),"leaf"))
	fill_side.call()
	map.picked.connect(func(id):
		U["mapSel"] = id
		map.selected = id
		map.queue_redraw()
		fill_side.call())
	var mapbox := PanelContainer.new()
	mapbox.add_theme_stylebox_override("panel",UIKit.sb("#e2e8bd",18,1,UIKit.LINE,Vector4(6,6,6,6)))
	mapbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mapbox.add_child(map)
	var body: Container = VBoxContainer.new() if narrow else HBoxContainer.new()
	body.add_theme_constant_override("separation",22 if not narrow else 16)
	body.add_child(mapbox)
	body.add_child(side)
	modal_width = 820 if not narrow else 440
	_open_modal([_modal_head("🗺","마을 지도"),body])


func _show_pen_levels() -> void:
	var rows := []
	for i in Params.pen_levels().size():
		var lv: Dictionary = Params.pen_levels()[i]
		var cur := i + 1 == g.pen_level
		var r := PanelContainer.new()
		r.add_theme_stylebox_override("panel", UIKit.sb(UIKit.GREEN if cur else "#ffffff", 10, 0 if cur else 1, UIKit.LINE, Vector4(10, 3, 10, 3)))
		var col := "#ffffff" if cur else UIKit.INK
		var a := UIKit.label("Lv.%d" % (i + 1), 11, col, true, false)
		a.custom_minimum_size = Vector2(40, 0)
		var b := UIKit.label("%d마리%s" % [lv["capacity"], (" · %s냥" % _comma(lv["cost"])) if i else ""], 11, col, false, false)
		r.add_child(UIKit.hbox([a, b], 8))
		rows.append(r)
	var list := UIKit.vbox(rows, 4)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var maxed := g.pen_level >= Params.pen_levels().size()
	var right := UIKit.vbox([UIKit.illustration("cottage-pen",128,100), UIKit.badge("Lv.%d" % g.pen_level, UIKit.GREEN),
		UIKit.center_label("최대 확장 완료" if maxed else "현재 단계", 13, UIKit.INK, true),
		UIKit.box([UIKit.info_row("🐱", "수용 마리 수", "%d마리" % g.pen_status()["capacity"], 11)], "#ffffff", UIKit.LINE, 10, 1, 6)], 6)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modal_width = 420
	_open_modal([_modal_title_center(NO_ICON, "집 확장 단계"), (UIKit.vbox([right,list],16) if narrow else UIKit.hbox([list,right],16)),
		UIKit.hint("냥은 시간 수입·새 도감 보상·고양이 상세 보내기로 모아요. 초과한 고양이를 자동으로 보내거나 삭제하지 않아요.")])


# ───── 설정 (소리 · 도움말 · 저장 관리 · 새 게임) ─────
func _show_settings() -> void:
	if U["busy"]:
		return
	var nav := VBoxContainer.new()
	nav.add_theme_constant_override("separation", 5)
	nav.custom_minimum_size = Vector2(110, 0)
	var tabs := [["display", "🐱  화면"], ["sound", "🔊  소리"], ["help", "❔  도움말"], ["save", "💾  저장 관리"], ["new", "🔄  새 게임"]]
	if GameState.arcade: tabs.append(["end", "🚪  게임 종료"])
	if U["settings"] == "end" and not GameState.arcade: U["settings"] = "sound"
	for it in tabs:
		var key: String = it[0]
		var b := UIKit.button(it[1], func(): U["settings"] = key; _show_settings(), "leaf" if U["settings"] == key else "gray", true)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		nav.add_child(b)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match U["settings"]:
		"display":
			body.add_child(UIKit.label("내 고양이 배치",16,UIKit.INK,true))
			body.add_child(UIKit.segmented([["notebook","수첩"],["pocket","넓게"]],home_layout,func(value): home_layout=value; reference_view.invalidate(); _show_settings()))
			body.add_child(UIKit.button("내 고양이 열기",func(): _close_modal(); U["homeMode"]="list"; _open_panel("home"),"leaf"))
		"help":
			body.add_child(UIKit.feature_note("guide-notebook","마을 생활 수첩","자주 쓰는 조작을 한눈에 확인해요."))
			for item in [["pin","이동","WASD·방향키 또는 땅 클릭\n모바일에서는 조이스틱으로 이동해요."],["paw","고양이 돌보기","고양이를 누르면 밥·놀이·쓰담·청소를 할 수 있어요."],["map","장소 이용","지도에서 목적지를 고르면 걸어가요. 도착하면 메뉴가 열려요."],["coin","수입 보기","오른쪽 위 냥을 누르면 %s을 볼 수 있어요." % Params.income_label()]]:
				body.add_child(UIKit.guide_line(item[0],item[1],item[2]))
			body.add_child(UIKit.row([UIKit.button("집 확장 단계",_show_pen_levels,"gray",true),UIKit.button("🗺 장소 안내",_show_map,"pale",true)]))
		"save":
			body.add_child(UIKit.feature_note("backup-envelope","마을 기록 보관함","현재 진행을 파일로 보관하고, 이전 백업을 다시 불러올 수 있어요."))
			body.add_child(UIKit.button("⬇ 백업 저장",_backup,"leaf"))
			body.add_child(UIKit.button("⬆ 백업 불러오기",_restore,"pale"))
			body.add_child(UIKit.hint("불러오면 현재 진행이 교체돼요. 먼저 백업을 보관해 주세요."))
			if g.save_error != "": body.add_child(UIKit.label(g.save_error,11,UIKit.RED))
		"end":
			body.add_child(UIKit.label("게임 종료",16,UIKit.INK,true))
			var finish := UIKit.button("🚪  게임 종료", _arcade_finish, "peach")
			finish.custom_minimum_size.y = 44
			body.add_child(finish)
		"new":
			body.add_child(UIKit.feature_note("empty-bed","새로운 마을 시작","새 게임을 시작하면 현재 진행이 교체돼요. 소중한 기록을 먼저 보관해 주세요."))
			var keep := CheckBox.new()
			keep.text = "현재 진행 백업 (권장)"
			keep.button_pressed = true
			keep.add_theme_font_size_override("font_size", 11)
			keep.add_theme_color_override("font_color", Color(UIKit.INK))
			body.add_child(keep)
			body.add_child(UIKit.button("🔄  새 게임", func():
				if keep.button_pressed:
					_backup()
				_do_reset(), "peach"))
		_:
			for kv in [["music", "🎵  배경음악"], ["effects", "🐾  효과음"]]:
				var key: String = kv[0]
				var value_label := UIKit.label("%d%%" % roundi(audio.volumes[key] * 100), 11, UIKit.INK2, false, false)
				var head := HBoxContainer.new()
				var nm := UIKit.ilabel(kv[1],12,UIKit.INK)
				nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				head.add_child(nm)
				head.add_child(value_label)
				var slider := HSlider.new()
				slider.min_value = 0
				slider.max_value = 100
				slider.step = 1
				slider.value = roundi(audio.volumes[key] * 100)
				slider.custom_minimum_size = Vector2(0, 22)
				slider.value_changed.connect(func(v):
					var vols: Dictionary = audio.volumes.duplicate()
					vols[key] = v / 100.0
					audio.set_volumes(vols)
					value_label.text = "%d%%" % roundi(audio.volumes[key] * 100)
					if not Preferences.save_audio(g.storage, audio.volumes):
						toast("음량을 저장하지 못했어요. 현재 창에는 적용했어요"))
				body.add_child(head)
				body.add_child(slider)
			body.add_child(UIKit.divider())
			var toggle := CheckButton.new()
			toggle.text = "소리 켜기"
			toggle.button_pressed = audio.enabled
			toggle.add_theme_font_override("font", Fonts.title())
			toggle.add_theme_font_size_override("font_size", 12)
			toggle.add_theme_color_override("font_color", Color(UIKit.INK))
			toggle.add_theme_color_override("font_hover_color", Color(UIKit.INK))
			toggle.add_theme_color_override("font_pressed_color", Color(UIKit.INK))
			toggle.toggled.connect(func(_on): _toggle_sound())
			body.add_child(toggle)
			body.add_child(UIKit.hint("음량은 이 기기에 기억해요. 게임을 다시 열면 소리는 직접 켜 주세요."))
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 12)
	if narrow:
		var top := HFlowContainer.new()
		top.add_theme_constant_override("h_separation", 5)
		for b in nav.get_children():
			b.reparent(top)
		modal_width = 420
		_open_modal([_modal_title_center("⚙", "설정"), top, UIKit.divider(), body])
	else:
		split.add_child(nav)
		var sep := Panel.new()
		sep.custom_minimum_size = Vector2(1, 0)
		sep.add_theme_stylebox_override("panel", UIKit.sb(UIKit.LINE))
		split.add_child(sep)
		split.add_child(body)
		modal_width = 520
		_open_modal([_modal_title_center("⚙", "설정"), split])


func _toggle_sound() -> void:
	audio.set_enabled(not audio.enabled)


func _guide_seen() -> bool:
	return g.storage.get_item("nyang-ui-guide-v1") != null


func _mark_guide_seen() -> void:
	g.storage.set_item("nyang-ui-guide-v1", "1")


# ───── 상세 모달 (내 고양이가 아닌 고양이도) ─────
func _show_detail(id: String, _view_only: bool) -> void:
	var c = g.cat(id)
	if c == null:
		return
	var owned := g.source_of(id) == "mine"
	if owned:
		_close_modal()
		U["sel"] = id
		U["homeMode"] = "detail"
		U["detailTab"] = "look"
		_open_panel("home")
		return
	var top: BoxContainer = VBoxContainer.new() if narrow else HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	top.add_child(UIKit.thumb_bg(c,256,132 if narrow else 120,16))
	# 컴퓨터: 정보 줄 앞 그림(털색·무늬·소속 등)은 빼고 글자만 — 줄 맞춤이 들쭉날쭉하던 것
	var ico := func(name: String) -> String: return name if narrow else ""
	var info_rows: Array = _coat_info_rows(c) if narrow else _coat_rows(c).map(func(r): return UIKit.info_row("", r[1], r[2], 11))
	var right := UIKit.vbox([UIKit.cat_tags(c, 12, 9, false), UIKit.row([_personality_chip(c)] + _tags(c), 4)] + info_rows + [UIKit.info_row(ico.call("🏠"), "소속", _src_label(c), 11), UIKit.info_row("", "성장", "아기" if Personality.growth_remaining(c,g.now())>0 else "성묘",11), UIKit.info_row(ico.call("🌱"), "세대", "%d세대" % int(c.get("generation",1)), 11), UIKit.info_row(ico.call("coin"), Params.income_label(), Params.income_text(CatEngine.income_per_hour(c)), 11)], 4)
	_add_breed_timer(right,c)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(right)
	var bars := []
	for kv in [["whisker", "수염 길이"], ["ear", "귀 크기"], ["face", "얼굴 둥글기"], ["bulk", "체형(뚱냥)"]]:
		var r := HBoxContainer.new()
		var l := UIKit.label(kv[1], 10, UIKit.INK2, false, false)
		l.custom_minimum_size = Vector2(70, 0)
		r.add_child(l)
		r.add_child(UIKit.bar(c["body"][kv[0]], 7))
		bars.append(r)
	modal_width = 420
	var items := [_modal_head("🐱", "%s 상세" % c["name"]), top, UIKit.vbox(bars, 3), _gene_table(c, owned), UIKit.section("가계도"), _family_tree(c)]
	if owned:
		items.append(UIKit.pair(UIKit.button("💞 교배하기", func(): _close_modal(); _go_breed(id), "leaf", false, Personality.growth_remaining(c, g.now()) > 0), UIKit.button("보내기 %d냥" % CatEngine.sell_price(c), func(): _close_modal(); _sell(id), "pale")))
	_open_modal(items)


func _breeding_zone() -> String:
	for key in ["father","mother"]:
		var id = U["breed"][key]
		if id == null: continue
		var source := g.source_of(id)
		if source.begins_with("npc:"): return source
	if U["breed"].get("neighbor","") != "": return "npc:"+U["breed"]["neighbor"]
	return "breed"

func _npc_breed(id: String) -> void:
	U["breed"]["pick_npc"] = false
	var source := g.source_of(id)
	if not source.begins_with("npc:"): return
	if not world.near_zone(source): _navigate(source); return
	var c = g.cat(id)
	var B: Dictionary = U["breed"]
	B["father"] = null
	B["mother"] = null
	B["neighbor"] = source.substr(4)
	B["neighborCat"] = id
	B["npc_slot"] = "father" if c["sex"]=="M" else "mother"
	B["father" if c["sex"] == "M" else "mother"] = id
	B["slot"] = "mother" if c["sex"] == "M" else "father"
	B["src"] = "mine"
	_open_panel("breed")


# ───────────────────────── 동작 ─────────────────────────
func _act(act: String, data := {}) -> void:
	if U["busy"]:
		return
	match act:
		"income":
			_collect_income()
		"selectcare":
			_open_care(data.get("id"))
		"navigate":
			_navigate(data.get("zone"))
		"mapguide":
			_show_map()
		"backup":
			_backup()
		"upgradepen":
			var pen := g.pen_status()
			if pen["next"] == null:
				_show_pen_levels()
				return
			var nx: Dictionary = pen["next"]
			var level: int = pen["level"]
			var short: int = nx["cost"] - int(g.coins)
			var rows := [UIKit.box([UIKit.center_label("Lv.%d  →  Lv.%d" % [level, level + 1], 15, UIKit.GREEN_INK, true)], "#e7ebd2", "#e7ebd2", 12, 0, 6),
				UIKit.info_row("🐱", "수용 마리 수", "%d → %d마리" % [pen["capacity"], nx["capacity"]], 12), UIKit.divider(),
				UIKit.info_row("🪙", "확장 비용", "%s냥" % _comma(nx["cost"]), 12)]
			if short > 0:
				rows.append(UIKit.divider())
				rows.append(UIKit.info_row("🪙", "보유 냥", "%s냥" % _comma(int(g.coins)), 12))
				rows.append(UIKit.box([UIKit.center_label("ⓘ  %s냥 부족" % _comma(short), 12, UIKit.RED, true)], UIKit.PEACH_BG, UIKit.PEACH_BG, 10, 0, 6))
				var btns := HFlowContainer.new()
				btns.add_theme_constant_override("h_separation",8)
				btns.add_theme_constant_override("v_separation",8)
				for b in [UIKit.button("취소", _close_modal, "gray"), UIKit.button("확장하기", Callable(), "leaf", false, true)]:
					b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					btns.add_child(b)
				rows.append(btns)
				modal_width = 400
				_open_modal([_modal_title_center(NO_ICON, "집 확장")] + rows)
				return
			rows.append(UIKit.pair(UIKit.button("취소", _close_modal, "gray"), UIKit.button("확장하기", func():
				_close_modal()
				var r := g.upgrade_pen(level)
				if r["ok"]:
					audio.play("level")
					toast("우리 Lv.%d! %d마리를 키울 수 있어요" % [r["level"], r["capacity"]], true)
				else:
					toast(r["msg"])
				render(), "leaf")))
			modal_width = 400
			_open_modal([_modal_title_center(NO_ICON, "집 확장 확인")] + rows)


func _collect_income() -> void:
	var n := g.collect_income()
	if n > 0:
		audio.play("income")
		toast("%d냥을 받았어요!" % n, true)
		_coin_float("+%d냥" % n)
	else:
		toast("아직 받을 수입이 없어요")
	render()


func _coin_float(text: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.sb("#ffffff", 99, 1, UIKit.LINE, Vector4(8, 1, 8, 1)))
	p.add_child(UIKit.label(text, 11, UIKit.INK, true, false))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.add_child(p)
	p.position = coins_btn.position + Vector2(coins_btn.size.x / 2 - 22, coins_btn.size.y + 2)
	var tw := create_tween()
	tw.tween_property(p, "position:y", p.position.y - 14, 0.9)
	tw.parallel().tween_property(p, "modulate:a", 0.0, 0.9).set_delay(0.6)
	tw.tween_callback(p.queue_free)


func _do_care(id: String, a: String) -> void:
	var r := g.care(id, a)
	if not r["ok"]:
		toast(r["msg"])
	else:
		_care_fx(id, a)
		audio.play(a)
		world.react(id, a)
	render()


func _do_daily(id: String, a: String) -> void:
	var r := g.care_daily(id, a)
	if r["ok"]:
		_care_fx(id, a)
		audio.play(a)
		world.react(id, a)
		if a == "clean":
			toast("깨끗해졌어요", true)
	else:
		toast(r["msg"])
	render()


func _sell(id: String) -> void:
	var c = g.cat(id)
	if c == null or not g.mine.has(id): return
	var price := CatEngine.sell_price(c)
	var identity := UIKit.vbox([UIKit.cat_tags(c, 11, 8, false),UIKit.ilabel("🪙 %d냥" % price,14,UIKit.INK)],6)
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var card := UIKit.box([UIKit.hbox([UIKit.thumb(c,160,64),identity],14)],"#ffffff",UIKit.LINE,14,1,16)
	modal_width = 380
	var items := [_modal_title_center("", "사랑방으로 보내기"), card, UIKit.center_label("사랑방으로 이동하고 %d냥을 받아요." % price, 11, UIKit.RED, true),
		UIKit.pair(UIKit.button("취소", _close_modal, "gray"), UIKit.button("보내기", func():
			_close_modal()
			var p = g.send_to_sarangbang(id)
			if p == null:
				toast("지금은 보낼 수 없는 고양이예요")
				return
			audio.play("sell")
			toast("🪙 %d냥에 보냈어요" % p, true)
			if U["sel"] == id:
				U["sel"] = g.mine[0] if not g.mine.is_empty() else null
			if U["care"] == id:
				U["care"] = null
			if U["sellSel"] == id:
				U["sellSel"] = null
			var B: Dictionary = U["breed"]
			if B["father"] == id:
				B["father"] = null
			if B["mother"] == id:
				B["mother"] = null
			render(), "peach"))]
	# 보내기 버튼이 취소 버튼과 같은 높이로, 아래 물결 테두리에 닿지 않게 여백
	var bottom_gap := Control.new()
	bottom_gap.custom_minimum_size.y = 6
	items.append(bottom_gap)
	_open_modal(items)


func _go_breed(id: String) -> void:
	var c = g.cat(id)
	var B: Dictionary = U["breed"]
	B["father" if c["sex"] == "M" else "mother"] = id
	B["slot"] = "mother" if c["sex"] == "M" else "father"
	B["src"] = "mine"
	_goto_tab("breed")


func _dev(v: String) -> void:
	if U["busy"]:
		return
	if v == "reset":
		_new_game_modal()
		return
	if not dev:
		return
	g.skip_time(3600e3 if v == "1h" else 86400e3)
	_after_tick()
	render()


func _new_game_modal() -> void:
	U["settings"] = "new"
	_show_settings()


## 전시(아케이드) 모드: 앞사람 차례 끝 → 게시한 고양이는 순위에 남기고 새 게임, 다음 사람 이름 받기
func _arcade_finish() -> void:
	_close_modal()
	g.arcade_finish()
	U["sel"] = g.mine[0]
	U["care"] = null
	U["homeMode"] = "list"
	U["settings"] = "sound"
	U["breed"] = {"father": null, "mother": null, "slot": "father", "src": "mine"}
	if U["open"]: _close_panel()
	_after_tick()
	render()
	start_tutorial()


## 전시(아케이드) 모드: 새 관람객 튜토리얼 (프롤로그 → 이름 → … → 게시판). 이름 입력도 튜토리얼 안에서
var tutorial: ExhibitionTutorial
func start_tutorial() -> void:
	if is_instance_valid(tutorial): tutorial.queue_free()
	tutorial = ExhibitionTutorial.new().setup(g, world, self)
	get_parent().add_child(tutorial)


func _do_reset() -> void:
	_close_modal()
	g.reset()
	U["sel"] = g.mine[0]
	U["care"] = null
	U["homeMode"] = "list"
	U["breed"] = {"father": null, "mother": null, "slot": "father", "src": "mine"}
	_after_tick()
	render()
	toast("새 게임을 시작했어요", true)


func _backup() -> void:
	audio.play("save")
	var d := Time.get_date_dict_from_system()
	var name := "MeowVillage_백업_%04d-%02d-%02d.json" % [d["year"], d["month"], d["day"]]
	var data := g.export_save()
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(data.to_utf8_buffer(), name, "application/json")
		toast("백업을 저장했어요", true)
		return
	var dlg := FileDialog.new()
	dlg.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.filters = PackedStringArray(["*.json ; 저장 파일"])
	dlg.current_file = name
	dlg.use_native_dialog = true
	dlg.file_selected.connect(func(path):
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			toast("파일을 저장하지 못했어요")
		else:
			f.store_string(data)
			toast("백업을 저장했어요", true))
	add_child(dlg)
	dlg.popup_centered()


func _restore() -> void:
	if OS.has_feature("web"):
		_restore_web()
		return
	var dlg := FileDialog.new()
	dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.filters = PackedStringArray(["*.json ; 저장 파일"])
	dlg.use_native_dialog = true
	dlg.file_selected.connect(func(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			toast("파일을 열지 못했어요")
			return
		if f.get_length() > 10 * 1024 * 1024:
			toast("10MB 이하의 저장 파일을 골라 주세요")
			return
		_restore_text(f.get_as_text(), path.get_file()))
	add_child(dlg)
	dlg.popup_centered()


## 웹: 브라우저 파일 선택 창으로 읽기
var _web_file_cb: JavaScriptObject


func _restore_web() -> void:
	_web_file_cb = JavaScriptBridge.create_callback(func(args):
		var text := str(args[0])
		var fname := str(args[1])
		call_deferred("_restore_text", text, fname))
	var win := JavaScriptBridge.get_interface("window")
	win.nyangFileCb = _web_file_cb
	JavaScriptBridge.eval("""(function(){var i=document.createElement('input');i.type='file';i.accept='.json,application/json';
		i.onchange=function(){var f=i.files[0];if(!f)return;if(f.size>10*1024*1024){window.nyangFileCb('', 'TOO_BIG');return;}
		var r=new FileReader();r.onload=function(){window.nyangFileCb(String(r.result), f.name);};r.readAsText(f);};i.click();})()""", true)


func _restore_text(raw: String, fname := "") -> void:
	if fname == "TOO_BIG":
		toast("10MB 이하의 저장 파일을 골라 주세요")
		return
	var json := JSON.new()
	var valid := json.parse(raw) == OK and SaveData.validate(json.data) == ""
	var file_box := UIKit.feature_note("backup-envelope",fname if fname != "" else "백업 파일","불러올 기록을 확인해 주세요." if valid else "사용할 수 없는 백업 파일이에요.")
	var keep := CheckBox.new()
	keep.text = "현재 진행 백업 (권장)"
	keep.button_pressed = true
	keep.add_theme_font_size_override("font_size", 11)
	keep.add_theme_color_override("font_color", Color(UIKit.INK))
	var items := [_modal_head("⬆", "백업 불러오기"), file_box, UIKit.center_label("🔄 현재 진행을 교체합니다.", 12, UIKit.INK, true), keep]
	if not valid:
		items.append(UIKit.label("ⓘ  " + SaveData.ERR, 11, UIKit.RED))
	items.append(UIKit.pair(UIKit.button("취소", _close_modal, "gray"), UIKit.button("⬆  불러오기", func():
		if keep.button_pressed:
			_backup()
		var err := g.import_save(raw)
		_close_modal()
		if err != "":
			toast(err)
			return
		U["sel"] = g.mine[0] if not g.mine.is_empty() else null
		U["care"] = null
		U["breed"]["father"] = null
		U["breed"]["mother"] = null
		world.setup_npcs(g.npcs)
		render()
		toast("진행을 불러왔어요", true)
		_show_capacity_notice(), "leaf", false, not valid)))
	modal_width = 390
	_open_modal(items)


func _open_lab() -> void:
	var lab: Control = load("res://scripts/ui/genetics_lab.gd").new()
	for ch in lab_layer.get_children():
		ch.queue_free()
	lab_layer.add_child(lab)
	lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lab_layer.visible = true
	world.enabled = false
	lab.closed.connect(func():
		lab_layer.visible = false
		world.enabled = not modal.visible
		lab.queue_free())


# ───────────────────────── 장소·패널 ─────────────────────────
func _on_world_cat(id: String) -> void:
	if guide.visible:
		guide.visible = false
		_mark_guide_seen()
	if g.source_of(id) == "mine":
		_open_care(id)
	else:
		var source := g.source_of(id)
		if source.begins_with("npc:") and not world.near_zone(source):
			_navigate(source)
		else:
			_show_detail(id, true)


func _handle_zone(id: String) -> void:
	if U["open"] and U["tab"]=="breed" and U["breed"].get("neighbor","")!="" and id=="npc:"+U["breed"]["neighbor"]: return
	if world.activities and (world.activities.tea_approaching or world.activities.pending_seat.get("tea",false) or (world.activities.tea_seat != null and world.activities.seated == world.activities.tea_seat)): return
	if id == "matchmaker" and world.near_zone(id):
		return
	if U["busy"]:
		return
	if not world.near_zone(id):
		_navigate(id)
		return
	if id == "board":
		_show_board()
	elif id == "shop":
		_open_panel("shop")
	elif id == "breed":
		_open_panel("breed")
	elif id == "dex":
		_open_panel("dex")
	elif id == "home":
		_open_panel("home")
	elif id.begins_with("npc:"):
		U["npc"] = id.substr(4)
		if _open_pending_match(id.substr(4)): return
		_open_panel("npc")


## 사랑방 할머니가 이어 준 짝의 이웃집에 오면: 이웃 패널 대신 교배 창에 내 고양이와 이웃 고양이를 둘 다 올려 둠
## (전시 튜토리얼은 이웃 카드 → 교배 신청을 직접 눌러 보는 흐름이라 그대로 둠)
func _open_pending_match(owner: String) -> bool:
	if match_pending_pair.is_empty() or is_instance_valid(tutorial): return false
	var pair := match_pending_pair
	if pair["owner"] != owner: return false
	match_pending_pair = {}
	var own: String = pair["own"]
	var partner: String = pair["partner"]
	if not g.mine.has(own) or g.source_of(partner) != "npc:" + owner: return false
	_npc_breed(partner)
	var B: Dictionary = U["breed"]
	B[B["slot"]] = own
	render()
	return true


func _seat_action() -> void:
	if U["care"] != null: _close_care()
	if world.activities and not world.activities.interaction.is_empty():
		world.activities.interact()


func _open_place() -> void:
	if not narrow and U["care"] != null: _close_care()   # 컴퓨터: 고양이 돌봄 창을 닫고 장소 창을 보여 줌
	# 버튼에 보이던 행동만 실행: '사랑방 열기'를 눌렀는데 그 사이 바뀐 '의자 앉기'로 앉혀지던 문제
	var shown: String = str(place_btn.get_meta("act", ""))
	if shown == "interaction" and world.activities and not world.activities.interaction.is_empty():
		world.activities.interact()
		return
	if shown != "" and shown != "interaction" and world.can_open(shown):
		_goto_tab(shown)
		return
	if shown == "" and world.activities and not world.activities.interaction.is_empty():
		world.activities.interact()
		return
	for t in ["board", "breed", "shop", "dex", "npc"]:
		if world.can_open(t):
			_goto_tab(t)
			return


func _open_panel(tab: String) -> void:
	audio.play("book" if tab == "dex" else "select")
	if tab == "breed" and world.can_open("breed"):
		U["breed"]["pick_npc"] = false
		U["breed"]["neighbor"] = ""
		if U["breed"]["src"] == "npc": U["breed"]["src"] = "mine"
		for key in ["father","mother"]:
			var id = U["breed"][key]
			if id != null and g.source_of(id).begins_with("npc:"): U["breed"][key] = null
	var neighbor_breed: bool = tab == "breed" and U["breed"].get("neighbor","") != "" and world.near_zone("npc:"+U["breed"]["neighbor"])
	if not world.can_open(tab) and not neighbor_breed:
		_navigate("npc:" + (U["npc"] if U["npc"] != null else g.npcs[0]["id"]) if tab == "npc" else tab)
		return
	if tab == "npc":
		# 겹치는 범위에 이웃 집이 둘이면 안내에 보이던 가장 가까운 집으로
		if world.can_open("npc"): U["npc"] = _nearest_npc_zone().substr(4)
		world.greet_npc(U["npc"])
	stick_release()
	world.keys = {}
	world.cancel_journey()
	pop.visible = false
	if narrow:
		U["care"] = null
	if tab != U["tab"]:
		U["shopSel"] = null
		U["dexSel"] = null
	U["tab"] = tab
	U["open"] = true
	if guide.visible:
		guide.visible = false
	render()


## 내 고양이 창·팝업이 떠 있는 동안에는 맵 클릭(이동·고양이 선택·들기)을 막음
## 장소에 다가가면 열리는 창(이웃 방문·상점·교배·도감)은 WASD처럼 클릭 이동도 그대로 됨
const PLACE_TABS := ["npc", "shop", "breed", "dex"]
func blocks_world_pointer() -> bool:
	if modal.visible: return true
	return bool(U["open"]) and not (U["tab"] in PLACE_TABS)


## 이 창들이 떠 있는 동안은 플레이어가 움직이지 않음 (WASD·방향키·클릭 이동 모두):
## 게시판(인기 투표·방명록·상세 포함) · 팝업 창(할머니 매칭·상세보기·지도·설정·우리 관리·결과·확인창) · 교배 미니게임 · 내 고양이 창.
## 장소 창(사랑방·도서관·이웃 방문)과 돌봄 카드는 걸어서 벗어날 수 있게 그대로 둠
func blocks_movement() -> bool:
	if is_instance_valid(board_view) or modal.visible or bool(U["busy"]): return true
	return bool(U["open"]) and U["tab"] == "home"


## UI 창(장소 창·내 고양이·팝업·게시판·돌봄 카드·교배 미니게임)이 떠 있으면 마우스 휠로 카메라를 당기거나 밀지 않음
func blocks_zoom() -> bool:
	return modal.visible or bool(U["open"]) or bool(U["busy"]) or U["care"] != null or is_instance_valid(board_view)


func _close_panel() -> void:
	audio.play("close")
	U["open"] = false
	render()


func _goto_tab(t: String) -> void:
	if t == "board":
		_show_board()
		return
	if U["open"] and U["tab"] == t:
		_close_panel()
		return
	if t == "home":
		U["homeMode"] = "list"
	_open_panel(t)


const PLACE_BTN := {"board":"게시판","breed": "💞 사랑방", "shop": "🏪 사랑방", "dex": "📖 도감", "npc": "🏘 이웃"}


func _update_location_menus() -> void:
	if world == null:
		return
	place_btn.disabled = false
	# 컴퓨터: 의자 앉기·일어나기는 F 버튼으로 따로 (사랑방 열기 E와 겹치지 않게). 모바일은 예전처럼 한 버튼
	if world.activities: world.activities.separate_keys = not narrow
	world.walk_auto_open = narrow   # 컴퓨터: 걸어서 지나가도 창이 안 뜨고 E키(아래 버튼)로 열기
	seat_btn.visible = false
	if not narrow and world.activities:
		var act: Dictionary = world.activities.interaction
		seat_btn.visible = not act.is_empty() and not U["open"] and not modal.visible and watching_id == null   # 컴퓨터: 돌봄 창이 떠 있어도 보임 (누르면 돌봄 창 닫힘)
		if seat_btn.visible: seat_btn.text = act["action"]
	if narrow and world.activities and not world.activities.interaction.is_empty() and not U["open"] and U["care"] == null and not modal.visible:
		place_btn.text = world.activities.interaction["action"]
		place_btn.set_meta("act", "interaction")
		place_btn.icon = null
		place_btn.visible = true
		call_deferred("_on_resize")
		return
	var here := ""
	for t in ["board", "breed", "shop", "dex", "npc"]:
		if world.can_open(t):
			here = t
			break
	# 창(내 고양이 등)·확인창·돌봄 카드가 열려 있으면 장소 안내(E)를 숨김: 창 뒤에서 사랑방·의자가 눌리지 않게
	place_btn.visible = here != "" and not U["open"] and (U["care"] == null or not narrow) and not modal.visible and watching_id == null   # 컴퓨터: 돌봄 창이 떠 있어도 E 안내는 보임
	if world.activities and world.activities.seated != null: place_btn.visible = false   # 앉아 있는 동안은 일어나기(F)만
	place_btn.set_meta("act", here)
	if here != "":
		var parts := UIKit.split_icon(PLACE_BTN[here])
		# 이웃 집: 예전에 연 이웃이 아니라 지금 서 있는 곳에서 가장 가까운 이웃 집 이름 (WASD로 지나갈 때 이름이 안 바뀌던 문제)
		var npc_zone := _nearest_npc_zone() if here == "npc" else ""
		var nm: String = parts[1] if here != "npc" else _place_short(npc_zone)
		place_btn.text = "%s %s" % [nm, "방문하기" if here == "npc" else "열기"]
		place_btn.icon = null   # 아래 안내 알약에는 그림 없이 글자만
		place_num.text = "%02d" % {"board":5,"breed": 1, "shop": 2, "dex": 3, "npc": 4}[here]
		place_name.text = _place_short(here if here != "npc" else npc_zone)
	place_stamp.visible = false   # 장소 이름은 아래 안내 말풍선에 (화면을 덜 복잡하게)
	if U["open"] and U["tab"] != "home" and not (world.near_zone(_breeding_zone()) if U["tab"] == "breed" else world.can_open(U["tab"])):
		U["open"] = false
		render()
	call_deferred("_on_resize")


## 지금 서 있는 곳에서 열 수 있는 이웃 집 중 가장 가까운 곳 ("npc:<id>")
func _nearest_npc_zone() -> String:
	var best := ""
	var best_d := INF
	var at: Vector2 = world.player_xz()
	for z in Locations.nearby_zones(at, world.zones):
		if not str(z["id"]).begins_with("npc:"): continue
		var d := at.distance_to(Vector2(z["x"], z["z"]))
		if d < best_d:
			best_d = d
			best = str(z["id"])
	if best == "": best = "npc:" + str(U["npc"] if U["npc"] != null else g.npcs[0]["id"])
	return best


func _navigate(id) -> void:
	if recommended_cat!="" and str(id)!="npc:"+recommended_owner:
		recommended_cat = ""
		recommended_owner = ""
	if not match_pending_pair.is_empty() and str(id) != "npc:" + str(match_pending_pair["owner"]):
		match_pending_pair = {}
	audio.play("select")
	if id == "shop":
		_close_modal()
		_open_panel("home")
		return
	if U["busy"] or id == null:
		return
	if modal.visible:
		_close_modal()
	U["open"] = false
	U["care"] = null
	pop.visible = false
	stick_release()
	render()
	if not world.go_to_zone(id):
		toast("이곳에서는 길을 찾지 못했어요. 조금 이동한 뒤 다시 시도해 주세요")


# ───────────────────────── 조이스틱 ─────────────────────────
func _on_stick_input(e: InputEvent) -> void:
	var center := stick.size / 2
	if (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
		stick_touch = e.index if e is InputEventScreenTouch else 0
		_stick_move(e.position - center)
	elif e is InputEventScreenDrag or (e is InputEventMouseMotion and stick_touch >= 0):
		if stick_touch >= 0:
			_stick_move(e.position - center)
	elif (e is InputEventScreenTouch and not e.pressed) or (e is InputEventMouseButton and not e.pressed):
		stick_release()


func _stick_move(d: Vector2) -> void:
	var v := Preferences.stick_vector(d.x, d.y, 30.0)
	stick_knob.position = Vector2((STICK - KNOB) / 2, (STICK - KNOB) / 2) + Vector2(v["knobX"], v["knobY"])
	world.stick = Vector2(v["x"], v["y"])
	if v["x"] != 0 or v["y"] != 0:
		world.cancel_journey(true)


func stick_release() -> void:
	stick_touch = -1
	if stick_knob:
		stick_knob.position = Vector2((STICK - KNOB) / 2, (STICK - KNOB) / 2)
	if world:
		world.stick = Vector2.ZERO


# ───────────────────────── 키보드 ─────────────────────────
func handle_escape() -> bool:
	if is_instance_valid(breed_challenge):
		breed_challenge.cancel()
		return true
	if is_instance_valid(board_view):
		if board_view.selected_cat != "":
			board_view.selected_cat = ""
			board_view._render()
			return true
		_close_board()
		return true
	if lab_layer.visible:
		return false
	if U["busy"] and breed_overlay.visible:
		breed_stage.clear()
		return true
	if modal.visible:
		if not U["busy"]:
			_close_modal()
		return true
	if pop.visible:
		pop.visible = false
		return true
	if U["open"] and not U["busy"]:
		_close_panel()
		return true
	if U["care"] != null:
		_close_care()
		return true
	return false


# ───────────────────────── 초당 갱신 ─────────────────────────
func _after_tick() -> bool:
	var before := int(g.coins)
	var done := g.tick()
	var earned := int(g.coins)-before
	if earned>0:
		audio.play("income")
		_coin_float("+%d냥" % earned)
	for c in done:
		toast("%s의 성격은 \"%s\"!" % [c["name"], Personality.PERSONALITIES[c["personality"]]["name"]], true)
	return not done.is_empty()


var _guide_secs := 0
var _guide_from = null


## 이동 안내: 게임이 시작되면 첫 움직임에 또는 4초 뒤에 바로 사라짐
func _tick_guide() -> void:
	if not guide.visible or not world.enabled:
		return
	if _guide_from == null:
		_guide_from = world.player_xz()
	_guide_secs += 1
	if _guide_secs >= 4 or world.player_xz().distance_to(_guide_from) > 0.3:
		var tw := create_tween()
		tw.tween_property(guide, "modulate:a", 0.0, 0.3)
		tw.tween_callback(func(): guide.visible = false; guide.modulate.a = 1.0)
		_mark_guide_seen()


func _every_second() -> void:
	_layout_showcase_ground()
	_tick_guide()
	if U["busy"]:
		return
	var shop_at := g.shop_refresh_at
	var changed := _after_tick()
	coins_btn.text = "%s냥" % _comma(int(g.coins))
	var t := g.now()
	var litter := Wellbeing.litter_state(g.my_cats(), t)
	world.sync_litter(litter)
	if is_instance_valid(litter_label):
		litter_label.text = _litter_summary(litter)
		litter_label.visible = litter["total"] > 0
	for a in activity_labels:
		if is_instance_valid(a["label"]):
			a["label"].text = "🐾 지금: " + world.activity_of(a["id"])
	if pop.visible and pop_kind == "income":
		_render_pop()
	if changed or shop_at != g.shop_refresh_at or (U["open"] and U["tab"] == "home" and U["homeMode"] == "list" and not modal.visible and JSON.stringify(_current_goal()) != U["goalKey"]):
		render()
		return
	for c in countdowns:
		if not is_instance_valid(c["label"]):
			continue
		var left: float = c["until"] - t
		if left <= 0:
			render()
			return
		c["label"].text = c["prefix"] + UIKit.fmt(left) + c["suffix"]
	for b in cooldown_buttons:
		if is_instance_valid(b["button"]):
			if b["until"] <= t:
				render()
				return
			var left2: float = b["until"] - t
			if narrow:
				b["button"].text = UIKit.fmt(left2)
			elif b["button"].get_child_count() > 1 and b["button"].get_child(1) is Label:
				b["button"].get_child(1).text = UIKit.fmt(left2)


func _show_board() -> void:
	if is_instance_valid(board_view): return
	_close_care()
	_close_panel()
	_close_modal()
	world.cancel_journey()
	world.keys = {}
	stick_release()
	world.enabled = false
	board_view = VillageBoard.new().setup(g)
	add_child(board_view)
	board_view.closed.connect(_close_board)
	hud.visible = false
	stick.visible = false

func _close_board() -> void:
	if is_instance_valid(board_view):
		remove_child(board_view)
		board_view.queue_free()
	board_view = null
	hud.visible = true
	world.enabled = true
	_refresh_hud()
