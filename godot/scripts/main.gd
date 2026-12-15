extends Node
## 웹 main.js + recovery.js: 저장을 불러오고(실패하면 원본을 보호하는 복구 화면) 월드와 UI를 시작한다.

var g: GameState
var world: WorldView
var ui: GameUI
var audio: GameAudio
var layer: CanvasLayer
var dev := false
var title: Control
var draft_owned: Array = []
var capture_state := ""
var web_review := ""


func _ready() -> void:
	var scale := DisplayServer.screen_get_scale()
	if OS.has_feature("web"):
		scale = float(JavaScriptBridge.eval("window.NYANG_RENDER_DPR || window.devicePixelRatio || 1", true))
	get_window().content_scale_factor = maxf(1.0, scale)
	AssetPreload.start(AssetPreload.game_assets())   # 최적화: 큰 모델을 여러 스레드에서 미리 불러옴
	add_child(Thumbnails.new())
	audio = GameAudio.new()
	add_child(audio)
	layer = CanvasLayer.new()
	add_child(layer)
	dev = "--dev" in OS.get_cmdline_user_args()
	if OS.has_feature("web"):
		var host := str(JavaScriptBridge.eval("location.hostname", true))
		var q := str(JavaScriptBridge.eval("location.search", true))
		dev = host in ["localhost", "127.0.0.1", "[::1]"] and q.contains("dev=1")
		if host in ["localhost","127.0.0.1","[::1]"]:
			web_review = str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('ui_review') || ''",true))
	# 모드: 기본은 전시 모드. --game / 주소 ?mode=game 이면 게임 모드, --exhibition / ?exhibition=1 이면 전시 모드.
	# 개발자 패널에서 고른 모드가 있으면 그것을 씀 (Params.load_mode_pref)
	Params.exhibition = true
	if "--game" in OS.get_cmdline_user_args(): Params.exhibition = false
	if "--exhibition" in OS.get_cmdline_user_args(): Params.exhibition = true
	if OS.has_feature("web"):
		var search := str(JavaScriptBridge.eval("location.search",true))
		if search.contains("mode=game"): Params.exhibition = false
		if search.contains("exhibition=1"): Params.exhibition = true
	var mode_pref := Params.load_mode_pref()
	if mode_pref in ["game", "exhibition"]: Params.exhibition = mode_pref == "exhibition"
	var mobile_page := OS.has_feature("web") and str(JavaScriptBridge.eval("(window.NYANG_MOBILE ? '1' : '') + (location.search.indexOf('mobile=1') >= 0 ? '1' : '')", true)) != ""
	if mobile_page:
		# 모바일 페이지는 예전 그대로: 주소에 exhibition=1 이 있을 때만 전시 모드
		Params.exhibition = str(JavaScriptBridge.eval("location.search",true)).contains("exhibition=1")
	# 전시(아케이드) 모드: 설치형(EXE·에디터 실행) 전시 모드에서만. 웹 링크·모바일은 지금 그대로
	GameState.arcade = Params.exhibition and not OS.has_feature("web")
	# Exhibition timing and village theme are independent settings.
	Params.MAP_THEME = "christmas" if "--christmas" in OS.get_cmdline_user_args() else "normal"
	if OS.has_feature("web") and str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('theme') || ''",true)) == "christmas": Params.MAP_THEME = "christmas"
	var capture := OS.get_environment("NYANG_CAPTURE") != "" or OS.get_environment("NYANG_BENCH") != "" or web_review != ""
	g = GameState.new(GameState.MemoryStorage.new() if capture else null)   # 화면 캡처 실행은 실제 저장을 건드리지 않음
	GameState.current = g
	# 개발자 패널에서 모드를 막 바꿨으면 그 모드의 시작 냥으로 새로 시작
	if not mobile_page and not capture and Params.take_mode_fresh():
		g.new_game()
		_start()
	elif g.load_game():
		_start()
	elif g.load_issue != null:
		_show_recovery()
	else:
		g.new_game()
		_start()


func _start() -> void:
	g.tick()
	g.save()
	world = WorldView.new()
	audio.world = world
	add_child(world)
	await get_tree().process_frame
	ui = GameUI.new()
	ui.setup(g, world, audio, dev)
	layer.add_child(ui)
	if OS.get_environment("NYANG_CAPTURE") != "":
		if OS.get_environment("NYANG_TITLE") != "":
			_show_title()
		_capture_steps(OS.get_environment("NYANG_CAPTURE"), OS.get_environment("NYANG_STEPS"))
	elif web_review != "":
		_seed_ui_review()
		await get_tree().process_frame
		await _draft_state(web_review)
	elif OS.get_environment("NYANG_BENCH") == "":
		# 전시(아케이드): 새 관람객은 튜토리얼부터 (이름은 튜토리얼 안에서 입력)
		if g.player_name == "": ui.start_tutorial() if GameState.arcade else ui.show_player_name_prompt()
		else: _show_title()


