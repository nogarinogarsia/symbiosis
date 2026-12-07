class_name ReferenceCollection
extends Control
## Pixel-measured approved concepts, rendered with real controls and cat models.
## Coordinates live in the 1672x941 reference canvas, not ad-hoc container margins.
signal action(name: String, id: String)
const ART := "res://assets/ui/reference/"
var game: GameState
var mode := "notebook"
var selected := ""
var metrics := {}
var tiles: Array[Button] = []
var hero: TextureRect
var ground: CatGroundShadow
var _refresh := 0.0
var _signature := ""
var _scale := Vector2.ONE
var _canvas_origin := Vector2.ZERO

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func show_data(g: GameState, view: String, id: String, viewport_size: Vector2) -> void:
	game = g
	mode = view
	selected = id
	size = viewport_size
	_scale = Vector2.ONE * minf(size.x/1672.0,size.y/941.0)
	_canvas_origin = (size-Vector2(1672,941)*_scale)/2
	var looks := []
	for cat in game.my_cats(): looks.append([cat["id"],cat["name"],cat["sex"],ModelCat.model_path(cat),ModelCat.coat_name(cat)])
	var signature := "%s|%s|%s|%s" % [mode,selected,size,JSON.stringify([looks,game.coins,game.pen_status()["capacity"]])]
	if signature == _signature: return
	_signature = signature
	_render()

func invalidate() -> void:
	_signature = ""

func _place(control: Control, rect: Rect2, metric := "") -> Control:
	control.position = rect.position * _scale + _canvas_origin
	control.size = rect.size * _scale
	if metric != "":
		metrics[metric] = rect
		control.set_meta("reference_metric",metric)
	return control

func _sprite(name: String, rect: Rect2, color := Color.WHITE, metric := "") -> TextureRect:
	var node := TextureRect.new()
	node.texture = load(ART+name+".svg")
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_SCALE
	node.modulate = color
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(node)
	_place(node,rect,metric)
	return node

func _text(text: String, rect: Rect2, px: int, color := Color("#654725"), center := false, title := true, metric := "") -> ReferenceText:
	var label := ReferenceText.new()
	label.text = text
	label.font = Fonts.title() if title else Fonts.body()
	label.font_size = {63:UIKit.WEB_TITLE_SIZE,58:UIKit.WEB_TITLE_SIZE,43:20,39:20,34:14,30:14,29:13,26:12,25:12}.get(px,12)
	label.ink = color
	label.centered = center
	label.tooltip_text = text
	add_child(label)
	_place(label,rect,metric)
	return label

func _hit(rect: Rect2, key: String, id := "", hint := "") -> Button:
	var button := Button.new()
	button.flat = true
	button.set_meta("action",key)
	button.set_meta("cat_id",id)
	for state in ["normal","hover","pressed","focus"]:
		button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	button.tooltip_text = hint
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(func(): action.emit(key,id))
	add_child(button)
	_place(button,rect)
	return button

func _button(label: String, icon: String, rect: Rect2, style: String, key: String, metric: String) -> void:
	var capsule := CapsuleButtonArt.new()
	capsule.texture = load(ART+"button-"+style+".svg")
	add_child(capsule)
	_place(capsule,rect,metric)
	var ink := Color("#fff9e6") if style == "sage" else Color("#684b25")
	_sprite(icon,Rect2(rect.position+Vector2(31,20),Vector2(39,39)),ink,metric+"_icon")
	_text(label,Rect2(rect.position+Vector2(76,3),rect.size-Vector2(90,10)),34,ink,true,true)
	_hit(rect,key,selected,label)

func _portrait(cat: Dictionary, rect: Rect2, face: bool, metric: String, bust := false) -> TextureRect:
	var view := TextureRect.new()
	view.texture = Thumbnails.get_bust_texture(cat,384) if bust else (Thumbnails.get_portrait(cat,384) if face else Thumbnails.get_texture(cat,384))
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)
	_place(view,rect,metric)
	return view

