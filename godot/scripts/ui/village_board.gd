class_name VillageBoard
extends Control
signal closed
var game: GameState
var picking := false
var stamp_layer: Control
var retained_podium: RankingPodium
var selected_cat := ""
var pending_champion := ""
var message := ""
var scroll_memory := {}
var scroll_context := ""
var scroll_restoring := false
var scroll_revision := 0
var board_rect := Rect2()
var _render_pending := false

func setup(state: GameState) -> VillageBoard:
	game = state
	if game.village_ballot.is_empty():
		game.village_ballot = VillageBallot.seed_entries(game.npcs)
		game.save()
	return self

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_schedule_render)
	stamp_layer = Control.new()
	stamp_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp_layer.z_index = 100
	add_child(stamp_layer)
	_render()

func _schedule_render() -> void:
	if _render_pending: return
	_render_pending = true
	_render.call_deferred()

var ballot_open := false
var guestbook_open := false   # 전시 방명록 (포스트잇을 누르면)
var board_pan: NoticeboardPan
var last_leader_id := ""
var celebrate_leader := false
var leader_face: Texture2D
var poster_name := ""
var poster_font_size := 25
var poster_name_rect := Rect2()
var poster_name_style := UIKit.sb("#f6e6bd",99,1,"#ad8457")
const POSTER_POSITIONS := [Vector2(760,875),Vector2(640,535),Vector2(640,820),Vector2(1225,735),Vector2(1188,565)]
const POSTER_ANGLES := [-2.6,-.8,12.0,1.2,-3.5]
const POSTER_HEIGHTS := [180.0,235.0,245.0,310.0,235.0]
const POSTER_ORDER := [1,2,3,4,0]
const POSTER_PINS := ["#bd6846","#cfa64e","#8ca647","#bd6846","#8ca647"]
const BOARD_IMAGE: Texture2D = preload("res://assets/ui/board/model-front-bare.png")
var poster_image: Texture2D = preload("res://assets/ui/board/christmas-date-clean.png")
const FIGMA_POSTERS: Array[Texture2D] = [preload("res://assets/ui/board/figma-poster-1.png"),preload("res://assets/ui/board/figma-poster-2.png"),preload("res://assets/ui/board/figma-poster-3.png"),preload("res://assets/ui/board/figma-poster-4.png"),preload("res://assets/ui/board/figma-poster-5.png")]

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color(.16,.19,.12,.55))

## 다시 그린 목록의 스크롤을 이전 위치로 (투표할 때마다 맨 위로 돌아가던 문제)
## 내용 높이가 프레임마다 늘어나는 동안 잘려서 0이 되지 않게 몇 프레임 동안 계속 맞춤
func _restore_board_scroll(key: String,revision: int) -> void:
	var target: int = scroll_memory.get(key,0)
	for frame in 6:
		if revision != scroll_revision: return
		for scroll in find_children("*","ScrollContainer",true,false):
			if not scroll.is_queued_for_deletion(): scroll.scroll_vertical = target
		await get_tree().process_frame
	if revision != scroll_revision: return
	scroll_restoring = false