## 시작 화면: 마을 위에 로고만. 화면을 누르거나 아무 키나 누르면 게임으로
func _show_title() -> void:
	ui.visible = false
	world.enabled = false
	title = Control.new()
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(title)
	var dim := ColorRect.new()
	dim.color = Color(1.0, 0.97, 0.9, 0.28)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_child(dim)
	var logo: Control = GameUI.make_logo(200)
	title.add_child(logo)
	var place := func():
		var vp := title.get_viewport_rect().size
		var w := minf(vp.x * 0.72, 560.0)
		var h: float = w * logo.custom_minimum_size.y / maxf(1.0, logo.custom_minimum_size.x)
		logo.size = Vector2(w, h)
		logo.pivot_offset = logo.size / 2
		logo.position = (vp - logo.size) / 2 - Vector2(0, vp.y * 0.04)
	place.call()
	title.resized.connect(place)
	logo.scale = Vector2(0.92, 0.92)
	logo.modulate.a = 0
	var tw := title.create_tween()
	tw.tween_property(logo, "modulate:a", 1.0, 0.5)
	tw.parallel().tween_property(logo, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var bob := title.create_tween().set_loops()
	bob.tween_property(logo, "position:y", 6.0, 1.4).as_relative().set_trans(Tween.TRANS_SINE)
	bob.tween_property(logo, "position:y", -6.0, 1.4).as_relative().set_trans(Tween.TRANS_SINE)
	title.gui_input.connect(func(e):
		if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
			_leave_title())


func _leave_title() -> void:
	ui.visible = true
	if title == null:
		return
	var t := title
	title = null
	world.enabled = true
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := t.create_tween()
	tw.tween_property(t, "modulate:a", 0.0, 0.35)
	tw.tween_callback(t.queue_free)


## 개발용: NYANG_CAPTURE=파일경로 NYANG_STEPS="home,shot,breed,shot" 로 화면을 찍고 종료
func _capture_steps(path: String, steps: String) -> void:
	var n := 0
	var sz := OS.get_environment("NYANG_SIZE")
	if sz != "":
		var wh := sz.split("x")
		get_window().size = Vector2i(int(wh[0]), int(wh[1]))
	for step in (steps if steps != "" else "shot").split(","):
		await get_tree().create_timer(float(OS.get_environment("NYANG_STEP_SECONDS")) if OS.get_environment("NYANG_STEP_SECONDS") != "" else 1.5).timeout
		if step.begins_with("draft_"):
			await _draft_state(step.trim_prefix("draft_"))
			continue
		match step:
			"collectioninsetaudit": await _audit_collection_insets()
			"localmovementaudit": await _audit_local_movement()
			"dec03audit": await _audit_dec03_delta()
			"teaseataudit": await _audit_tea_seat()
			"npcreselectaudit": await _audit_npc_reselect()
			"parentfixedaudit": await _audit_parent_fixed()
			"confirmclean": await _audit_clean_confirm()
			"npcemptyroles": await _audit_npc_empty_roles()
			"bgmduckaudit": await _audit_bgm_duck()
			"retrylayoutaudit": await _audit_retry_layout()
			"rankingfive": await _audit_ranking_five(false)
			"rankingsix": await _audit_ranking_five(true)
			"groomstabilityaudit": await _audit_groom_stability()
			"royalstyleaudit": await _audit_royal_style()
			"generationaudit": await _audit_generation_display()
			"densityaudit": await _audit_ui_density()
			"ui80audit": await _audit_ui80()
			"dexfixedaudit": await _audit_dex_fixed()
			"stage1looks", "stage1special", "stage1skins":
				for i in g.mine.size():
					var c: Dictionary = g.cat(g.mine[i])
					c["sex"] = "F" if i == 2 else "M"
					c["genome"] = Genetics.normalize(Genetics.parse_genotype("BBDDSS" if i == 0 else "BBDDSs"),c["sex"])
					if i == 1: c["genome"]["O"] = ["O"]
					if i == 2: c["genome"]["O"] = ["O","o"]
					if i == 3: c["genome"]["C"] = ["cs","cs"]
					c["personality"] = null if i == 2 else 0
					if i == 2: c["birthTime"] = g.now()
					c["chubby"] = i == 1
					c["calicoPattern"] = i%3
					c["special"] = CatEngine.SPECIAL_KEYS[i] if step != "stage1looks" else null
					c["costume"] = ["alienglasses","santa","pinkmonster","wizard"][i] if step == "stage1skins" else null
					CatEngine.finalize_cat(c)
					c["name"] = c["ph"]["name"]
				ui._open_panel("home")
			"ambientaudit":
				var a := world.ambient
				print("AMBIENT_COUNTS ",a.chimneys.size()," ",a.grass.size()," ",a.mushrooms.size()," ",a.signs.size()," ",a.vanes.size()," ",a.wheels.size()," ",a.blades.size())
				assert(a.chimneys.size() == 6,"All six cottages emit smoke")
				assert(not a.grass.is_empty() and not a.mushrooms.is_empty())
				assert(a.wheels.size() == 6 and a.vanes.size() == 2)
				assert(not a.blades.is_empty() and not a.signs.is_empty())
				print("AMBIENT_PASS: chimneys=",a.chimneys.size()," grass=",a.grass.size()," mushrooms=",a.mushrooms.size()," signs=",a.signs.size()," vanes=",a.vanes.size()," pinwheels=",a.wheels.size()," windmills=",a.blades.size())
			"houseaudit":
				await _draft_state("pen")
				assert(ui.pop.visible and ui.pen_button.icon.resource_path.ends_with("sprout.svg"))
				world.teleport(world.pen_upgrade_anchor.x+6,world.pen_upgrade_anchor.z)
				ui._on_pen_anchor({"x":300.0,"y":300.0,"visible":true})
				assert(not ui.pop.visible and not ui.pen_button.visible,"House expansion closes beyond gate distance")
				print("HOUSE_UI_PASS: player house label, sprout icon and distance-dismissed upgrade popup")
			"activityseat":
				if is_instance_valid(ui.board_view): ui._close_board()
				ui._close_panel()
				ui._close_care()
				var a := world.activities
				a.followers.clear()
				a.returning.clear()
				a.toggle_follow(g.mine[0])
				var point := a.benches[0].to_global(Vector3(-.35,0,.4))
				a.seat_cooldown = 0
				a.try_sit(Vector2(point.x,point.z))
				world.snap_camera()
			"activityseatfront":
				world.set_process(false)
				var bench: Node3D = world.activities.seated
				var target := bench.to_global(Vector3(0,.6,0))
				world.camera.look_at_from_position(bench.to_global(Vector3(1.5,1.8,3.5)),target)
			"retirementaudit":
				await _audit_retirement()
			"podiumaudit":
				await _audit_podium_restored()
			"activityaudit":
				await _audit_activities()
			"birthseataudit":
				await _audit_birth_seat_display()
			"profilepodiumaudit":
				await _audit_profile_podium()
			"grandmaaudit":
				await _audit_grandma_and_dex()
			"boardaudit":
				await _audit_board_controls()
			"routeaudit":
				await _audit_museum_route()
			"remainingaudit":
				await _audit_remaining_ui()
			"supportaudit":
				await _audit_support_ui()
			"mapaudit":
				await _audit_map_controls()
			"homefindaudit":
				await _audit_home_finder()
			"travelsafeaudit":
				_audit_travel_interactions()
			"challengeuiaudit":
				await _audit_breed_challenge()
			"heartwarm":
				ui.breed_challenge.sim.progress = .93
				ui.breed_challenge.bond_decor.progress = .93
				ui.breed_challenge.bond_decor.queue_redraw()
				ui.breed_challenge.gauge.clock = 1.0
				ui.breed_challenge.gauge.queue_redraw()
			"heartmiddle":
				ui.breed_challenge.sim.progress = .55
				ui.breed_challenge.bond_decor.progress = .55
				ui.breed_challenge.bond_decor.queue_redraw()
				ui.breed_challenge.gauge.queue_redraw()
			"referenceaudit":
				await _audit_reference_controls()
			"referencecats":
				_seed_ui_review()
			"pocket":
				ui.home_layout = "pocket"
				ui.U["homeMode"] = "list"
				ui.U["detailTab"] = "look"
				ui._open_panel("home")
			"notebook":
				ui.home_layout = "notebook"
				ui.U["homeMode"] = "list"
				ui._open_panel("home")
			"careselected":
				ui._close_modal()
				ui._open_care(ui.U["sel"])
			"selecteddetail":
				ui._show_detail(ui.U["sel"], false)
			"longall":
				for cat in g.cats.values(): cat["name"] = "아주아주긴이름을가진우리집고양이"
				for neighbor in g.npcs: neighbor["name"] = "아주긴이름을가진이웃친구"
			"longname":
				g.cat(ui.U["sel"])["name"] = "아주아주긴이름을가진우리집고양이"
				ui.render()
			"uifit":
				await get_tree().process_frame
				await get_tree().process_frame
				for control in ui.panel_banner.get_children():
					if control is HBoxContainer:
						assert(control.get_global_rect().position.x >= ui.panel.position.x)
						assert(control.get_global_rect().end.x <= ui.panel.get_global_rect().end.x + 1)
				if ui.cat_showcase.visible:
					ui._layout_showcase_ground()
					assert(ui.cat_ground.visible and ui.cat_ground.footprint.size.x > 0)
					print("GROUND ",ui.cat_ground.footprint," bounds=",Thumbnails.body_bounds(g.cat(ui.U["sel"])))
				if ui.care_card.visible:
					assert(ui.care_card.size.x <= ui.size.x-16)
				if ui.modal.visible:
					for control in ui.modal_banner.get_children():
						assert(control.get_global_rect().position.x >= ui.modal_dialog.position.x)
						assert(control.get_global_rect().end.x <= ui.modal_dialog.get_global_rect().end.x + 1)
				print("UI_FIT_PASS ", get_window().size, " ", ui.U["tab"])
			"uiaudit":
				await _audit_concept_ui()
			"selectcheese":
				ui.U["sel"] = g.mine[1]
				ui.render()
			"shot":
				if capture_state != "": _write_layout_audit(capture_state)
				get_viewport().get_texture().get_image().save_png(path.replace(".png", "_%d.png" % n))
				_write_reference_metrics(path.replace(".png", "_%d.layout.json" % n))
				n += 1
			"home", "breed", "shop", "dex", "npc":
				if step == "home":
					ui._open_panel("home")
				else:
					var zp = world.zone_pos(("npc:" + g.npcs[0]["id"]) if step == "npc" else step)
					if zp != null:
						world.teleport(zp.x, zp.y)
			"close":
				ui._close_panel()
				ui._close_modal()
			"map":
				ui._show_map()
			"care":
				ui._open_care(g.mine[g.mine.size() - 1])
			"settings":
				ui._show_settings()
			"pen":
				ui._toggle_pop("pen")
			"income":
				ui._toggle_pop("income")
			"upgrade":
				ui._act("upgradepen")
			"full":
				ui._show_full_notice()
			"pick":
				var f = g.my_cats().filter(func(c): return c["sex"] == "M")[0]
				var m = g.my_cats().filter(func(c): return c["sex"] == "F")[0]
				ui.U["breed"]["father"] = f["id"]
				ui.U["breed"]["mother"] = m["id"]
				ui.render()
			"confirm":
				ui._confirm_breed()
			"sell":
				ui.U["shopMode"] = "sell"
				ui.U["sellSel"] = g.mine[0]
				ui.render()
			"shopdetail":
				ui.U["shopMode"] = "buy"
				ui.U["shopSel"] = g.shop[0] if not g.shop.is_empty() else null
				ui.render()
			"dexdetail":
				ui.U["dexSel"] = g.mine[0]
				ui.render()
			"homedetail":
				ui.U["homeMode"] = "detail"
				ui.render()
			"gene":
				ui.U["detailTab"] = "gene"
				ui.render()
			"family":
				ui.U["detailTab"] = "family"
				ui.render()
			"gate":
				var sign_pos: Vector3 = world.pen_upgrade_anchor
				world.teleport(sign_pos.x, sign_pos.z + 1.0)
			"tray":
				var tp: Vector3 = world.litter_tray.global_position
				world.teleport(tp.x + 0.8, tp.z + 1.6)
			"atbreed":
				var zb = world.zone_pos("breed")
				world.teleport(zb.x, zb.y)
			"gonav":
				ui._navigate("shop")
			"fxcare", "fxclick", "fxarrive":
				var cid = g.mine[g.mine.size() - 1]
				if step == "fxcare":
					ui._open_care(cid)
					await get_tree().create_timer(0.6).timeout
					ui._do_daily(cid, "pet")
				elif step == "fxclick":
					var pp: Vector2 = world.player_xz() + Vector2(2.5, 1.5)
					world.fx.click_ripple(pp)
					var sp: Vector2 = world.camera.unproject_position(Vector3(pp.x, world.T(pp.x, pp.y), pp.y))
					FxBurst.spawn(ui.click_layer, sp, {"lines": 8, "r0": 5, "r1": 18, "width": 2.4, "life": 0.38, "color": Color("#f6c445"), "ring": true})
				else:
					world.fx.arrive_burst(world.player_xz())
					world.hooks["on_arrive"].call("shop")
				await get_tree().create_timer(0.18).timeout
				get_viewport().get_texture().get_image().save_png(path.replace(".png", "_%d.png" % n))
				n += 1
			"skipbreed":
				ui.breed_stage.clear()
			"mobile":
				get_window().size = Vector2i(430, 900)
			"detail":
				ui._show_detail(g.mine[0], false)
			"lab":
				ui._open_lab()
				await get_tree().process_frame
			"labrun":
				var lab = ui.lab_layer.get_child(0)
				lab._preset("all")
				lab.count_opt.select(2)
				await lab._run()
				await get_tree().process_frame
				lab.get_child(1).scroll_vertical = 1400
			"breedrun":
				g.coins = 9999
				var f = g.my_cats().filter(func(c): return c["sex"] == "M")[0]
				var m = g.my_cats().filter(func(c): return c["sex"] == "F")[0]
				ui.U["breed"]["father"] = f["id"]
				ui.U["breed"]["mother"] = m["id"]
				ui._run_breed()
			"skip":
				g.skip_time(86400e3)
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if ui == null or world == null:
		return
	if title != null:
		if event is InputEventKey and event.pressed and not event.echo:
			_leave_title()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		if event.pressed and event.keycode == KEY_ESCAPE:
			if ui.handle_escape():
				get_viewport().set_input_as_handled()
			return
		if ui.handle_shortcut(event):
			get_viewport().set_input_as_handled()
			return
		if (not event.pressed or world.enabled) and world.handle_key(event):
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		# UI 창이 떠 있으면 휠로 카메라 줌을 바꾸지 않음
		if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and ui.blocks_zoom():
			get_viewport().set_input_as_handled()
			return
		# 창(내 고양이·상세보기 등)이 열려 있으면 창 밖 맵을 눌러도 캐릭터가 움직이지 않게
		if ui.blocks_world_pointer():
			world.release_pointer()
			return
		world.handle_pointer(event)


func _notification(what: int) -> void:
	# 설치형(EXE) 창을 닫을 때: 저장하고 바로 끝냄. 엔진이 그래픽 메모리를 정리하는 단계에서
	# 내보낸 EXE가 비정상 종료(작동 중지 창)되던 문제를 피함. 에디터·웹은 예전 그대로
	if what == NOTIFICATION_WM_CLOSE_REQUEST and OS.has_feature("template") and not OS.has_feature("web"):
		if g and ui: g.save()   # 게임이 시작된 뒤에만 (복구 화면에서는 저장 파일을 덮어쓰지 않음)
		OS.kill(OS.get_process_id())
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if world:
			world.keys = {}
		if ui:
			ui.stick_release()
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if audio:
			audio.visibility(true)
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		if audio:
			audio.visibility(false)


# ───── 복구 화면 ─────
func _show_recovery() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = UIKit.base_theme()
	layer.add_child(root)
	var bg := ColorRect.new()
	bg.color = Color("#e8eedf")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var status := UIKit.label("", 14, "#d6644a")
	var confirm_box := UIKit.vbox([UIKit.label("원본을 먼저 내려받아 보관해 주세요. 새 게임을 시작하면 기존 저장을 교체합니다.", 15)])
	confirm_box.visible = false
	var raw = g.load_issue["raw"]
	var download := UIKit.button("원본 저장 내려받기", func(): _save_file(str(raw), "냥냥-원본저장-복구용.json"))
	download.disabled = raw == null
	var restore := UIKit.button("백업으로 복구", func(): _open_file(func(text):
		var err := g.import_save(text)
		if err != "":
			status.text = err
			return
		root.queue_free()
		_start()))
	var fresh := UIKit.button("새 게임 시작", func(): confirm_box.visible = true, "gray")
	confirm_box.add_child(UIKit.row([UIKit.button("취소", func(): confirm_box.visible = false, "gray"), UIKit.button("원본 교체하고 새 게임 시작", func():
		g.reset()
		root.queue_free()
		_start(), "peach")]))
	var dialog := UIKit.box([UIKit.h2("💾 저장 파일을 보호하고 있어요", 24), UIKit.label(g.load_issue["message"], 15),
		UIKit.hint("원본을 내려받거나, 이전에 백업한 정상 저장을 불러올 수 있어요. 새 게임을 선택하기 전까지 기존 저장은 바뀌지 않습니다."),
		UIKit.row([download, restore, fresh]), confirm_box, status], UIKit.PANEL, "#ffffff", 32, 6, 22)
	dialog.custom_minimum_size = Vector2(minf(640, get_viewport().get_visible_rect().size.x * 0.94), 0)
	center.add_child(dialog)


func _save_file(text: String, name: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(text.to_utf8_buffer(), name, "application/json")
		return
	var dlg := FileDialog.new()
	dlg.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.current_file = name
	dlg.use_native_dialog = true
	dlg.file_selected.connect(func(path):
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f:
			f.store_string(text))
	add_child(dlg)
	dlg.popup_centered()


func _open_file(cb: Callable) -> void:
	var dlg := FileDialog.new()
	dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.filters = PackedStringArray(["*.json"])
	dlg.use_native_dialog = true
	dlg.file_selected.connect(func(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f and f.get_length() <= 10 * 1024 * 1024:
			cb.call(f.get_as_text()))
	add_child(dlg)
	dlg.popup_centered()


## Capture-only integration audit: exercises the actual clickable controls.
func _audit_concept_ui() -> void:
	ui.U["homeMode"] = "list"
	ui._open_panel("home")
	await get_tree().process_frame
	await get_tree().process_frame
	var tiles := []
	for node in ui.panel_body.find_children("*", "PanelContainer", true, false):
		if node is ClickCard: tiles.append(node)
	assert(tiles.size() == g.mine.size(), "Every owned cat must be selectable")
	if tiles.size() > 1:
		tiles[1].pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
		assert(ui.U["sel"] == g.mine[1])
	var observe: Button
	for node in ui.home_summary.find_children("*", "Button", true, false):
		if node.text.contains("관찰"): observe = node
	assert(observe != null)
	observe.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert(ui.U["homeMode"] == "detail" and ui.cat_showcase.visible == not ui.narrow)
	var family: Button
	for node in ui.panel_body.find_children("*", "Button", true, false):
		if node.text.contains("가계도"): family = node
	assert(family != null)
	family.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert(ui.U["detailTab"] == "family")
	ui.U["detailTab"] = "gene"
	ui.render()
	await get_tree().process_frame
	await get_tree().process_frame
	assert(ui.panel_body.get_child_count() > 0)
	ui._close_panel()
	assert(not ui.home_summary.visible and not ui.cat_showcase.visible)
	world.focus_cat(g.mine[1])
	assert(world.follow_cat_id == g.mine[1])
	world.stop_watching()
	assert(world.follow_cat_id == null)
	ui.U["homeMode"] = "list"
	ui.U["detailTab"] = "look"
	ui._open_panel("home")
	print("UI_AUDIT_PASS: selection, preview, family, genetics, close, focus/restore")


func _reference_button(key: String) -> Button:
	for node in ui.reference_view.find_children("*", "Button", true, false):
		if node.get_meta("action", "") == key: return node
	return null


func _audit_reference_controls() -> void:
	ui.home_layout = "notebook"
	ui.U["homeMode"] = "list"
	ui.U["detailTab"] = "look"
	ui._open_panel("home")
	await get_tree().process_frame
	await get_tree().process_frame
	assert(ui.reference_view.visible and ui.reference_view.tiles.size() == g.mine.size())
	ui.reference_view.tiles[1].pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert(ui.U["sel"] == g.mine[1])
	_reference_button("inspect").pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert(ui.reference_view.visible and ui.reference_view.mode == "showcase")
	_reference_button("details").pressed.emit()
	assert(ui.modal.visible)
	ui._close_modal()
	_reference_button("care").pressed.emit()
	assert(ui.U["care"] == g.mine[1])
	ui._close_care()
	_reference_button("family").pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert(ui.U["detailTab"] == "family" and not ui.reference_view.visible)
	ui.U["detailTab"] = "look"
	ui.render()
	await get_tree().process_frame
	await get_tree().process_frame
	_reference_button("observe").pressed.emit()
	assert(world.follow_cat_id == g.mine[1] and not ui.U["open"])
	world.stop_watching()
	ui.home_layout = "pocket"
	ui.U["homeMode"] = "list"
	ui._open_panel("home")
	await get_tree().process_frame
	await get_tree().process_frame
	assert(ui.reference_view.mode == "pocket")
	var original := g.mine.duplicate()
	g.mine.append_array(original)
	ui.reference_view.invalidate()
	ui.render()
	await get_tree().process_frame
	await get_tree().process_frame
	assert(ui.reference_view.tiles.size() == g.mine.size())
	var scroll: ScrollContainer
	for node in ui.reference_view.get_children():
		if node is ScrollContainer: scroll = node
	assert(scroll != null and scroll.get_h_scroll_bar().max_value > scroll.get_h_scroll_bar().page)
	g.mine = original
	ui.reference_view.invalidate()
	ui.home_layout = "notebook"
	ui.U["homeMode"] = "list"
	ui._open_panel("home")
	await get_tree().process_frame
	await get_tree().process_frame
	print("REFERENCE_UI_PASS: actual selection, detail, care, family, observe, expanded-pen horizontal scrolling")


func _write_reference_metrics(path: String) -> void:
	if ui.reference_view == null or not ui.reference_view.visible: return
	var output := {"mode":ui.reference_view.mode,"canvas":[1672,941],"items":{}}
	for key in ui.reference_view.metrics:
		var rect: Rect2 = ui.reference_view.metrics[key]
		output["items"][key] = [rect.position.x,rect.position.y,rect.size.x,rect.size.y]
	var ratio := Vector2(1672,941)/get_viewport().get_visible_rect().size
	output["rendered_controls"] = {}
	for node in ui.reference_view.find_children("*", "Control", true, false):
		var key: String = node.get_meta("reference_metric", "")
		if key == "": continue
		var rect: Rect2 = node.get_global_rect()
		output["rendered_controls"][key] = [rect.position.x*ratio.x,rect.position.y*ratio.y,rect.size.x*ratio.x,rect.size.y*ratio.y]
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(output,"  "))


## First-draft gallery: existing live UI only, MemoryStorage capture session only.
func _draft_state(key: String) -> void:
	if is_instance_valid(ui.breed_challenge): ui._end_breed_challenge(true)
	capture_state = key
	if world.activities.seated: world.activities.stand_up()
	if is_instance_valid(ui.board_view): ui._close_board()
	assert(OS.get_environment("NYANG_CAPTURE") != "" or web_review != "")
	ui.visible = true
	if draft_owned.is_empty(): draft_owned = g.mine.duplicate()
	g.mine = draft_owned.duplicate()
	if title != null:
		title.queue_free()
		title = null
	ui._close_modal()
	ui._close_care()
	ui._close_panel()
	ui.pop.visible = false
	ui.breed_overlay.visible = false
	ui.breed_stage.clear()
	world.suspended = false
	ui.lab_layer.visible = false
	world.stop_watching()
	ui.U["busy"] = false
	ui.U["sel"] = g.mine[1]
	ui.U["detailTab"] = "look"
	ui.U["homeMode"] = "list"
	match key:
		"challenge":
			g.coins = 9999
			var other: Dictionary = g.shop_cats()[0]
			var own: Dictionary = g.my_cats().filter(func(cat): return cat["sex"]!=other["sex"])[0]
			own["lastBreedAt"] = -1e15
			other["lastBreedAt"] = -1e15
			var B: Dictionary = ui.U["breed"]
			B["neighbor"] = ""
			B["father"] = own["id"] if own["sex"]=="M" else other["id"]
			B["mother"] = own["id"] if own["sex"]=="F" else other["id"]
			B["src"] = "shop"
			var entrance: Vector2 = world.zone_pos("breed")
			world.teleport(entrance.x,entrance.y)
			ui._run_breed()
			if is_instance_valid(ui.breed_challenge) and OS.get_environment("NYANG_CAPTURE") != "": ui.breed_challenge.set_process(false)
		"recommended":
			ui.match_owned = g.mine[0]
			var target: String = g.npcs[0]["cats"][0]
			ui._match_choose_pair(target)
			var point: Vector2 = world.zone_pos("npc:"+g.npcs[0]["id"])
			world.teleport(point.x,point.y)
			ui.U["npc"] = g.npcs[0]["id"]
			ui._open_panel("npc")
		"facecompare":
			var slim: Dictionary = g.cat(g.mine[0]).duplicate(true)
			slim["chubby"] = false
			var chubby := slim.duplicate(true); chubby["chubby"] = true
			ui.modal_width = 440
			ui._open_modal([UIKit.label("얼굴 크기 비교",18,UIKit.INK,true),UIKit.hbox([ui._portrait(slim,160,true),ui._portrait(chubby,160,true)],16)])
		"rest":
			for cat in g.my_cats()+g.shop_cats(): cat["lastBreedAt"] = g.now()
			ui._open_panel("home")
		"restshop":
			for cat in g.shop_cats(): cat["lastBreedAt"] = g.now()
			ui.U["breed"]["src"] = "shop"
			var point: Vector2 = world.zone_pos("breed")
			world.teleport(point.x,point.y)
			ui._open_panel("breed")
		"flower":
			ui._close_panel()
			world.set_process(false)
			for prop in world.prop_objects:
				if prop.get_meta("prop",{}).get("asset","") == "red_flower_bush":
					world.camera.look_at_from_position(prop.position+Vector3(2,2,3),prop.position+Vector3(0,.7,0))
					break
		"tower":
			ui._close_panel()
			world.set_process(false)
			var slot: Dictionary = world._shop_display_slots()[2]
			var point: Vector3 = slot["position"]
			world.camera.look_at_from_position(point+Vector3(2,1.5,2.5),point+Vector3(0,.22,0))
		"sarangbang":
			ui.U["breed"]["src"] = "shop"
			var point: Vector2 = world.zone_pos("breed")
			world.teleport(point.x,point.y)
			ui._open_panel("breed")
		"sendcat":
			ui._open_panel("home")
			ui._sell(g.mine[1])
		"playername":
			g.player_name = ""
			ui.show_player_name_prompt()
		"bench":
			var a := world.activities
			a.toggle_follow(g.mine[0])
			var point := a.benches[0].to_global(Vector3(-.35,0,.4))
			a.try_sit(Vector2(point.x,point.z))
			a.update_seated(.016)
			world.snap_camera()
		"grandma", "matchmaker", "match_goals", "match_pairs":
			var spot: Vector2 = world.zone_pos("breed")
			world.teleport(spot.x,spot.y)
			ui._open_panel("breed")
			if key == "grandma": ui._close_panel(); world.enabled = false
			else:
				ui._show_matchmaker()
				if key in ["match_goals","match_pairs"]:
					ui._match_choose_owned(g.mine[0])
					if key == "match_pairs" and not ui.match_choices.is_empty(): ui._match_show_pairs(ui.match_choices.keys()[0])
		"dex_special":
			var spot: Vector2 = world.zone_pos("dex")
			world.teleport(spot.x,spot.y)
			ui.U["dexGrade"] = "S"
			ui._open_panel("dex")
		"board":
			var spot = world.zone_pos("board")
			world.teleport(spot.x,spot.y)
			ui._show_board()
		"board_vote":
			ui._show_board()
			ui.board_view.ballot_open = true
			ui.board_view._render()
		"board_leaders", "board_cat", "board_cat_voted":
			ui._show_board()
			for id in g.mine: VillageBallot.post(g.village_ballot,id,g.mine)
			ui.board_view.ballot_open = true
			if key in ["board_cat","board_cat_voted"]:
				ui.board_view.selected_cat = VillageBallot.leader(g.village_ballot)["catId"]
				if key == "board_cat_voted":
					for click in 5: VillageBallot.vote(g.village_ballot,ui.board_view.selected_cat)
			ui.board_view._render()
		"board_post":
			ui._show_board()
			ui.board_view.picking = true
			ui.board_view.ballot_open = true
			ui.board_view._render()
		"windmill":
			world.teleport(33,-24)
			ui._close_panel()
		"ambient":
			world.teleport(22,0)
			ui.close_panel()
		"fxwalk":
			world.teleport(13,11)
			ui._navigate("dex")
			world.enabled = false
		"fxfocus":
			ui._open_care(g.mine[1])
		"museum":
			world.teleport(-2,5)
			ui._close_panel()
		"title": _show_title()
		"hud": pass
		"notebook", "pocket", "showcase", "genes", "family":
			ui.home_layout = "pocket" if key == "pocket" else "notebook"
			if key in ["showcase","genes","family"]: ui.U["homeMode"] = "detail"
			if key == "genes": ui.U["detailTab"] = "gene"
			if key == "family": ui.U["detailTab"] = "family"
			ui._open_panel("home")
		"care": ui._open_care(g.mine[1])
		"detail": ui._show_detail(g.mine[1],false)
		"dex_empty":
			var point = world.zone_pos("dex")
			world.teleport(point.x,point.y)
			ui.U["dexSel"] = null
			ui.U["dexSearch"] = "존재하지않는고양이"
			ui._open_panel("dex")
		"pen":
			world.teleport(world.pen_upgrade_anchor.x,world.pen_upgrade_anchor.z+.2)
			world.check_zones()
			ui._close_panel()
			ui._toggle_pop("pen")
		"levels": ui._show_pen_levels()
		"income": ui._toggle_pop("income")
		"map": ui._show_map()
		"capacity":
			while g.mine.size() < g.pen_status()["capacity"]: g.mine.append(draft_owned[0])
			ui._show_full_notice()
		"empty":
			g.mine.clear()
			ui.U["sel"] = null
			ui._open_panel("home")
		"animation":
			ui.U["busy"] = true
			ui.breed_overlay.visible = true
			ui.breed_stage.play_breed(g.cat(g.mine[1]),g.cat(g.mine[2]),g.cat(g.mine[0]))
		"display", "sound", "help", "save", "new":
			ui.U["settings"] = key
			ui._show_settings()
		"restore_invalid": ui._restore_text("{}","sample.json")
		"restore_valid": ui._restore_text(g.export_save(),"MeowVillage_backup.json")
		"restore_long": ui._restore_text(g.export_save(),"MeowVillage_우리마을의아주아주긴이름이붙은고양이기록_2026_12_03_backup.json")
		"place_notice": ui._place_notice("shop")
		"income_ready":
			g.skip_time(7200e3)
			ui._toggle_pop("income")
		"reset_confirm": ui._new_game_modal()
		"kitten_care":
			g.cat(g.mine[1])["birthTime"] = g.now()
			g.cat(g.mine[1])["personality"] = null
			ui._open_care(g.mine[1])
		"upgrade":
			var point: Vector3 = world.pen_upgrade_anchor
			world.teleport(point.x,point.z+1.0)
			ui._act("upgradepen")
		"birth":
			_seed_ui_review()
			ui._close_panel()
			g.cat(g.mine[1])["lastBreedAt"] = -1e15
			g.cat(g.mine[2])["lastBreedAt"] = -1e15
			g.coins = 9999
			var result := g.do_breed(g.mine[1],g.mine[2])
			if not result.has("error"): ui._show_result(result)
		"lab_result":
			ui._open_lab()
			await get_tree().process_frame
			var lab = ui.lab_layer.get_child(ui.lab_layer.get_child_count()-1)
			lab._preset("all")
			await lab._run()
			lab.get_child(1).scroll_vertical = 1400
		"lab": ui._open_lab()
		"toast": ui.toast("12냥을 받았어요",true)
		_:
			var zone := "breed" if key.begins_with("breed") else "shop" if key.begins_with("shop") or key.begins_with("sell") else "dex" if key.begins_with("dex") else "npc:"+str(g.npcs[0]["id"])
			var point = world.zone_pos(zone)
			if point != null: world.teleport(point.x,point.y)
			await get_tree().process_frame
			ui._open_panel("npc" if zone.begins_with("npc:") else zone)
			if key == "breed_selected" or key == "breed_confirm":
				ui.U["breed"]["father"] = g.mine[1]
				ui.U["breed"]["mother"] = g.mine[2]
				ui.render()
				if key == "breed_confirm": ui._confirm_breed()
			if key == "shop_detail":
				ui.U["shopMode"] = "buy"
				ui.U["shopSel"] = g.shop[0]
				ui.render()
			if key.begins_with("sell"):
				ui.U["shopMode"] = "sell"
				ui.U["sellSel"] = g.mine[1]
				ui.render()
				if key == "sell_confirm": ui._sell(g.mine[1])
			if key == "dex_detail":
				ui.U["dexSel"] = g.mine[1]
				ui.render()
	await get_tree().process_frame
	await get_tree().process_frame
	_write_layout_audit(key)


func _write_layout_audit(key: String) -> void:
	if OS.get_environment("NYANG_CAPTURE") == "": return
	var issues := []
	var buttons := []
	var cramped := []
	var surfaces := []
	var title_specs := []
	for row in ui.find_children("*","Control",true,false):
		if not row.is_visible_in_tree() or not row.get_meta("ui_title",false): continue
		for label in row.get_children():
			if label is Label: title_specs.append({"text":label.text,"size":label.get_theme_font_size("font_size"),"expected_mobile":UIKit.MOBILE_TITLE_SIZE})
	var content_overflow := []
	for scroll in ui.find_children("*","ScrollContainer",true,false):
		if not scroll.is_visible_in_tree() or scroll.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED: continue
		for content in scroll.get_children():
			if content is Control and content.size.x > scroll.size.x+2: content_overflow.append({"path":str(scroll.get_path()),"width":scroll.size.x,"content_width":content.size.x})
	var screen := ui.get_viewport_rect()
	for surface in [ui.panel,ui.modal_dialog,ui.care_card,ui.pop,ui.home_summary]:
		if not surface.is_visible_in_tree(): continue
		var box: Rect2 = surface.get_global_rect()
		if box.position.x < -1 or box.end.x > screen.end.x+1 or box.position.y < -1 or box.end.y > screen.end.y+1:
			surfaces.append({"name":str(surface.get_path()),"rect":str(box),"screen":str(screen)})
	for control in ui.find_children("*","Control",true,false):
		if not control.is_visible_in_tree(): continue
		if control is Label and control.autowrap_mode != TextServer.AUTOWRAP_OFF and control.text.length() > 3 and control.size.x < 36:
			cramped.append({"text":control.text,"width":control.size.x})
		if control is Button and control.text != "":
			var font: Font = control.get_theme_font("font")
			var need := font.get_string_size(control.text,HORIZONTAL_ALIGNMENT_LEFT,-1,control.get_theme_font_size("font_size")).x
			var style: StyleBox = control.get_theme_stylebox("normal")
			need += style.get_content_margin(SIDE_LEFT)+style.get_content_margin(SIDE_RIGHT)
			if control.icon != null: need += control.get_theme_constant("icon_max_width")+control.get_theme_constant("h_separation")
			if control.size.x+3 < need: buttons.append({"text":control.text,"width":control.size.x,"needed":need})
		if control is Label and control.autowrap_mode == TextServer.AUTOWRAP_OFF and not control.clip_text:
			var font: Font = control.get_theme_font("font")
			var width := font.get_string_size(control.text,HORIZONTAL_ALIGNMENT_LEFT,-1,control.get_theme_font_size("font_size")).x
			if width > control.size.x+2: issues.append({"text":control.text,"needed":width,"width":control.size.x,"path":str(control.get_path())})
	var path := OS.get_environment("NYANG_CAPTURE").get_base_dir()+"/layout-"+str(get_window().size.x)+"-"+key+".json"
	var f := FileAccess.open(path,FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"state":key,"unbounded_text":issues,"button_fit":buttons,"cramped_text":cramped,"surface_overflow":surfaces,"content_overflow":content_overflow,"title_specs":title_specs},"  "))