func _capacity(rect: Rect2, paw: bool) -> void:
	_sprite("capacity",rect,Color.WHITE,"capacity")
	var status := game.pen_status()
	if paw:
		_sprite("paw",Rect2(rect.position+Vector2(18,9),Vector2(30,30)),Color("#b99a5d"))
	_text("%d / %d" % [status["count"],status["capacity"]],Rect2(rect.position+Vector2(49 if paw else 3,0),rect.size-Vector2(55 if paw else 6,0)),29,Color("#73532c"),true)

func _render() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	metrics.clear()
	tiles.clear()
	hero = null
	ground = null
	var paper := NotebookPaper.new()
	paper.kind = {"notebook":"sheet_trace","showcase":"showcase_trace","pocket":"pocket_trace"}[mode]
	paper.ornaments = false
	add_child(paper)
	paper.mouse_filter = Control.MOUSE_FILTER_STOP
	paper.size = Vector2(1672,941)*_scale
	paper.position = _canvas_origin
	paper.queue_redraw()
	var cat = game.cat(selected)
	if cat == null: return
	var logo := TextureRect.new()
	var original := AtlasTexture.new()
	original.atlas = load(GameUI.LOGO_PATH)
	var k: float = original.atlas.get_width() / 1813.0   # 피그마 로고 프레임(1813×868) 기준 영역
	original.region = Rect2(180 * k, 110 * k, 1428 * k, 681 * k)
	logo.texture = original
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(logo)
	_place(logo,Rect2(35,22,210 if mode=="notebook" else 166,110 if mode=="notebook" else 90))
	var coin_rect := Rect2(1425,15,166,53) if mode == "notebook" else Rect2(1390,22,170,55)
	var coin := Panel.new()
	coin.add_theme_stylebox_override("panel",UIKit.sb("#fff6df",32))
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(coin)
	_place(coin,coin_rect)
	var icon := TextureRect.new()
	icon.texture = UIKit.icon_tex("coin")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icon)
	_place(icon,Rect2(coin_rect.position+Vector2(20,13),Vector2(28,28)))
	_text("%d냥"%int(game.coins),Rect2(coin_rect.position+Vector2(59,0),Vector2(105,55)),30)
	_hit(coin_rect,"income")
	if mode == "notebook": _notebook(cat)
	elif mode == "showcase": _showcase(cat)
	else: _pocket(cat)
	_update_ground()

func _close_at(rect: Rect2) -> void:
	_sprite("close",rect)
	_hit(rect,"close")

func _tile(cat: Dictionary, rect: Rect2, face: bool, names: bool, floating := false) -> void:
	var chosen: bool = cat["id"] == selected
	if floating:
		if chosen: _sprite("face-oval",Rect2(rect.position-Vector2(12,15),rect.size+Vector2(24,20)))
	else:
		var kind := "tile-face" if face else "tile-notebook"
		_sprite(kind+("-selected" if chosen else ""),rect,Color.WHITE,"tile_"+str(tiles.size()))

	var image_rect := Rect2(rect.position+Vector2(14,10),rect.size-Vector2(28,66 if names else 45))
	if face and not floating: image_rect = Rect2(rect.position+Vector2(7,-10),Vector2(rect.size.x-14,146))
	if floating: image_rect = Rect2(rect.position+Vector2(-7,-20),Vector2(210,196))
	_portrait(cat,image_rect,face,"portrait_"+str(tiles.size()),floating)
	if names:
		_text(cat["name"],Rect2(rect.position+Vector2(5,rect.size.y-63),Vector2(rect.size.x-10,38)),30,Color("#fffbe9") if chosen and face and not floating else Color("#6c4e2a"),true)
	_text("%s · %d냥" % [Params.GRADES[int(cat["grade"])],CatEngine.sell_price(cat)],Rect2(rect.position+Vector2(6,rect.size.y-28),Vector2(rect.size.x-12,25)),22,Color("#6c4e2a"),true,false)
	if chosen:
		_sprite("check-gold" if face or floating else "check-sage",Rect2(rect.position+Vector2(rect.size.x-45,-13),Vector2(51,51)))
	tiles.append(_hit(rect,"select",cat["id"],cat["name"]))