func _render() -> void:
	if not scroll_restoring and scroll_context!="":
		for scroll in find_children("*","ScrollContainer",true,false): scroll_memory[scroll_context] = scroll.scroll_vertical
	scroll_context = "guestbook" if guestbook_open else "detail:"+selected_cat if selected_cat!="" else "picking" if picking else "ranking" if ballot_open else "board"
	scroll_revision += 1
	scroll_restoring = true
	_render_pending = false
	if not is_inside_tree(): return
	if ballot_open and selected_cat == "" and not picking:
		for node in find_children("*","SubViewportContainer",true,false):
			if node is RankingPodium and not node.detail_mode:
				retained_podium = node
				node.get_parent().remove_child(node)
				break
	for child in get_children():
		if child == stamp_layer: continue
		remove_child(child)
		child.queue_free()
	var vp := get_viewport_rect().size
	var space := vp*UIKit.UI_SCALE if ballot_open or guestbook_open else vp
	var mobile := vp.x < 600 or vp.y > vp.x*1.05
	var top := HBoxContainer.new()
	top.position = Vector2(16,12)
	top.size = Vector2(vp.x-32,44)
	top.add_theme_constant_override("separation",10)
	add_child(top)
	if ballot_open or guestbook_open:
		var back := UIKit.icon_button("back",func():
			if guestbook_open: guestbook_open = false; message = ""
			elif selected_cat != "": selected_cat = ""
			else: ballot_open = false; picking = false
			_render(),40,UIKit.CREAM,UIKit.INK)
		back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(back)
	var label := UIKit.label("방명록" if guestbook_open else "인기 고양이 투표" if ballot_open else "마을 게시판",21 if mobile else 24,"#fff5dc",true,false)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(label)
	var close_btn := UIKit.icon_button("close",func(): closed.emit(),40,UIKit.CREAM,UIKit.INK)
	close_btn.set_meta("board_close", true)   # 전시 튜토리얼 화살표가 찾음
	top.add_child(close_btn)
	# 아래에 깔리는 게시판·포스터가 X 버튼 아래쪽을 덮어 클릭이 안 되던 문제: 위쪽 줄을 항상 맨 앞에
	top.call_deferred("move_to_front")
	var current_leader := VillageBallot.leader(game.village_ballot)
	if not current_leader.is_empty():
		var next_id: String = current_leader["catId"]
		celebrate_leader = last_leader_id != "" and last_leader_id != next_id
		if celebrate_leader: pending_champion = next_id
		last_leader_id = next_id
	if not current_leader.is_empty():
		leader_face = Thumbnails.get_crowned_portrait(game.cat(current_leader["catId"]),512,true)
		_prepare_poster_name(game.cat(current_leader["catId"])["name"])
	board_pan = null
	if guestbook_open:
		_render_guestbook(vp,space)
	elif ballot_open and selected_cat != "":
		_render_cat_detail(mobile)
	elif ballot_open:
		var scroll := ScrollContainer.new()
		# 컴퓨터·4등 이상: 2단 (왼쪽 상위 3 + 올리기 버튼 고정, 오른쪽 4등부터 따로 스크롤)
		var wide := _two_columns(mobile)
		var sheet_width := minf(1180,space.x-24)*.9 if wide else minf(760,space.x-24)*.85
		# 컴퓨터: 종이 테두리·옆 탭·그림자가 스크롤 영역에 잘려 오른쪽 모서리가 각지던 것 → 좌우 여유 24
		var slack := 0.0 if mobile else 24.0
		scroll.position = Vector2((vp.x-sheet_width)/2-slack,60)
		scroll.size = Vector2(sheet_width+slack*2,vp.y-72)
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if not wide and (picking or VillageBallot.ranked(game.village_ballot).size()>5) else ScrollContainer.SCROLL_MODE_DISABLED
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		add_child(scroll)
		var paper := _voting_poster(mobile)
		paper.custom_minimum_size.x = sheet_width-12
		var center := CenterContainer.new()
		center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		center.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.add_child(center)
		center.add_child(paper)
	else:
		var surface := Control.new()
		var k := ((space.y-90)/1536.0 if mobile else minf((space.x-24)/2048.0,(space.y-90)/1536.0))*1.2
		surface.draw.connect(func(): _draw_model_front(surface,k))
		board_pan = NoticeboardPan.new()
		board_pan.position = Vector2(0,32)
		board_pan.size = Vector2(vp.x,vp.y-32)
		add_child(board_pan)
		board_pan.setup(surface,k)
		board_pan._initial_position()
		board_pan.popular_pressed.connect(func(): ballot_open = true; _render())
		for i in POSTER_ORDER:
			var tex := FIGMA_POSTERS[i]
			var h: float = POSTER_HEIGHTS[i]
			board_pan.posters.append({"rect": Rect2(POSTER_POSITIONS[i],Vector2(h*tex.get_width()/tex.get_height(),h)),"angle": deg_to_rad(POSTER_ANGLES[i]),"texture": tex})
		board_pan.poster_pressed.connect(_show_poster)
		if GameState.arcade:
			for it in STICKIES: board_pan.stickies.append({"rect": it[0], "angle": deg_to_rad(it[2])})
			board_pan.sticky_pressed.connect(_show_guestbook)
	queue_redraw()
	_restore_board_scroll(scroll_context,scroll_revision)