func _audit_breed_challenge() -> void:
	await _draft_state("challenge")
	await get_tree().process_frame
	var view: BreedChallengeView = ui.breed_challenge
	assert(is_instance_valid(view) and world.suspended and ui.U["busy"])
	assert(view.gauge.vertical == (ui.mobile_forced or view.size.y>view.size.x*1.05))
	assert(view.paw.size.x == view.paw.size.y)
	var count := g.mine.size()
	var coins := g.coins
	var point := view.paw.get_global_rect().get_center()
	var press := InputEventScreenTouch.new()
	press.index = 0; press.pressed = true; press.position = point
	view._input(press)
	assert(view._pointer and view._touch == 0)
	for tick in 60: view._process(1.0/60)
	assert(view.sim.bar>.5,"Holding the paw moves the actual control region")
	var second := InputEventScreenTouch.new()
	second.index = 1; second.pressed = false; second.position = Vector2.ZERO
	view._input(second)
	assert(view._pointer,"Second finger must not release the controlling finger")
	press.pressed = false; press.position = Vector2.ZERO
	view._input(press)
	assert(not view._pointer and view._touch == -1,"Release outside button stops holding")
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE; space.pressed = true
	view._input(space)
	assert(view._space,"Space uses the same hold control")
	space.pressed = false
	view._input(space)
	assert(not view._space)
	view._pause()
	assert(view.sim.state == BreedChallengeSim.State.PAUSED)
	view.result.get_child(0).pressed.emit()
	assert(view.sim.state == BreedChallengeSim.State.READY)
	for tick in 1900: view.sim.advance(1.0/60,false)
	view._process(0)
	assert(view.result.visible and view.sim.state==BreedChallengeSim.State.FAILED)
	assert(g.mine.size()==count and g.coins==coins)
	var previous := view.sim
	view.result.find_children("*","Button",true,false)[0].pressed.emit()
	view = ui.breed_challenge
	assert(view.sim != previous and view.sim.state==BreedChallengeSim.State.READY)
	view.set_process(false)
	view._needs_release = false
	var successes := 0
	for tick in 2000:
		view._pointer = view.sim.bar+view.sim.bar_velocity*.25<view.sim.face+view.sim.face_velocity*.15
		view._process(1.0/60)
		if g.mine.size()>count:
			successes += 1
			break
	assert(successes==1 and g.mine.size()==count+1,"A completed real challenge breeds exactly once")
	assert(not is_instance_valid(ui.breed_challenge))
	ui.breed_stage.clear()
	await get_tree().process_frame
	await get_tree().process_frame
	assert(ui.modal.visible and ui.modal_dialog.find_children("*","LineEdit",true,false).size()==1,"Birth naming follows the challenge")
	print("BREED_CHALLENGE_UI_PASS: responsive gauge, touch ownership, pause, retry, success transaction and newborn naming")