func _grid(rect: Rect2, face: bool, names: bool) -> void:
	# Real scrolling remains available for expanded pens; four cats match the target.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(scroll)
	var viewport_rect := Rect2(rect.position-Vector2(4,20),rect.size+Vector2(32,22))
	_place(scroll,viewport_rect,"grid")
	var content := Control.new()
	var step := 208.0 if not face else 200.0
	content.custom_minimum_size = Vector2(rect.size.x,maxf(0,ceilf(game.mine.size()/2.0)-1)*step+(178 if face else 188)+20)*_scale
	scroll.add_child(content)
	for i in game.mine.size():
		var first := get_child_count()
		var tile_rect := Rect2(rect.position+Vector2(i%2*(234 if face else 213),i/2*step),Vector2((214 if i%2 else 202) if face else (207 if i%2 else 199),188 if not face else 178))
		_tile(game.cat(game.mine[i]),tile_rect,face,names)
		# Reparent without losing the measured local positions.
		for node in get_children().slice(first):
			var position_before: Vector2 = node.position
			remove_child(node)
			content.add_child(node)
			node.position = position_before-viewport_rect.position*_scale-_canvas_origin

func _notebook(cat: Dictionary) -> void:
	_sprite("leaf-left",Rect2(1082,141,61,62))
	_sprite("leaf-right",Rect2(1583,142,54,56))
	_text("내 고양이",Rect2(1143,131,255,68),58,Color("#62431f"),false,true,"title")
	_capacity(Rect2(1420,141,157,48),true)
	_close_at(Rect2(1590,64,65,65))
	_grid(Rect2(1127,228,435,396),false,false)
	_sprite("card",Rect2(830,638,770,280),Color.WHITE,"summary")
	_hit(Rect2(830,638,770,280),"surface")
	_portrait(cat,Rect2(865,680,216,193),true,"summary_face",true)
	_sprite("name-ribbon",Rect2(1115,680,225,58))
	_text(cat["name"],Rect2(1135,681,135,55),39,Color("#fff9e6"),true)
	_sprite("male" if cat["sex"]=="M" else "female",Rect2(1263,686,39,47),Color("#fff9e6"))
	_text(_age(cat),Rect2(1147,747,280,39),26)
	_sprite("leaf-right",Rect2(1455,679,86,79))
	_button("관찰하기","search",Rect2(1115,790,211,58),"yellow","inspect","primary")
	_button("가계도","family",Rect2(1340,790,211,58),"palegreen","family","family_button")

	_send_button(cat,Rect2(1115,854,436,40))

func _showcase(cat: Dictionary) -> void:
	_sprite("leaf-left",Rect2(976,147,67,65))
	_sprite("leaf-right",Rect2(1342,137,62,64))
	_sprite("side-bookmark",Rect2(1570,218,76,78))
	_sprite("paw",Rect2(1588,236,40,40))
	_sprite("corner-fold",Rect2(1529,828,68,68))
	_sprite("paw",Rect2(1052,129,51,51),Color("#d9ac3d"))
	_text("내 고양이",Rect2(1116,119,250,68),58,Color("#62431f"),false,true,"title")
	_capacity(Rect2(1440,154,120,47),false)
	_close_at(Rect2(1580,20,65,65))
	_grid(Rect2(1027,238,452,378),true,true)
	ground = CatGroundShadow.new()
	add_child(ground)
	ground.size = size
	hero = TextureRect.new()
	hero.texture = Thumbnails.get_showcase_texture(cat,900)
	hero.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hero.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hero)
	_place(hero,Rect2(151,400,566,469),"hero")
	_hit(Rect2(240,420,450,440),"care",selected,"돌보기")
	_sprite("name-stroke",Rect2(1050,704,155,17))
	_text(cat["name"],Rect2(1050,659,126,61),43,Color("#684720"),false,true,"selected_name")
	_sprite("male" if cat["sex"]=="M" else "female",Rect2(1178,659,48,60),Color("#7b8c46"))
	_hit(Rect2(1050,659,230,61),"details",selected,"상세 보기")
	_sprite("age",Rect2(1295,670,188,47))
	_text(_age(cat),Rect2(1297,670,184,47),25,Color("#76562e"),true)
	_sprite("leaf-right",Rect2(1500,698,62,57))
	_button("관찰하기","cat-head",Rect2(970,755,275,82),"sage","observe","primary")
	_button("가계도","family-two",Rect2(1265,755,275,82),"cream","family","family_button")

	_send_button(cat,Rect2(970,845,570,42))