## 건의 05: 포스터를 누르면 화면 가운데 크게 (아무 데나 누르면 닫힘)
var poster_view: Control
func _show_poster(tex: Texture2D) -> void:
	if is_instance_valid(poster_view): poster_view.queue_free()
	var vp := get_viewport_rect().size
	var shade := ColorRect.new()
	shade.color = Color(0.13,0.09,0.05,0.72)
	shade.position = Vector2.ZERO
	shade.size = vp
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	var pic := TextureRect.new()
	pic.texture = tex
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.position = Vector2(vp.x*.06,vp.y*.08)
	pic.size = Vector2(vp.x*.88,vp.y*.8)
	shade.add_child(pic)
	var x := UIKit.icon_button("close",func(): _close_poster(),40,UIKit.CREAM,UIKit.INK)
	x.position = Vector2(vp.x-56,16)
	shade.add_child(x)
	shade.gui_input.connect(func(e):
		if (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed): _close_poster())
	add_child(shade)
	poster_view = shade
	shade.modulate.a = 0
	pic.pivot_offset = pic.size/2
	pic.scale = Vector2.ONE*.9
	var tw := create_tween().set_parallel()
	tw.tween_property(shade,"modulate:a",1.0,.15)
	tw.tween_property(pic,"scale",Vector2.ONE,.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if is_instance_valid(GameAudio.current): GameAudio.current.play("select")


## 전시 방명록 (포스트잇을 누르면): 위에서부터 남긴 순서대로, 맨 아래에 새로 남기기
const STICKIES := [[Rect2(848,580,78,82),"#e9c960",-4.0],[Rect2(1407,530,80,76),"#b8ce7b",5.0]]
func _show_guestbook() -> void:
	guestbook_open = true
	message = ""
	if is_instance_valid(GameAudio.current): GameAudio.current.play("select")
	_render()


func _render_guestbook(vp: Vector2,space: Vector2) -> void:
	var sheet_width := minf(760,space.x-24)*.85
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation",8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var entries := game.guestbook_entries()
	entries.reverse()   # 최근에 남긴 글이 맨 위
	for e in entries:
		var who := UIKit.label(str(e["name"]),13,UIKit.INK,true,false)
		var body := UIKit.label(str(e["text"]),13,UIKit.INK)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var line := VBoxContainer.new()
		line.add_theme_constant_override("separation",2)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(UIKit.hbox([UIKit.icon("paw",14,UIKit.GREEN_INK),who],6))
		line.add_child(body)
		list.add_child(UIKit.box([line],UIKit.PANEL_2,UIKit.LINE,16,1,10))
	var history := ScrollContainer.new()
	history.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	history.size_flags_vertical = Control.SIZE_EXPAND_FILL
	history.add_child(list)
	var input := HangulImeFix.attach(LineEdit.new())
	input.max_length = GameState.GUESTBOOK_TEXT_MAX
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.custom_minimum_size.y = 44
	input.add_theme_font_size_override("font_size",14)
	input.add_theme_color_override("font_color",Color(UIKit.INK))
	input.add_theme_stylebox_override("normal",UIKit.sb("#ffffff",14,2,UIKit.LINE,Vector4(14,6,14,6)))
	input.add_theme_stylebox_override("focus",UIKit.sb("#ffffff",14,2,UIKit.GREEN,Vector4(14,6,14,6)))
	var submit := func():
		var error := game.guestbook_add(input.text)
		if error != "":
			message = error
			_render()
			return
		message = ""
		if is_instance_valid(GameAudio.current): GameAudio.current.play("save")
		_render()
	input.text_submitted.connect(func(_t): submit.call())
	var send := UIKit.button("남기기",submit,"leaf")
	send.custom_minimum_size = Vector2(96,44)
	var children: Array = []
	if message != "": children.append(UIKit.center_label(message,11,UIKit.GREEN_INK))
	children.append(history)
	children.append(UIKit.hbox([UIKit.label(game.player_display_name(),13,UIKit.INK,true,false),input,send],8))
	var paper := _paper(children,"#d18068")
	# 위쪽 물결 테두리에 첫 카드 모서리가 걸리지 않게 위 여백을 넉넉히
	paper.add_theme_stylebox_override("panel",UIKit.sb(Color.TRANSPARENT,0,0,Color.TRANSPARENT,Vector4(30,58,30,26)))
	# 화면을 다 채우고, 입력 줄은 맨 아래 고정 (기록만 스크롤)
	var h := vp.y-84
	paper.position = Vector2((vp.x-sheet_width)/2,64)
	paper.size = Vector2(sheet_width,h)
	add_child(paper)
	input.call_deferred("grab_focus")
	# 열 때마다 맨 위(가장 최근 글)부터
	scroll_memory["guestbook"] = 0


func _close_poster() -> void:
	if is_instance_valid(poster_view): poster_view.queue_free()
	poster_view = null


var _board_redraw := 0.0
func _process(dt: float) -> void:
	_board_redraw += dt
	if _board_redraw>.08 and is_instance_valid(board_pan):
		_board_redraw = 0
		board_pan.surface.queue_redraw()

func _draw_fitted(surface: Control,texture: Texture2D,rect: Rect2) -> void:
	if texture == null: return
	var original := Vector2(texture.get_size())
	var fitted := original*minf(rect.size.x/original.x,rect.size.y/original.y)
	surface.draw_texture_rect(texture,Rect2(rect.get_center()-fitted/2,fitted),false)

func _draw_glint(surface: Control,at: Vector2,radius: float,alpha: float) -> void:
	var points := PackedVector2Array()
	for i in 8:
		var angle := i*PI/4
		points.append(at+Vector2(cos(angle),sin(angle))*radius*(1 if i%2 == 0 else .28))
	surface.draw_colored_polygon(points,Color(1,.82,.28,alpha))
	var outline := points.duplicate(); outline.append(points[0])
	surface.draw_polyline(outline,Color(.72,.45,.12,alpha),1.5,true)
	var inner := PackedVector2Array()
	for point in points: inner.append(at+(point-at)*.52)
	surface.draw_colored_polygon(inner,Color(1,1,.91,alpha))

func _prepare_poster_name(value: String) -> void:
	poster_name = value
	poster_font_size = 25
	var font := Fonts.title()
	while poster_font_size>14 and font.get_string_size(poster_name,HORIZONTAL_ALIGNMENT_LEFT,-1,poster_font_size).x>230: poster_font_size -= 1
	while poster_name.length()>1 and font.get_string_size(poster_name,HORIZONTAL_ALIGNMENT_LEFT,-1,poster_font_size).x>230: poster_name = poster_name.left(poster_name.length()-2)+"…"
	var width := clampf(font.get_string_size(poster_name,HORIZONTAL_ALIGNMENT_LEFT,-1,poster_font_size).x+36,84,266)
	poster_name_rect = Rect2(1057-width/2,925,width,34)


func _draw_model_front(surface: Control,k: float) -> void:
	surface.draw_set_transform(Vector2.ZERO,0,Vector2.ONE*k)
	surface.draw_texture_rect(BOARD_IMAGE,Rect2(0,0,2048,1536),false)
	# Reuse bare timber from this same model to remove its baked decorative sheets.
	surface.draw_texture_rect_region(BOARD_IMAGE,Rect2(582,492,948,614),Rect2(480,400,100,170))
	# Full replacement sheets on bare wood: no old paper behind either poster.
	var popular := Rect2(907,625,300,345)
	_draw_sheet(surface,popular)
	if leader_face != null:
		surface.draw_texture_rect(leader_face,Rect2(907,670,300,300),false)
		surface.draw_style_box(poster_name_style,poster_name_rect)
		surface.draw_string(Fonts.title(),Vector2(poster_name_rect.position.x,950),poster_name,HORIZONTAL_ALIGNMENT_CENTER,poster_name_rect.size.x,poster_font_size,Color("#573c29"))
		var pulse := .72+.28*sin(Time.get_ticks_msec()*.003)
		_draw_glint(surface,Vector2(929,709),23,pulse)
		_draw_glint(surface,Vector2(1182,784),20,1.5-pulse)
		_draw_glint(surface,Vector2(1175,677),18,.9)
	for i in POSTER_ORDER:
		var texture := FIGMA_POSTERS[i]
		var height: float = POSTER_HEIGHTS[i]
		var rect := Rect2(POSTER_POSITIONS[i],Vector2(height*texture.get_width()/texture.get_height(),height))
		var angle := deg_to_rad(POSTER_ANGLES[i])
		surface.draw_set_transform(rect.get_center()*k,angle,Vector2.ONE*k)
		var local := Rect2(-rect.size/2,rect.size)
		_draw_sheet(surface,local,texture)
		_draw_pin(surface,Vector2(0,-rect.size.y/2+6),Color(POSTER_PINS[i]))
		surface.draw_set_transform(Vector2.ZERO,0,Vector2.ONE*k)
	_draw_pin(surface,Vector2(1057,636),Color("#bd6846"))
	for it in STICKIES: _draw_sticky(surface,it[0],Color(it[1]),deg_to_rad(it[2]),k)
	surface.draw_set_transform(Vector2.ZERO)

func _draw_sticky(surface: Control,rect: Rect2,color: Color,angle: float,k: float) -> void:
	surface.draw_set_transform(rect.get_center()*k,angle,Vector2.ONE*k)
	var r := Rect2(-rect.size/2,rect.size)
	var fold := 17.0
	var outline := PackedVector2Array([r.position,Vector2(r.end.x,r.position.y),Vector2(r.end.x,r.end.y-fold),Vector2(r.end.x-fold,r.end.y),Vector2(r.position.x,r.end.y)])
	var shadow := PackedVector2Array()
	for point in outline: shadow.append(point+Vector2(3,4))
	surface.draw_colored_polygon(shadow,Color(.25,.15,.07,.18))
	surface.draw_colored_polygon(outline,color)
	surface.draw_line(r.position+Vector2(5,3),Vector2(r.end.x-5,r.position.y+3),color.lightened(.15),2,true)
	var corner := PackedVector2Array([Vector2(r.end.x-fold,r.end.y),Vector2(r.end.x-fold,r.end.y-fold),Vector2(r.end.x,r.end.y-fold)])
	surface.draw_colored_polygon(corner,color.lightened(.25))
	surface.draw_polyline(PackedVector2Array([corner[0],corner[1],corner[2]]),color.darkened(.18),1,true)
	var art := UIKit.icon_tex("paw")
	surface.draw_texture_rect(art,Rect2(r.position+Vector2(19,17),Vector2(36,36)),false,Color("#68763d",.92))
	surface.draw_set_transform(Vector2.ZERO,0,Vector2.ONE*k)


func _draw_sheet(surface: Control,rect: Rect2,texture: Texture2D = null) -> void:
	var points := PackedVector2Array([rect.position+Vector2(0,2),Vector2(rect.end.x,rect.position.y),rect.end-Vector2(3,0),Vector2(rect.position.x+3,rect.end.y+2)])
	var shadow := PackedVector2Array()
	for point in points: shadow.append(point+Vector2(4,5))
	surface.draw_colored_polygon(shadow,Color(.26,.16,.08,.24))
	if texture:
		var source_ratio := float(texture.get_width())/texture.get_height()
		var target_ratio := rect.size.x/rect.size.y
		var y_fraction := minf(1,source_ratio/target_ratio)
		var x_fraction := minf(1,target_ratio/source_ratio)
		var uv0 := Vector2((1-x_fraction)/2,(1-y_fraction)/2)
		var uv1 := Vector2.ONE-uv0
		surface.draw_polygon(points,PackedColorArray([Color.WHITE]),PackedVector2Array([uv0,Vector2(uv1.x,uv0.y),uv1,Vector2(uv0.x,uv1.y)]),texture)
	else: surface.draw_colored_polygon(points,Color("#fff0cd"))

func _draw_pin(surface: Control,center: Vector2,color: Color) -> void:
	surface.draw_circle(center+Vector2(2,5),17,Color(.25,.15,.07,.28))
	surface.draw_circle(center,16,color.darkened(.18))
	surface.draw_circle(center-Vector2(1,3),14,color)
	surface.draw_circle(center-Vector2(4,7),4,color.lightened(.2))

func _paper(children: Array,pin_color: String) -> PanelContainer:
	var paper := PanelContainer.new()
	paper.add_theme_stylebox_override("panel",UIKit.sb(Color.TRANSPARENT,0,0,Color.TRANSPARENT,Vector4(26,40,26,30)))
	var outline := NotebookPaper.new()
	outline.kind = "notebook"
	outline.header_rule_y = 30
	outline.show_behind_parent = true
	_attach_paper(paper,outline)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",10)
	paper.add_child(column)
	for child in children: column.add_child(child)
	return paper

func _voting_poster(mobile: bool) -> PanelContainer:
	var children: Array = []
	if message != "": children.append(UIKit.center_label(message,11,UIKit.GREEN_INK))
	if picking:
		children.append(UIKit.center_label("내 고양이 올리기",21,UIKit.INK,true))
		var cards := []
		for id in game.mine:
			if not game.village_ballot["entries"].any(func(entry): return entry["catId"] == id): cards.append(_cat_card(id,true,0))
		if cards.is_empty(): children.append(UIKit.label("모든 고양이가 이미 게시되어 있어요.",12,UIKit.INK))
		else: children.append(UIKit.grid_cols(cards,2 if mobile else 3,10))
	else:
		var entries: Array = VillageBallot.ranked(game.village_ballot)
		var width := minf(580,get_viewport_rect().size.x-88)
		if not entries.is_empty():
			var podium: RankingPodium
			var top_three := entries.slice(0,3)
			if is_instance_valid(retained_podium) and retained_podium.entries.map(func(e): return e["catId"]) == top_three.map(func(e): return e["catId"]):
				podium = retained_podium
			else:
				if is_instance_valid(retained_podium): retained_podium.queue_free()
				podium = RankingPodium.new()
				podium.setup(game,top_three,pending_champion == entries[0]["catId"])
				podium.cat_selected.connect(_open_entry)
			var podium_height := clampf(get_viewport_rect().size.y-72-306,160,370)
			podium.set_meta("ranking_height",podium_height)
			podium.custom_minimum_size.y = podium_height
			retained_podium = null
			pending_champion = ""
			var inset := MarginContainer.new()
			inset.name = "PodiumStitchInset"
			inset.add_theme_constant_override("margin_left",8)
			inset.add_theme_constant_override("margin_right",8)
			inset.add_theme_constant_override("margin_top",28)
			inset.add_child(podium)
			children.append(inset)
		if entries.size()>3 and not _two_columns(mobile):
			children.append(UIKit.divider())
			for i in range(3,entries.size()): children.append(_leader_row(entries[i],i+1))
	var action := UIKit.button("후보 목록으로" if picking else "내 고양이 올리기",func(): picking = not picking; message = ""; _render(),"pale" if picking else "leaf")
	action.custom_minimum_size.y = 44
	children.append(action)
	if _two_columns(mobile):
		children = _split_columns(children, action)
	var sheet := _paper(children,"#d18068")
	sheet.add_theme_stylebox_override("panel",UIKit.sb(Color.TRANSPARENT,0,0,Color.TRANSPARENT,Vector4(24,30,24,24)))
	return sheet

func _two_columns(mobile: bool) -> bool:
	return not mobile and not picking and VillageBallot.ranked(game.village_ballot).size()>3

## 2단: 메시지는 위, 왼쪽 = 시상대 + 올리기 버튼, 오른쪽 = 4등부터 목록 (오른쪽만 스크롤)
func _split_columns(children: Array, action: Control) -> Array:
	var entries: Array = VillageBallot.ranked(game.village_ballot)
	var head: Array = []
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation",10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for child in children:
		if child == action:
			# 버튼 폭을 시상대(좌우 8 안쪽)와 맞춤
			var pad := MarginContainer.new()
			pad.add_theme_constant_override("margin_left",8)
			pad.add_theme_constant_override("margin_right",8)
			pad.add_child(child)
			left.add_child(pad)
		elif child.name == "PodiumStitchInset": left.add_child(child)
		else: head.append(child)
	var podium_height := clampf(get_viewport_rect().size.y-72-150,160,370)
	for podium in left.find_children("*","SubViewportContainer",true,false):
		podium.set_meta("ranking_height",podium_height)
		podium.custom_minimum_size.y = podium_height
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation",10)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in range(3,entries.size()): rows.add_child(_leader_row(entries[i],i+1))
	var list := ScrollContainer.new()
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.custom_minimum_size.y = podium_height + 10 + 44
	list.add_child(rows)
	# 오른쪽 목록이 종이 모서리·점선에 닿지 않게: 위는 시상대와 같은 높이에서 시작, 오른쪽·아래 여백
	var list_pad := MarginContainer.new()
	list_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_pad.add_theme_constant_override("margin_top",28)
	list_pad.add_theme_constant_override("margin_right",14)
	list_pad.add_child(list)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation",20)
	columns.add_child(left)
	columns.add_child(list_pad)
	return head + [columns]

func _portrait(id: String,height: float) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = Thumbnails.get_portrait(game.cat(id),384 if height>100 else 192)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(height,height)
	return picture

func _open_entry(id: String) -> void:
	selected_cat = id
	_render()

func _leader_row(entry: Dictionary,rank: int) -> Control:
	var id: String = entry["catId"]
	var identity := UIKit.button("",func(): _open_entry(id),"pale",true)
	identity.set_meta("rank_cat_id",id)
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.custom_minimum_size.y = 44
	for state in ["normal","hover","pressed"]: identity.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	var compact := get_viewport_rect().size.x<600
	var face := _portrait(id,22 if compact else 32)
	var owner := _owner_of(id,entry)
	var tags := UIKit.cat_tags(game.cat(id),9 if compact else 11,5 if compact else 8,false)
	var owner_label := UIKit.label("%s의 고양이" % owner,10 if compact else 12,UIKit.INK2,false,false)
	owner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	owner_label.clip_text = true
	owner_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	owner_label.tooltip_text = owner
	owner_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var content := UIKit.hbox([UIKit.label(str(rank),14 if compact else 20,UIKit.GREEN_INK,true,false),face,tags,owner_label],4 if compact else 8)
	identity.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 4
	content.offset_right = -4
	content.offset_top = 4
	content.offset_bottom = -4
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in content.find_children("*","Control",true,false): child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in content.get_children(): child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var count := UIKit.label("%d묘" % entry["votes"],11 if compact else 13,UIKit.INK2,true,false)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row := UIKit.hbox([identity,count,_vote_action(id,false,compact)],4 if compact else 8)
	var card := UIKit.box([row],UIKit.PANEL_2,UIKit.LINE,16,1,8)
	card.set_meta("leaderboard_rank",rank)
	return card

func _owner_of(id: String,entry: Dictionary) -> String:
	if game.mine.has(id): return game.player_display_name()
	for neighbor in game.npcs:
		if neighbor["cats"].has(id): return neighbor["name"]
	return game.player_display_name() if entry.get("owner","") == "나" else entry.get("owner","마을 주민")

func _render_cat_detail(mobile: bool) -> void:
	var space := size*UIKit.UI_SCALE
	var origin := (size-space)/2
	var entries: Array = VillageBallot.ranked(game.village_ballot)
	var index := entries.find_custom(func(entry): return entry["catId"] == selected_cat)
	if index<0:
		selected_cat = ""
		_render.call_deferred()
		return
	var hero := RankingPodium.new()
	hero.detail_mode = true
	hero.crowned = index == 0
	hero.setup(game,[entries[index]],pending_champion == selected_cat and index == 0)
	if hero.celebrate: pending_champion = ""
	var entry: Dictionary = entries[index]
	var owner: String = entry.get("owner","")
	var source := game.source_of(selected_cat)
	if source == "mine": owner = game.player_display_name()
	elif source.begins_with("npc:"):
		for neighbor in game.npcs:
			if neighbor["id"] == source.substr(4): owner = neighbor["name"]
	if owner == "나": owner = game.player_display_name()
	if owner == "": owner = "마을 주민"
	var history := VBoxContainer.new()
	history.add_theme_constant_override("separation",8)
	var supporters: Dictionary = entry.get("supporters",{})
	var names := supporters.keys()
	names.sort_custom(func(a,b): return supporters[a]>supporters[b])
	var counted := 0
	for who in names:
		history.add_child(_support_row(who,int(supporters[who])))
		counted += int(supporters[who])
	if entry["votes"]>counted: history.add_child(_support_row("이전 투표",int(entry["votes"])-counted))
	if history.get_child_count() == 0: history.add_child(UIKit.label("첫 응원을 남겨 주세요",12,UIKit.INK2))
	var history_scroll := ScrollContainer.new()
	history_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	history_scroll.custom_minimum_size.y = 52 if mobile else 100
	history_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	history.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	history_scroll.add_child(history)
	var info := _paper([_rank_ribbon(selected_cat,20 if mobile else 22),UIKit.center_label("주인 · "+owner,12,UIKit.INK2),UIKit.center_label("%d등 · %d묘" % [index+1,entry["votes"]],18,UIKit.GREEN_INK,true),UIKit.divider(),UIKit.label("응원한 이웃",12,UIKit.INK,true),history_scroll,_vote_action(selected_cat)],"#d18068")
	if mobile:
		info.add_theme_stylebox_override("panel",UIKit.sb(Color.TRANSPARENT,0,0,Color.TRANSPARENT,Vector4(22,24,22,20)))
		for child in info.get_children():
			if child is VBoxContainer: child.add_theme_constant_override("separation",6)
		hero.position = origin+Vector2(12,68)
		hero.size = Vector2(space.x-24,maxf(240,space.y*.40))
		add_child(hero)
		var h := minf(320,space.y*.43)
		info.size = Vector2(space.x-40,h)
		info.position = origin+Vector2(20,space.y-h-18)
		add_child(info)
	else:
		hero.position = origin+Vector2(space.x*.10,76)
		hero.size = Vector2(space.x*.48,space.y-100)
		add_child(hero)
		info.size = Vector2(minf(340,space.x*.32),minf(420,space.y-150))
		info.position = origin+Vector2(space.x*.61,(space.y-info.size.y)/2)
		add_child(info)

func _support_row(who: String,count: int) -> Control:
	var name_label := UIKit.label(game.player_display_name() if who == "나" else who,12,UIKit.INK,false,false)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return UIKit.hbox([UIKit.icon("paw",14,UIKit.GREEN_INK),name_label,UIKit.label("%d묘" % count,12,UIKit.GREEN_INK,true,false)],8)

func _rank_name(id: String,font_size: int) -> Label:
	var name_label := UIKit.label(game.cat(id)["name"],font_size,UIKit.INK,true,false)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.tooltip_text = game.cat(id)["name"]
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return name_label

func _vote_action(id: String,_posting := false,_compact := false) -> Button:
	var action := UIKit.icon_button("paw",func(): pass,32 if _compact else 44,"#e3e9bf",UIKit.GREEN_INK)
	action.add_theme_stylebox_override("normal",UIKit.sb("#e3e9bf",99,1,"#a4b36d",Vector4(5,5,5,5) if _compact else Vector4(10,10,10,10)))
	action.set_meta("ballot_cat_id",id)
	action.set_meta("vote_cat_id",id)
	action.tooltip_text = "1묘 보내기"
	action.accessibility_name = "1묘 투표하기"
	action.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	action.pressed.connect(_cast_vote.bind(id,action))
	action.gui_input.connect(func(event):
		if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
			action.set_meta("stamp_at",action.get_global_transform()*event.position))
	return action

func _cast_vote(id: String,button: Button) -> void:
	var at: Vector2 = button.get_meta("stamp_at",button.get_global_rect().get_center())
	var before: String = VillageBallot.leader(game.village_ballot).get("catId","")
	if not VillageBallot.vote(game.village_ballot,id): return
	if is_instance_valid(GameAudio.current): GameAudio.current.play("level" if before != VillageBallot.leader(game.village_ballot).get("catId","") else "vote")
	message = "" if game.save() else "현재 창에만 적용됐어요. 저장 공간을 확인해 주세요."
	_render()
	_stamp(get_global_transform().affine_inverse()*at)

func _stamp(at: Vector2) -> void:
	var stamp := Control.new()
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp.size = Vector2(52,52)
	stamp.pivot_offset = stamp.size/2
	stamp.position = at-stamp.size/2
	stamp.rotation = -.18
	stamp.draw.connect(func():
		stamp.draw_circle(Vector2(26,26),24,Color("#ffe9a0"))
		stamp.draw_arc(Vector2(26,26),23,0,TAU,48,Color("#b99553"),1.5,true))
	var paw := TextureRect.new()
	paw.texture = UIKit.icon_tex("paw")
	paw.position = Vector2(10,10)
	paw.size = Vector2(32,32)
	paw.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	paw.modulate = Color("#a16c4d")
	paw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp.add_child(paw)
	var gain := UIKit.label("+1묘",14,UIKit.GREEN_INK,true,false)
	gain.position = Vector2(28,-12)
	stamp.add_child(gain)
	stamp_layer.add_child(stamp)
	stamp.scale = Vector2.ONE*1.45
	var tween := create_tween()
	tween.tween_property(stamp,"scale",Vector2.ONE*.9,.09).set_trans(Tween.TRANS_BACK)
	tween.tween_property(stamp,"scale",Vector2.ONE,.10)
	tween.tween_interval(.16)
	tween.tween_property(stamp,"modulate:a",0,.35)
	tween.parallel().tween_property(stamp,"position:y",stamp.position.y-14,.35)
	tween.tween_callback(stamp.queue_free)

func _cat_card(id: String,_posting: bool,_votes: int) -> Control:
	var cat = game.cat(id)
	var portrait := TextureRect.new()
	portrait.texture = Thumbnails.get_portrait(cat,192)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = Vector2(0,92)   # 버튼이 작아진 만큼 사진을 키워 카드는 정사각형 그대로
	var action := UIKit.button("게시하기",func():
		var ok := VillageBallot.post(game.village_ballot,id,game.mine)
		if ok:
			message = ""
			if not game.save(): message = "현재 창에만 적용됐어요. 저장 공간을 확인해 주세요."
			picking = false
			_render(),"leaf",true)
	action.custom_minimum_size = Vector2(96,30)
	action.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	action.add_theme_font_size_override("font_size",12)
	var content: Array = [portrait,UIKit.cat_tags(cat,10,6)]
	content.append(action)
	var card := PanelContainer.new()
	card.set_meta("ballot_cat_id",id)
	card.add_theme_stylebox_override("panel",UIKit.sb("#f5ecd2",14,1,"#e5d2a7",Vector4(10,10,10,10)))
	card.add_child(UIKit.vbox(content,6))
	return card


func _rank_ribbon(id: String,font_size: int) -> Control:
	var ribbon := UIKit.banner(game.cat(id)["name"],"",font_size)
	ribbon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for node in ribbon.find_children("*","Label",true,false):
		node.clip_text = true
		node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		node.tooltip_text = game.cat(id)["name"]
	return ribbon

func _rank_paper(card: PanelContainer,primary: bool) -> void:
	var outline := NotebookPaper.new()
	outline.kind = "card"
	outline.paper_fill = Color("#fff2ce") if primary else Color("#fff8e6")
	outline.seam_override = Color("#c9b66f") if primary else Color("#d9caa4")
	outline.show_behind_parent = true
	outline.leaf_accent = primary
	_attach_paper(card,outline)

func _attach_paper(panel: PanelContainer,outline: NotebookPaper) -> void:
	# A Node2D holder avoids PanelContainer applying content margins to its background.
	var holder := Node2D.new()
	holder.show_behind_parent = true
	panel.add_child(holder)
	holder.add_child(outline)
	outline.size = panel.size
	panel.resized.connect(func(): outline.size = panel.size)
	panel.ready.connect(func(): outline.size = panel.size; outline.queue_redraw())