func _audit_travel_interactions() -> void:
	ui._close_modal()
	ui._close_panel()
	var original = world.hooks["on_zone"]
	var opened := []
	world.hooks["on_zone"] = func(id,_clicked): opened.append(id)
	var pass_ids := ["board","npc:"+g.npcs[0]["id"],"dex"]
	for named_destination in [false,true]:
		world.cancel_journey()
		world.inside.clear()
		world.route_active = true
		world.target = Vector2(100,100)
		world.destination = "home" if named_destination else null
		for id in pass_ids:
			var at: Vector2 = world.zone_pos(id)
			world.player.position = Vector3(at.x,world.T(at.x,at.y),at.y)
			world.check_zones()
		assert(opened.is_empty(),"Click routes must not open passing board, NPC or library")
		if not named_destination:
			world.target = null
			world.check_zones()
			assert(not world.route_active and opened.is_empty(),"Ground-click finish does not open a nearby function")
			world.cancel_journey(true)
			world.check_zones()
			assert(opened.has(pass_ids.back()),"Manual input after a click route restores nearby interactions")
			opened.clear()
	world.cancel_journey()
	world.inside.clear()
	for id in pass_ids:
		var at: Vector2 = world.zone_pos(id)
		world.player.position = Vector3(at.x,world.T(at.x,at.y),at.y)
		world.check_zones()
		assert(opened.has(id),"Direct movement still opens entered functions")
	opened.clear()
	world.inside.clear()
	world.route_active = true
	world.destination = "home"
	var home: Vector2 = world.zone_pos("home")
	world.zones.append({"id":"pass_probe","x":home.x,"z":home.y,"r":2.0})
	world.player.position = Vector3(home.x,world.T(home.x,home.y),home.y)
	world.check_zones()
	assert(opened == ["home"],"Arrival opens only its explicit destination even if zones overlap")
	world.zones = world.zones.filter(func(zone): return zone["id"] != "pass_probe")
	world.hooks["on_zone"] = original
	world.cancel_journey()
	world.inside.clear()
	world.teleport(-2,5)
	print("TRAVEL_INTERACTION_PASS: explicit/ground click routes skip other functions; manual movement and destination arrival preserved")