func _pocket(cat: Dictionary) -> void:
	_sprite("gingham",Rect2(1350,143,230,140))
	_text("내 고양이",Rect2(697,184,290,75),63,Color("#664322"),false,true,"title")
	_capacity(Rect2(999,208,133,48),false)
	_close_at(Rect2(1459,189,73,73))
	_sprite("accent",Rect2(632,598,64,62))
	_sprite("bookmark",Rect2(1005,95,166,90))
	_sprite("paw",Rect2(1056,115,54,52),Color("#a78a47"))
	_sprite("leaf-left",Rect2(650,231,50,60))
	_sprite("leaf-right",Rect2(942,186,50,50))
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var viewport_rect := Rect2(630,308,948,283)
	_place(scroll,viewport_rect,"grid")
	var content := Control.new()
	content.custom_minimum_size = Vector2(maxf(948,game.mine.size()*224+24),280)*_scale
	scroll.add_child(content)
	for i in game.mine.size():
		var first := get_child_count()
		_tile(game.cat(game.mine[i]),Rect2(650+i*224+([0,12,10,5][i] if i<4 else 0),330,208,249),true,true,true)
		for node in get_children().slice(first):
			var previous: Vector2 = node.position
			remove_child(node)
			content.add_child(node)
			node.position = previous-viewport_rect.position*_scale-_canvas_origin

	_sprite("pocket-name",Rect2(667,628,247,80))
	_text(cat["name"],Rect2(690,634,140,65),43,Color("#75542a"),true)
	_sprite("male" if cat["sex"]=="M" else "female",Rect2(829,635,48,60),Color("#7b8c46"))
	_button("관찰하기","search",Rect2(1020,627,260,82),"yellow","inspect","primary")
	_button("가계도","family",Rect2(1290,627,260,82),"palegreen","family","family_button")

	_send_button(cat,Rect2(1020,725,530,44))

func _send_button(cat: Dictionary, rect: Rect2) -> void:
	var capsule := CapsuleButtonArt.new()
	capsule.texture = load(ART+"button-cream.svg")
	add_child(capsule)
	_place(capsule,rect)
	_text("보내기 · %d냥" % CatEngine.sell_price(cat),rect,25,Color("#684b25"),true)
	_hit(rect,"send",cat["id"])

func _age(cat: Dictionary) -> String:
	return ("아기" if cat.get("personality")==null else "성묘")+" · %d세대"%int(cat.get("generation",1))

func _process(dt: float) -> void:
	if not visible: return
	_refresh += dt
	if _refresh >= .2:
		_refresh = 0
		_update_ground()

func _update_ground() -> void:
	if ground == null or hero == null: return
	var cat = game.cat(selected)
	var bounds := Thumbnails.body_bounds(cat)
	var draw_size := Vector2.ONE*minf(hero.size.x,hero.size.y)
	var origin := hero.position+(hero.size-draw_size)/2
	var center := origin+Vector2(bounds.get_center().x,bounds.end.y)*draw_size
	var width := bounds.size.x*draw_size.x*1.25
	ground.footprint = Rect2(center-Vector2(width/2,width*.07),Vector2(width,width*.14))
	ground.accent = origin+Vector2(bounds.get_center().x-.13,bounds.position.y+.05)*draw_size
	metrics["hero_subject"] = Rect2((origin+bounds.position*draw_size-_canvas_origin)/_scale,bounds.size*draw_size/_scale)
	ground.queue_redraw()