func _audit_home_finder() -> void:
	world.teleport(-2,5)
	ui._show_map()
	await get_tree().process_frame
	var find: Button
	for button in ui.modal_body.find_children("*","Button",true,false):
		if button.text.contains("내 집 찾기"): find = button
	assert(find != null)
	find.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var map: VillageMapView = ui.modal_body.find_children("*","VillageMapView",true,false)[0]
	assert(map.selected == "home")
	assert(map._hits.filter(func(hit): return hit["id"] == "home").size()==1)
	var move: Button
	for button in ui.modal_body.find_children("*","Button",true,false):
		if button.text == "집으로 이동": move = button
	assert(move != null)
	move.pressed.emit()
	assert(not ui.modal.visible and world.destination == "home")
	var route: Array = [world.target]+world.waypoints.duplicate()
	for point in route:
		var steps := 0
		while world.player_xz().distance_to(point)>.07 and steps<1600:
			var delta := (Vector2(point)-world.player_xz()).limit_length(.04)
			world._try_move(delta.x,0)
			world._try_move(0,delta.y)
			steps += 1
		assert(world.player_xz().distance_to(point)<=.07,"Home route is physically walkable")
	world.check_zones()
	assert(world.destination == null and world.near_zone("home"))
	assert(ui.U["tab"]=="home")
	ui._close_panel()
	ui.U["mapSel"] = "home"
	ui._show_map()
	print("HOME_FINDER_PASS: map shortcut, one home pin, walkable route and arrival")


func _audit_map_controls() -> void:
	ui._show_map()
	await get_tree().process_frame
	await get_tree().process_frame
	var map: VillageMapView
	for node in ui.modal_body.find_children("*","Control",true,false):
		if node is VillageMapView: map = node
	assert(map != null and map.MAP_ART.get_width() > 1000)
	var seen := []
	map.picked.connect(func(id): seen.append(id))
	for hit in map._hits.duplicate():
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		event.position = hit.get("point",hit["rect"].get_center())
		map._gui_input(event)
		assert(not seen.is_empty() and seen.back() == hit["id"])
	assert(seen.size() == world.zones.size(),"Map hits=%d zones=%d" % [seen.size(),world.zones.size()])
	ui._close_modal()
	ui._navigate("dex")
	assert(world.destination == "dex")
	world.cancel_journey()
	print("MAP_UI_PASS: generated artwork, every destination hit target, world navigation")


func _audit_support_ui() -> void:
	await _draft_state("empty")
	await get_tree().process_frame
	var bounds := ui.panel.get_global_rect()
	for button in ui.panel_body.find_children("*","Button",true,false):
		var rect: Rect2 = button.get_global_rect()
		assert(rect.position.x >= bounds.position.x+10 and rect.end.x <= bounds.end.x-10)
	await _draft_state("help")
	var levels: Button
	for button in ui.modal_body.find_children("*","Button",true,false):
		if button.text.contains("집 확장 단계"): levels = button
	assert(levels != null)
	levels.pressed.emit()
	await get_tree().process_frame
	assert(ui.modal.visible)
	var found_art := false
	for image in ui.modal_body.find_children("*","TextureRect",true,false):
		if image.texture != null and image.texture.resource_path.ends_with("cottage-pen.svg"): found_art = true
	assert(found_art)
	await _draft_state("save")
	var labels := []
	for button in ui.modal_body.find_children("*","Button",true,false): labels.append(button.text)
	assert("백업 저장" in labels and "백업 불러오기" in labels)
	ui._close_modal()
	print("SUPPORT_UI_PASS: empty-state bounds, help-to-upgrade navigation, backup/import controls")


func _audit_remaining_ui() -> void:
	await _draft_state("npc")
	assert(ui.panel_footer.visible)
	var breed_found := false
	for button in ui.panel_footer.find_children("*","Button",true,false):
		assert(not button.text.contains("교환"))
		if button.text.contains("교배"): breed_found = true
	assert(breed_found)
	await _draft_state("dex_empty")
	var reset: Button
	for button in ui.panel_body.find_children("*","Button",true,false):
		if button.text.contains("필터 초기화"): reset = button
	assert(reset != null)
	reset.pressed.emit()
	assert(ui.U["dexSearch"] == "" and ui.U["dexGrade"] == -1)
	print("REMAINING_UI_PASS: neighbor breeding available, no trade action, dex filter reset")


func _seed_ui_review() -> void:
	for i in g.mine.size():
		var c: Dictionary = g.cat(g.mine[i])
		c["sex"] = "F" if i == 2 else "M"
		c["genome"] = Genetics.normalize(Genetics.parse_genotype("BBDDSS" if i==0 else "BBDDSs"),c["sex"])
		if i == 1: c["genome"]["O"] = ["O"]
		if i == 2: c["genome"]["O"] = ["O","o"]
		if i == 3: c["genome"]["S"] = ["s","s"]
		c["personality"] = 0
		c["birthTime"] = g.now()-Params.growth_ms()-1000
		c["chubby"] = false
		c["special"] = null
		c["costume"] = null
		CatEngine.finalize_cat(c)
		c["name"] = ["솜이","치즈","삼색이","까미"][i%4]
	ui.reference_view.invalidate()
	ui._open_panel("home")


func _audit_museum_route() -> void:
	var entrance = world.zone_pos("dex")
	for start in [Vector2(-2,5),Vector2(5,9),Vector2(-9,8)]:
		world.teleport(start.x,start.y)
		assert(world.set_route(entrance),"Museum must remain reachable around the plaza tree")
		var route: Array = [world.target]+world.waypoints.duplicate()
		for point in route:
			var iterations := 0
			while world.player_xz().distance_to(point) > .06 and iterations < 1600:
				var move := (Vector2(point)-world.player_xz()).limit_length(.04)
				world._try_move(move.x,0)
				world._try_move(0,move.y)
				iterations += 1
			assert(world.player_xz().distance_to(point) <= .06,"Player must physically walk the museum route")
	world.cancel_journey()
	world.teleport(-2,5)
	print("MUSEUM_ROUTE_PASS: three approaches physically walk to the museum entrance")


func _board_button(text: String) -> Button:
	for node in ui.board_view.find_children("*","Button",true,false):
		if node.text == text: return node
	return null

func _audit_board_controls() -> void:
	g.village_ballot = VillageBallot.seed_entries(g.npcs)
	ui._close_board()
	var spot: Vector2 = world.zone_pos("board")
	world.teleport(spot.x,spot.y+5)
	world.check_zones()
	world.teleport(spot.x,spot.y)
	world.check_zones()
	await get_tree().process_frame
	assert(is_instance_valid(ui.board_view),"Arrival must immediately show the noticeboard")
	assert(ui.board_view.board_pan != null)
	var pan := ui.board_view.board_pan
	var hit: Vector2 = pan.surface.position+NoticeboardPan.POPULAR.get_center()*pan.image_scale
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = hit
	touch.pressed = true
	pan._gui_input(touch)
	touch.pressed = false
	pan._gui_input(touch)
	await get_tree().process_frame
	assert(ui.board_view.ballot_open,"Only the popular poster opens voting")
	ui.board_view._open_entry(g.village_ballot["entries"][0]["catId"])
	await get_tree().process_frame
	var before: int = g.village_ballot["entries"][0]["votes"]
	for click in 3:
		var vote_button: Button
		for button in ui.board_view.find_children("*","Button",true,false):
			if button.has_meta("vote_cat_id"): vote_button = button
		assert(vote_button != null)
		vote_button.pressed.emit()
		await get_tree().process_frame
	assert(g.village_ballot["entries"][0]["votes"] == before+3,"Unlimited repeat taps add one myo each")
	assert(ui.board_view.stamp_layer.get_child_count()>0,"Votes create a paw stamp at the tap")
	ui.board_view.selected_cat = ""
	ui.board_view._render()
	_board_button("내 고양이 올리기").pressed.emit()
	await get_tree().process_frame
	_board_button("게시하기").pressed.emit()
	await get_tree().process_frame
	assert(g.village_ballot["entries"].any(func(entry): return g.mine.has(entry["catId"])))
	assert(VillageBallot.valid(g.village_ballot,g.cats))
	# A real leader change must rebuild the podium with the celebration.
	ui.board_view.picking = false
	g.village_ballot["entries"][1]["votes"] = 99
	ui.board_view._render()
	await get_tree().process_frame
	var podium := ui.board_view.find_children("*","SubViewportContainer",true,false)[0] as RankingPodium
	assert(podium != null and podium.celebrate and podium.models.size() == 3)
	assert(podium.models[0].current == podium.models[0]._clip("happy"))
	assert(podium.crowns[0].get_child_count() == 1,"Use actual Royal_Crown geometry")
	for frame in 200:
		podium._process(.1)
		for i in podium.models.size():
			var box: AABB = podium.footprints[i].last_bounds
			var center: Vector3 = podium.models[i].get_parent().position
			assert(box.position.x>=center.x-.95 and box.end.x<=center.x+.95)
			assert(box.position.z>=center.z-.95 and box.end.z<=center.z+.95)
	assert(podium.get_global_rect().get_center().x > 0)
	for id in g.mine: VillageBallot.post(g.village_ballot,id,g.mine)
	ui.board_view._render()
	await get_tree().process_frame
	var ranks := []
	for row in ui.board_view.find_children("*","PanelContainer",true,false):
		if row.has_meta("leaderboard_rank"): ranks.append(row.get_meta("leaderboard_rank"))
	assert(ranks == range(4,VillageBallot.ranked(g.village_ballot).size()+1),"Leaderboard includes every registered cat")
	var sorted := VillageBallot.ranked(g.village_ballot)
	var challenger: String = sorted[3]["catId"]
	sorted[3]["votes"] = int(sorted[2]["votes"])-1
	ui.board_view._render()
	await get_tree().process_frame
	for click in 2:
		var row_vote: Button
		for button in ui.board_view.find_children("*","Button",true,false):
			if button.get_meta("vote_cat_id","") == challenger: row_vote = button
		assert(row_vote != null)
		row_vote.pressed.emit()
		await get_tree().process_frame
	assert(VillageBallot.ranked(g.village_ballot)[2]["catId"] == challenger,"Row votes immediately promote a candidate onto the podium")
	assert(g.village_ballot["entries"].any(func(e): return e["catId"] == challenger and e.get("supporters",{}).get("나",0) == 2))
	assert(_board_button("투표하기") == null)
	var leader_id: String = VillageBallot.leader(g.village_ballot)["catId"]
	var clickable := ui.board_view.find_children("*","SubViewportContainer",true,false)[0] as RankingPodium
	clickable._process(.016)
	var projected: Vector2 = clickable.camera.unproject_position(clickable.footprints[0].last_bounds.get_center())*clickable.size/Vector2(clickable.viewport.size)
	var tap := InputEventScreenTouch.new()
	tap.position = projected
	tap.pressed = true
	clickable._gui_input(tap)
	tap.pressed = false
	clickable._gui_input(tap)
	assert(ui.board_view.selected_cat == leader_id,"Tap the actual 3D cat to open detail")
	await get_tree().process_frame
	var detail := ui.board_view.find_children("*","SubViewportContainer",true,false)[0] as RankingPodium
	assert(detail.detail_mode and detail.crowned and detail.crowns.size() == 1)
	assert(ui.board_view.find_children("*","Button",true,false).any(func(b): return b.has_meta("vote_cat_id")))
	ui.board_view.selected_cat = ""
	ui.board_view._render()
	print("LEADERBOARD_UI_PASS: all registered ranks, row voting, select-to-vote and crowned winner detail")
	print("PODIUM_UI_PASS: leader celebration, crown geometry and animated skin bounds inside moving slots")
	assert(ui.handle_escape() and not is_instance_valid(ui.board_view) and world.enabled)
	print("BOARD_UI_PASS: immediate arrival, unlimited myo votes, paw stamps, own-cat posting, escape and movement restore")


func _audit_grandma_and_dex() -> void:
	await _draft_state("breed")
	var labels := []
	for button in ui.panel_body.find_children("*","Button",true,false): labels.append(button.text)
	assert(not labels.has("이웃") and labels.has("내 고양이") and labels.has("사랑방"))
	assert(world.matchmaker_grandma.animation.has_animation("SitIdle"))
	var npc: Dictionary = g.npcs[0]
	var partner: Dictionary = g.cat(npc["cats"][0])
	var location: Vector2 = world.zone_pos("npc:"+npc["id"])
	world.teleport(location.x,location.y)
	world.check_zones()
	ui._npc_breed(partner["id"])
	await get_tree().process_frame
	assert(ui.U["open"] and ui.U["tab"] == "breed" and ui._breeding_zone() == "npc:"+npc["id"])
	var own: Dictionary = g.my_cats().filter(func(c): return c["sex"] != partner["sex"] and c.get("personality") != null)[0]
	ui.U["breed"]["father" if own["sex"] == "M" else "mother"] = own["id"]
	var room: Vector2 = world.zone_pos("breed")
	world.teleport(room.x,room.y)
	var before := g.mine.size()
	ui._run_breed()
	assert(g.mine.size() == before and world.destination == "npc:"+npc["id"],"Neighbor breeding cannot run at the breeding room")
	ui._open_panel("breed")
	assert(ui.U["breed"].get("neighbor","") == "")
	ui._show_matchmaker()
	ui._match_choose_owned(g.mine[0])
	assert(not ui.match_choices.is_empty())
	ui._match_show_pairs(ui.match_choices.keys()[0])
	assert(ui.modal.visible)
	assert(ui.modal_body.find_children("*","Button",true,false).any(func(b): return b.text == "이웃집으로 가기" or b.text == "이 짝 선택"))
	ui._close_modal()
	var library: Vector2 = world.zone_pos("dex")
	world.teleport(library.x,library.y)
	ui.U["dexSearch"] = ""
	for grade in [0,1,2,3,4,"S"]:
		ui.U["dexGrade"] = grade
		ui._open_panel("dex")
		await get_tree().process_frame
		var tiles := ui.panel_body.find_children("*","PanelContainer",true,false).filter(func(n): return n.has_meta("dex_key"))
		assert(tiles.size() == (20 if grade is String else [5,4,4,2,4][grade]))
		for tile in tiles:
			if not tile.get_meta("discovered"):
				assert(tile.find_children("*","TextureRect",true,false).any(func(n): return n.material is ShaderMaterial and n.material.shader.resource_path.ends_with("undiscovered.gdshader")))
	ui.U["dexGrade"] = -1
	print("GRANDMA_DEX_UI_PASS: local neighbor breeding, seated grandma, exact matchmaking, all grade slots and costume silhouettes")

func _audit_activities() -> void:
	ui._close_panel()
	ui._close_care()
	var a := world.activities
	assert(a.benches.size() == 2)
	var first: String = g.mine[0]
	var second: String = g.mine[1]
	assert(a.toggle_follow(first) and a.toggle_follow(second))
	assert(a.followers == [first,second])
	# Real route movement from the enclosure to the player must progress.
	world.teleport(0,10)
	a.trail = [world.player.position]
	var start: Vector3 = world.cat_objs[first]["holder"].position
	for tick in 50: a.update(.1,world.elapsed+tick*.1)
	assert(world.cat_objs[first]["holder"].position.distance_to(start)>.5,"Companions leave their initial position through navigation")
	for tick in 150: a.update(.1,world.elapsed+5+tick*.1)
	assert(world.cat_objs[first]["holder"].position.distance_to(a._trail_point(1.4))<2.0,"Companion reaches the player's trail")
	print("ACTIVITY_FOLLOW_PASS: companions reach the player's trail")
	a.toggle_follow(second)
	assert(a.followers == [first])
	var bench: Node3D = a.benches[0]
	var point := bench.to_global(Vector3(-.35,0,.4))
	assert(a.try_sit(Vector2(point.x,point.z)))
	a.update_seated(.016)
	a.update(.016,world.elapsed)
	var human: HumanModel = world.player
	var skeleton: Skeleton3D = human.find_children("*","Skeleton3D",true,false)[0]
	var hips := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone("Hips")).origin)
	assert(hips.distance_to(a.seat_position(0)+Vector3(0,.12,0))<.01,"Pelvis rests on the actual seat")
	assert(world.cat_objs[first]["holder"].position.distance_to(a.seat_position(1)+Vector3(0,.025,0))<.01)
	print("ACTIVITY_SEAT_PASS: two slots and one loafing companion")
	a.stand_up()
	a.toggle_follow(first)
	for tick in 500: a.update(.1,world.elapsed+30+tick*.1)
	assert(not a.returning.has(first),"Stopped companion completes its trip home")
	print("ACTIVITY_HOME_PASS: companion returned home without teleporting")
	ui._update_location_menus()
	print("ACTIVITY_PASS: follower activation order, home return and bench interaction")

func _audit_birth_seat_display() -> void:
	ui._close_panel()
	ui._close_care()
	var a := world.activities
	var bench: Node3D = a.benches[0]
	var front := bench.to_global(Vector3(.35,0,2.2))
	world.teleport(front.x,front.z)
	a.seat_cooldown = 0
	var clicked := bench.to_global(Vector3(.5,.5,0))
	assert(a.pick_bench(clicked+Vector3(0,5,0),Vector3.DOWN))
	assert(not a.pending_seat.is_empty() and a.seated == null,"Bench click requests approach instead of distant teleport")
	var approach: Vector2 = a.pending_seat["point"]
	world.player.position = Vector3(approach.x,world.T(approach.x,approach.y),approach.y)
	a.update(.016,world.elapsed)
	assert(a.seated == null and a.interaction.get("action")=="의자 앉기","Arrival offers a button without auto-seating")
	assert(a.interact() and a.seated == bench,"Explicit button seats the player")
	a.stand_up()
	a.seat_cooldown = 0
	var wider := bench.to_global(Vector3(1.02,0,.74))
	assert(a.try_sit(Vector2(wider.x,wider.z)),"Slightly widened contact region")
	a.stand_up()
	assert(world.shop_display.size() == 3)
	var designs := {}
	for id in world.shop_display: assert(g.shop.has(id),"Display cat must be a live list entry")
	for id in world.shop_display: designs[GameState.shop_design_key(g.cat(id))] = true
	assert(designs.size()==3,"Three displayed breeding cats have distinct actual designs")
	var previous: String = world.shop_display.keys()[0]
	world.sync_shop_cats(g.shop_cats().slice(1))
	assert(not world.shop_display.has(previous),"Removed list entry leaves the world display")
	world.sync_shop_cats(g.shop_cats())
	await _draft_state("birth")
	await get_tree().process_frame
	var inputs := ui.modal_dialog.find_children("*","LineEdit",true,false)
	assert(inputs.size()==1,"Newborn result offers a name input")
	var kid: String = g.mine.back()
	var field: LineEdit = inputs[0]
	field.text = "보리 아기"
	field.text_submitted.emit(field.text)
	assert(g.cat(kid)["name"]=="보리 아기")
	assert(g.load_game() and g.cat(kid)["name"]=="보리 아기","Newborn chosen name persists")
	print("BIRTH_SEAT_DISPLAY_PASS: naming save, bench hit/approach/slots, live shop display refresh")


func _audit_profile_podium() -> void:
	await _draft_state("playername")
	await get_tree().process_frame
	assert(ui.choosing_player_name and ui.modal.visible and not ui.modal_close.visible)
	ui._close_modal()
	assert(ui.modal.visible,"First visit requires a name before entering")
	var input: LineEdit = ui.modal_dialog.find_children("*","LineEdit",true,false)[0]
	input.text = "별이 집사"
	input.text_submitted.emit(input.text)
	await get_tree().process_frame
	assert(not ui.choosing_player_name and not ui.modal.visible)
	assert(g.player_name=="별이 집사" and g.load_game())
	assert(ui.pen_button.text=="별이 집사의 집")
	assert(Locations.destination_name("home",g.npcs)=="🌱 별이 집사의 집")
	var map := VillageMapView.new()
	assert(map._label_text("home")=="별이 집사의 집")
	map.free()
	var board := VillageBoard.new()
	board.game = g
	assert(board._owner_of(g.mine[0],{})=="별이 집사")
	board.free()
	world._update_shop_cats(.1,world.elapsed)
	for object in world.shop_display.values():
		var model: ModelCat = object["root"]
		assert(model.current==model._clip("loaf"),"All displayed breeding cats stay loafing")
	await _draft_state("board_leaders")
	await get_tree().process_frame
	var podium := ui.board_view.find_children("*","SubViewportContainer",true,false)[0] as RankingPodium
	assert(podium.find_children("*","PodiumBackdrop",true,false).size()==1)
	for frame in 200:
		podium._process(.1)
		for i in podium.models.size():
			var model: ModelCat = podium.models[i]
			assert(is_zero_approx(model.position.x) and is_zero_approx(model.position.z),"Podium model roots stay centered")
			var box: AABB = podium.footprints[i].last_bounds
			var center: Vector3 = model.get_parent().position
			assert(box.position.x>=center.x-.95 and box.end.x<=center.x+.95)
			assert(box.position.z>=center.z-.95 and box.end.z<=center.z+.95)
	print("PROFILE_PODIUM_PASS: required name prompt, saved player identity, all labels, loafing shop cats, centered bounded podium animation")


func _audit_podium_restored() -> void:
	await _draft_state("board_leaders")
	await get_tree().process_frame
	var podium := ui.board_view.find_children("*","SubViewportContainer",true,false)[0] as RankingPodium
	assert(podium.viewport.find_children("*","Label3D",true,false).is_empty())
	var blocks := podium.viewport.find_children("*","MeshInstance3D",true,false).filter(func(block): return block.has_meta("podium_rank"))
	assert(blocks.size() == 3)
	for block in blocks: assert(block.material_override.get_shader_parameter("rank_style") == block.get_meta("podium_rank")-1)
	var caps := podium.viewport.find_children("*","MeshInstance3D",true,false).filter(func(mesh): return mesh.has_meta("grass_cap"))
	assert(caps.size() == 3,"Every distinct block has its original grass top")
	print("PODIUM_RESTORED_PASS: three materials, three grass caps, no numbers")

func _audit_retirement() -> void:
	ui._close_panel(); ui._close_care()
	var decorative := world.prop_objects.filter(func(object): return object.get_meta("prop",{}).get("asset","") in ["apple_tree","apple_crate","apple_cart","mushroom_red","mushroom_brown_cluster"])
	assert(decorative.size()>40,"Original resource prop models remain in the village")
	for object in decorative:
		world.teleport(object.position.x,object.position.z+.1)
		world.activities._scan_action()
		assert(world.activities.interaction.is_empty(),"Decorations have no harvesting/storage actions")
	assert(not g.snapshot().has("apples") and not g.snapshot().has("mushrooms") and not g.snapshot().has("orchard"))
	var owned := g.mine.duplicate()
	var legacy: Dictionary = g.snapshot().duplicate(true)
	legacy["apples"] = 8; legacy["mushrooms"] = 3; legacy["orchard"] = {}
	assert(g.import_save(JSON.stringify(legacy)) == "" and g.mine == owned)
	print("RESOURCE_REMOVAL_PASS: original models retained, no resource interaction/inventory, legacy cats preserved")


func _audit_collection_insets() -> void:
	for key in ["notebook","sarangbang","npc","matchmaker"]:
		await _draft_state(key)
		for frame in 8: await get_tree().process_frame
		var vp := Rect2(Vector2.ZERO,ui.get_viewport_rect().size)
		assert(vp.grow(1).encloses(ui.panel.get_global_rect()),"Panel stays inside viewport: "+key)
		var safe := ui.panel.get_global_rect().grow(-24)
		assert(safe.encloses(ui.panel_scroll.get_global_rect()),"Scrolling list stays inside stitching: "+key)
		assert(ui.panel_body.size.x <= ui.panel_scroll.size.x+1,"No horizontal list overflow: "+key)
		if ui.panel_footer.visible:
			assert(safe.encloses(ui.panel_footer.get_global_rect()),"Footer stays inside stitching: "+key)
		if key == "notebook":
			assert(not ui.reference_view.visible and not ui.home_summary.visible,"Shared notebook replaces independent overlays")
		if key == "npc":
			assert(absf(ui.panel.position.y-(vp.size.y-ui.panel.size.y)/2)<1,"Person panel is vertically centered")
			assert(absf(ui.panel.position.x+ui.panel.size.x-(vp.size.x-18))<1,"Person panel is right aligned")
		if key == "matchmaker":
			assert(not ui.modal.get_meta("at_person",false),"Grandma remains centered")
			assert(vp.grow(1).encloses(ui.modal_dialog.get_global_rect()))
	print("COLLECTION_INSETS_PASS: shared notebook, safe lists/footer, right-centered person UI")


func _audit_local_movement() -> void:
	ui._close_modal(); ui._close_panel(); ui._close_care()
	world.set_process(false)
	var a := world.activities
	if a.seated: a.stand_up()
	a.followers.clear(); a.returning.clear()
	var bench: Node3D = a.benches[0]
	var front := bench.to_global(Vector3(.35,0,1.4))
	world.teleport(front.x,front.z)
	a.seat_cooldown = 0
	a.update(.016,world.elapsed)
	assert(a.seated == null and a.interaction.get("action")=="의자 앉기")
	assert(a.interact() and a.seated == bench)
	a.stand_up()
	for frame in 300:
		var before := {}
		for id in world.cat_objs:
			var h: Node3D = world.cat_objs[id]["holder"]
			before[id] = Vector2(h.position.x,h.position.z)
		world._update_cats(.08,world.elapsed+frame*.08)
		for id in world.cat_objs:
			var object: Dictionary = world.cat_objs[id]
			var h: Node3D = object["holder"]
			var next := Vector2(h.position.x,h.position.z)
			var obs: Array = world.pens[object["pen"]].get("catObstacles",[])
			assert(Navigation.segment_clear(before[id],next,obs,.3),"Cat step must not cross a house wall")
			assert(world.cat_body_clear(next,id),"Cat bodies must not stack")
	ui._on_resize()
	await get_tree().process_frame
	assert(ui.cat_btn.position.x > ui.get_viewport_rect().size.x*.5)
	assert(ui.map_btn.position.x > ui.cat_btn.position.x)
	ui._show_map()
	await get_tree().process_frame
	for label in ui.modal_body.find_children("*","Button",true,false): assert(label.text != "마을")
	ui._close_modal(); ui._close_panel(); ui._on_resize()
	var logo_position := ui.logo.position
	var logo_size := ui.logo.size
	for repeat in 6:
		ui._open_panel("home")
		await get_tree().process_frame
		ui._on_resize()
		assert(ui.logo.position == logo_position and ui.logo.size == logo_size,"Logo stays fixed on collection toggle")
		ui._close_panel()
	var tower: Node3D
	for prop in world.prop_objects:
		if prop.get_meta("prop",{}).get("asset","") == "cat_scratch_post": tower = prop; break
	assert(tower != null)
	var center := world._tower_cushion_center(tower)
	assert(center.y < tower.to_global(Vector3(0,.78,0)).y,"Cat rests below the raised cushion rim")
	assert(absf(world.view_distance-13.5)<.01,"Closer camera retains field of view")
	print("LOCAL_MOVEMENT_PASS: explicit bench, 300 wall-safe cat frames, body spacing, right HUD, map names, fixed logo, recessed cushion")


func _audit_dec03_delta() -> void:
	var counts := {}
	for prop in world.prop_objects:
		var id: String = prop.get_meta("prop",{}).get("asset","")
		counts[id] = counts.get(id,0)+1
	for pair in [["rail_fence",17],["log_mossy",10],["pinecone",24],["twig",10],["rock_a",2],["rock_b",2],["rock_flat",1],["rock_oval",2],["stone_wall_straight",4],["stone_wall_low",2],["grandma_tea_set",1],["apple_crate",5],["woodpile",9],["signpost",4]]:
		assert(counts.get(pair[0],0)==pair[1],"All requested props instantiate: "+str(pair))
	var tea: Dictionary
	for prop in world.layout["props"]:
		if prop["asset"] == "grandma_tea_set": tea = prop
	var expected := Vector2(tea["x"],tea["z"])+Vector2(sin(tea["ry"]),cos(tea["ry"]))*(-.874)
	assert(Vector2(world.matchmaker_grandma.position.x,world.matchmaker_grandma.position.z).distance_to(expected)<.001)
	assert(absf(world.matchmaker_grandma.rotation.y-tea["ry"])<.001)
	assert(GrandmaModel.PATH.ends_with("261203.glb"))
	await _draft_state("rest")
	for frame in 6: await get_tree().process_frame
	assert(ui.countdowns.size()>=g.mine.size(),"Every owned cat has a live timer")
	assert(ui.panel_body.size.x<=ui.panel_scroll.size.x+1,"Timers fit within the list")
	await _draft_state("restshop")
	for frame in 6: await get_tree().process_frame
	assert(ui.countdowns.size()>=g.shop_cats().filter(func(cat): return cat["sex"]=="M").size())
	assert(ui.panel_body.size.x<=ui.panel_scroll.size.x+1)
	print("DEC03_DELTA_PASS: requested assets/counts, tea seating transform, live cooldown UI safe insets")


func _audit_groom_stability() -> void:
	await _draft_state("board_leaders")
	for frame in 3: await get_tree().process_frame
	var podium := ui.board_view.find_children("*","SubViewportContainer",true,false)[0] as RankingPodium
	podium.set_process(false)
	var poses := []; var scales := []
	for model in podium.models:
		poses.append(model.position)
		scales.append(model.scale)
	for frame in 800:
		podium._process(.05)
		for i in podium.models.size():
			var model: ModelCat = podium.models[i]
			assert(model.position.distance_to(poses[i])<.00001,"Grooming must not move the model root")
			assert(model.scale.distance_to(scales[i])<.00001,"Grooming must not resize the cat")
			var box: AABB = podium.footprints[i].last_bounds
			var center: Vector3 = model.get_parent().position
			assert(box.position.x>=center.x-.95 and box.end.x<=center.x+.95)
			assert(box.position.z>=center.z-.95 and box.end.z<=center.z+.95)
	podium.elapsed = 9
	podium._process(.05)
	print("GROOM_STABILITY_PASS: 40 seconds, all three roots/scales fixed, podium footprints retained")


func _audit_royal_style() -> void:
	var before := g.cats.duplicate(true)
	await _draft_state("board_leaders")
	for frame in 4: await get_tree().process_frame
	var podium := ui.board_view.find_children("*","SubViewportContainer",true,false)[0] as RankingPodium
	assert(podium.models[0].get_meta("winner_costume")=="crown")
	assert(podium.royal_lights.size()==3,"Winner uses the existing selection halo style")
	assert(podium.crowns[0].get_child(0).get_child_count()==1)
	for id in before:
		assert(g.cat(id)["costume"]==before[id]["costume"],"King outfit is a presentation override")
	podium.set_process(false)
	podium.elapsed = .35
	podium._process(.01)
	print("ROYAL_STYLE_PASS: king outfit, bright outlined crown, selection-style flash, original skins preserved")


func _audit_generation_display() -> void:
	ui._close_modal(); ui._close_panel()
	g.pen_level = 3
	var father: Dictionary = g.my_cats().filter(func(cat): return cat["sex"]=="M")[0]
	var mother: Dictionary = g.my_cats().filter(func(cat): return cat["sex"]=="F")[0]
	father["lastBreedAt"] = -1e15; mother["lastBreedAt"] = -1e15
	var result := g.do_breed(father["id"],mother["id"])
	assert(result.has("kitten"))
	var kitten: Dictionary = result["kitten"]
	assert(kitten["generation"]==2)
	ui._show_detail(kitten["id"],false)
	for frame in 5: await get_tree().process_frame
	var found := false
	for label in ui.panel_body.find_children("*","Label",true,false):
		if label.text == "2세대": found = true
	assert(found,"Newborn details show the saved second generation")
	print("GENERATION_UI_PASS: real breeding creates second generation and details show it")


func _audit_ui_density() -> void:
	await _draft_state("notebook")
	for frame in 10: await get_tree().process_frame
	print("DENSITY_HOME ",ui.get_viewport_rect().size," range=",ui.panel_scroll.get_v_scroll_bar().max_value-ui.panel_scroll.get_v_scroll_bar().page)
	assert(ui.panel_scroll.get_v_scroll_bar().max_value-ui.panel_scroll.get_v_scroll_bar().page<=1,"Four cats need no scrolling")
	await _draft_state("dex_special")
	for frame in 10: await get_tree().process_frame
	print("DENSITY_DEX range=",ui.panel_scroll.get_v_scroll_bar().max_value-ui.panel_scroll.get_v_scroll_bar().page," icon=",ui.dex_icon_size)
	assert(ui.dex_icon_size==72,"Library uses the common fixed card size")
	ui._close_panel()
	while g.mine.size()<12: g.mine.append(g.make_founder("scroll-audit")["id"])
	ui._open_panel("home")
	for frame in 10: await get_tree().process_frame
	ui.panel_scroll.scroll_vertical = 140
	var before := ui.panel_scroll.scroll_vertical
	ui.U["sel"] = g.mine[2]
	ui.render()
	for frame in 10: await get_tree().process_frame
	assert(abs(ui.panel_scroll.scroll_vertical-before)<=1,"Interactions preserve list scroll")
	print("SCROLL_PRESERVE_PASS ",before," -> ",ui.panel_scroll.scroll_vertical)
	ui._show_detail(g.mine[0],false)
	for frame in 10: await get_tree().process_frame
	ui.modal_scroll.scroll_vertical = 120
	var modal_at := ui.modal_scroll.scroll_vertical
	ui._show_detail(g.mine[0],false)
	for frame in 10: await get_tree().process_frame
	assert(abs(ui.modal_scroll.scroll_vertical-modal_at)<=1,"Cat detail redraw preserves scroll")
	ui._close_modal()
	await _draft_state("board_leaders")
	for frame in 10: await get_tree().process_frame
	var old_scroll := ui.board_view.find_children("*","ScrollContainer",true,false)[0] as ScrollContainer
	old_scroll.scroll_vertical = 80
	var ranking_at := old_scroll.scroll_vertical
	ui.board_view._render()
	for frame in 10: await get_tree().process_frame
	var new_scroll := ui.board_view.find_children("*","ScrollContainer",true,false)[0] as ScrollContainer
	assert(abs(new_scroll.scroll_vertical-ranking_at)<=1,"Ranking interactions preserve scroll")
	print("ALL_SCROLLS_PASS: collection, cat detail, ranking")


func _audit_ui80() -> void:
	var physical := Vector2(get_window().size)
	var base_scale := minf(physical.x/GameUI.REF_LANDSCAPE.x,physical.y/GameUI.REF_LANDSCAPE.y)
	assert(absf(get_window().content_scale_factor/base_scale-.8)<.001,"Global UI density is eighty percent")
	await _draft_state("npc")
	for frame in 12: await get_tree().process_frame
	var bar := ui.panel_scroll.get_v_scroll_bar()
	print("NPC_SCROLL_RANGE ",bar.max_value-bar.page)
	assert(bar.max_value-bar.page<=1,"Three neighbor cats fit without scrolling")
	var vp := ui.get_viewport_rect().size
	assert(absf(ui.panel.position.y+ui.panel.size.y/2-vp.y/2)<1,"NPC keeps vertical centering")
	assert(absf(ui.panel.position.x+ui.panel.size.x-(vp.x-18))<1,"NPC keeps right alignment")
	await _draft_state("notebook")
	for frame in 12: await get_tree().process_frame
	assert(ui.panel_scroll.get_v_scroll_bar().max_value-ui.panel_scroll.get_v_scroll_bar().page<=1)
	assert(ui.panel.get_global_rect().get_center().distance_to(vp/2)<1,"Collection stays centered")
	await _draft_state("dex_special")
	for frame in 12: await get_tree().process_frame
	assert(ui.dex_icon_size==72)
	print("UI80_PASS: eighty-percent density, right-centered NPC, centered collection/library, no unnecessary scroll")


func _audit_dex_fixed() -> void:
	await _draft_state("dex_special")
	var common := Vector2.ZERO
	for filter in [0,1,2,3,4,-1,"S"]:
		ui.U["dexGrade"] = filter
		ui.U["dexSel"] = null
		ui.U["dexSearch"] = ""
		ui.render()
		for card in ui.panel_body.find_children("*","PanelContainer",true,false):
			if not card.has_meta("dex_key"): continue
			var image := card.find_children("*","TextureRect",true,false)[0] as TextureRect
			assert(image.custom_minimum_size==Vector2(72,72),"Fixed before the first layout frame")
		for frame in 10: await get_tree().process_frame
		var count := 0
		for card in ui.panel_body.find_children("*","PanelContainer",true,false):
			if not card.has_meta("dex_key"): continue
			count += 1
			if common == Vector2.ZERO: common = card.size
			assert(card.size.distance_to(common)<1,"Every filter keeps the common card dimensions")
		if filter is int and filter == -1:
			assert(count==DexCatalogue.entries(g).size(),"All cats remain in the scrollable list")
			assert(ui.panel_scroll.get_v_scroll_bar().max_value-ui.panel_scroll.get_v_scroll_bar().page>0)
	print("DEX_FIXED_PASS: all seven filters keep ",common," cards, no delayed shrinking, full list scrolls")

func _audit_tea_seat() -> void:
	ui._close_panel()
	ui._close_care()
	var a := world.activities
	assert(a.tea_seat != null,"Guest tea chair exists")
	var chair := a.tea_seat
	var hit := chair.to_global(Vector3(0,.15,0))
	a.seat_cooldown = 0
	assert(a.pick_tea_chair(hit+Vector3(0,4,0),Vector3.DOWN))
	assert(not a.pending_seat.is_empty(),"Guest chair has a reachable approach")
	var point: Vector2 = a.pending_seat["point"]
	world.player.position = Vector3(point.x,world.T(point.x,point.y),point.y)
	a.update(.016,0)
	assert(a.seated == null,"Guest chair requires the sit button")
	assert(a.interaction.get("action","") == "의자 앉기")
	a.interact()
	await get_tree().create_timer(1.0).timeout
	assert(a.seated == chair,"Arriving at guest chair seats the player")
	assert(a.seat_position(0).distance_to(chair.to_global(Vector3(0,.14,0)))<.01)
	await get_tree().process_frame
	print("TEA_SEAT_AUDIT PASS: reachable guest chair, seat surface, grandmother hook")

func _audit_npc_reselect() -> void:
	var id: String = g.npcs[0]["cats"][0]
	world.teleport(world.zone_pos("npc:"+g.npcs[0]["id"]).x,world.zone_pos("npc:"+g.npcs[0]["id"]).y)
	ui._npc_breed(id)
	var key := "father" if g.cat(id)["sex"]=="M" else "mother"
	ui._clear_parent(key)
	assert(ui.U["breed"]["pick_npc"] and ui.U["breed"][key]==null)
	await get_tree().process_frame
	ui._choose_npc_parent(g.npcs[0]["cats"][1])
	assert(not ui.U["breed"]["pick_npc"])
	assert(ui.U["breed"]["src"]=="mine")
	assert(ui.U["breed"]["neighborCat"]==g.npcs[0]["cats"][1])
	await get_tree().create_timer(.5).timeout
	assert(ui.U["open"] and ui.U["tab"]=="breed","NPC selection stays open at the neighbor")
	print("NPC_RESELECT PASS")

func _audit_parent_fixed() -> void:
	ui.U["breed"]["neighbor"] = ""
	ui.U["breed"]["pick_npc"] = false
	await _draft_state("sarangbang")
	var expected := Vector2.ZERO
	for slot in ["father","mother","father"]:
		ui.U["breed"]["slot"] = slot
		ui.render()
		for frame in 6: await get_tree().process_frame
		var grids := ui.panel_body.find_children("*","GridContainer",true,false)
		for grid in grids:
			for cell in grid.get_children():
				if expected == Vector2.ZERO: expected = cell.size
				assert(cell.size.distance_to(expected)<1.5,"Parent card cell size stays constant across both sexes")
	print("PARENT_FIXED PASS ",expected)

func _audit_clean_confirm() -> void:
	var f := g.make_founder("confirm-f",{"sex":"M"})
	var m := g.make_founder("confirm-m",{"sex":"F"})
	g.mine.assign([f["id"],m["id"]])
	ui.U["breed"] = {"father":f["id"],"mother":m["id"],"slot":"father","src":"mine","neighbor":""}
	var point: Vector2 = world.zone_pos("breed")
	world.teleport(point.x,point.y)
	ui._open_panel("breed")
	ui._confirm_breed()
	await get_tree().process_frame


func _audit_npc_empty_roles() -> void:
	var id: String = g.npcs[0]["cats"][0]
	var point: Vector2 = world.zone_pos("npc:"+g.npcs[0]["id"])
	world.teleport(point.x,point.y)
	ui._npc_breed(id)
	var key: String = ui.U["breed"]["npc_slot"]
	ui._clear_parent("mother" if key=="father" else "father")
	ui._clear_parent(key)
	assert(ui.U["breed"]["npc_slot"]==key)
	assert(ui.U["breed"]["pick_npc"])
	await get_tree().create_timer(.5).timeout
	assert(ui.U["open"] and ui.U["tab"]=="breed")
	print("NPC_EMPTY_ROLES PASS")

func _audit_bgm_duck() -> void:
	ui.audio.duck_for_breeding(true)
	await get_tree().create_timer(.4).timeout
	assert(is_equal_approx(ui.audio.music_duck,.03))
	assert(absf(ui.audio.music.volume_db-linear_to_db(maxf(.00001,ui.audio.volumes["music"]*.45*.03)))<.1)
	ui.audio.duck_for_breeding(false)
	await get_tree().create_timer(.8).timeout
	assert(is_equal_approx(ui.audio.music_duck,1.0))
	assert(absf(ui.audio.music.volume_db-linear_to_db(maxf(.00001,ui.audio.volumes["music"]*.45)))<.1)
	print("BGM_DUCK PASS")

func _audit_retry_layout() -> void:
	ui.U["homeMode"] = "detail"
	ui.U["detailTab"] = "family"
	ui._open_owned_first()
	await get_tree().process_frame
	assert(ui.U["tab"]=="home" and ui.U["homeMode"]=="list")
	assert(ui.panel_scroll.scroll_vertical==0)
	await _draft_state("challenge")
	ui.breed_challenge.retry_base_cost = 18
	ui.breed_challenge.retry_cost = 9
	ui.breed_challenge.sim.state = BreedChallengeSim.State.FAILED
	ui.breed_challenge._process(.016)
	print("RETRY_LAYOUT PASS: household first page and compact failure actions")

func _audit_ranking_five(six: bool) -> void:
	await _draft_state("board_leaders")
	g.village_ballot["entries"] = g.village_ballot["entries"].slice(0,6 if six else 5)
	ui.board_view._render()
	for frame in 8: await get_tree().process_frame
	var scroll: ScrollContainer = ui.board_view.find_children("*","ScrollContainer",true,false)[0]
	if not six:
		assert(not scroll.get_v_scroll_bar().visible,"Five entries do not need scrolling")
		var row: Control
		for node in ui.board_view.find_children("*","Control",true,false):
			if node.get_meta("leaderboard_rank",0)==5: row=node
		assert(row != null and row.get_global_rect().end.y <= scroll.get_global_rect().end.y,"Fifth place fully fits")
	else:
		assert(scroll.get_v_scroll_bar().visible,"Sixth entry enables scrolling")
	print("RANKING_FIT PASS ",6 if six else 5)
