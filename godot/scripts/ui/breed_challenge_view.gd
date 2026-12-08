class_name BreedChallengeView
extends Control
signal succeeded
signal cancelled
var retry_cost := 0
var retry_base_cost := 0
signal retry_requested
var sim: BreedChallengeSim
var father: Dictionary
var mother: Dictionary
var target: Dictionary
var mobile := false
var panel: Control
var gauge: Gauge
var paw: Paw
var close: Button
var result: VBoxContainer
var status: Label
var instructions: Label
var father_card: Control
var mother_card: Control
var bond_decor: BondDecor
var _pointer := false
var _space := false
var _touch := -1
var _announced := false
var _success_delay := 0.0
var _needs_release := true

class Paw extends BaseButton:
	var held := false
	var art: Texture2D = UIKit.icon_tex("paw")
	func _has_point(point: Vector2) -> bool:
		return point.distance_to(size/2)<=minf(size.x,size.y)/2
	func _draw() -> void:
		var radius := minf(size.x,size.y)/2-3
		draw_circle(size/2+Vector2(0,3),radius,Color("#64783b"))
		draw_circle(size/2,radius,Color("#748846" if held else "#899c4c"))
		draw_arc(size/2,radius-1,0,TAU,64,Color("#a9b871"),2,true)
		if art: draw_texture_rect(art,Rect2(size*.25,size*.5),false,Color("#fff7df"))

class BondDecor extends Control:
	var progress := .35
	var portrait := false
	var active := true
	var left_card := Rect2()
	var right_card := Rect2()
	var heart: Texture2D = UIKit.icon_tex("heart")
	var leaf: Texture2D = preload("res://assets/ui/reference/leaf-right.svg")
	var paw: Texture2D = UIKit.icon_tex("paw")
	func _ready() -> void: mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _dashed_curve(a: Vector2,b: Vector2,rise: float) -> void:
		var points := PackedVector2Array()
		for i in 49:
			var t := float(i)/48
			points.append(a.lerp(b,t)+Vector2(0,-sin(t*PI)*rise))
		for i in range(0,47,3): draw_polyline(PackedVector2Array([points[i],points[i+1]]),Color("#d9c79d"),1.2,true)
	func _sprig(origin: Vector2, width: float, mirrored: bool) -> void:
		draw_set_transform(origin+Vector2(width if mirrored else 0,0),0,Vector2(-1 if mirrored else 1,1))
		draw_texture_rect(leaf,Rect2(Vector2.ZERO,Vector2.ONE*width),false,Color(1,1,1,.68))
		draw_set_transform(Vector2.ZERO)
	func _draw() -> void:
		if not active: return
		var center := Vector2(size.x/2,size.y-165 if portrait else size.y-193)
		var radius := 12.0 if portrait else 19.0
		var tint := Color("#c6a580").lerp(Color("#d99ba7"),progress)
		if portrait:
			# Lightweight scrapbook sprigs occupy the two sides of the vertical track.
			_sprig(Vector2(29,size.y*.32),53,false)
			_sprig(Vector2(size.x-82,size.y*.51),53,true)
			if paw:
				draw_texture_rect(paw,Rect2(52,size.y*.53,13,13),false,Color("#d7c99d"))
				draw_texture_rect(paw,Rect2(size.x-65,size.y*.31,13,13),false,Color("#d7c99d"))
			_dashed_curve(Vector2(63,size.y*.46),Vector2(63,size.y*.59),-7)
			_dashed_curve(Vector2(size.x-63,size.y*.38),Vector2(size.x-63,size.y*.48),6)
		else:
			_dashed_curve(Vector2(left_card.get_center().x,left_card.position.y-14),center-Vector2(27,0),15)
			_dashed_curve(center+Vector2(27,0),Vector2(right_card.get_center().x,right_card.position.y-14),15)
			_sprig(center+Vector2(-70,-21),35,false)
			_sprig(center+Vector2(35,-21),35,true)
			for direction in [-1,1]:
				if paw: draw_texture_rect(paw,Rect2(center+Vector2(direction*139-5,5),Vector2(10,10)),false,Color("#d4c59d"))
		draw_circle(center,radius+4,Color("#f0e2bf"))
		draw_arc(center,radius+3,0,TAU,48,Color("#dac69e"),1,true)
		draw_circle(center,radius,Color("#fff8e5"))
		if heart:
			var separation := lerpf(6,2,progress)
			var heart_size := Vector2.ONE*(12 if portrait else 17)
			draw_texture_rect(heart,Rect2(center-heart_size/2+Vector2(-separation,1),heart_size),false,Color("#dfb694"))
			draw_texture_rect(heart,Rect2(center-heart_size/2+Vector2(separation,-1),heart_size),false,tint)

class Gauge extends Control:
	var sim: BreedChallengeSim
	var vertical := false
	var face: Texture2D
	var rail_style := UIKit.sb("#fff0d0",28,2,"#d1b98a")
	var green_style := UIKit.sb("#a7b773",17,1,"#8c9f5e")
	var cushion_lip := UIKit.sb("#8d9d60",17)
	var pigment: GradientTexture2D
	var fill_art: TextureRect
	var clock := 0.0
	var heart: Texture2D = UIKit.icon_tex("heart")
	var _last_face := -1.0
	var _trail: Array = []        # 대시 잔상 [위치, 남은 시간]
	var _blinks: Array = []       # 순간이동 고리 [위치, 남은 시간]
	func _ready() -> void:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0,.40,.72,1])
		gradient.colors = PackedColorArray([Color("#9bb58b"),Color("#e9cf88"),Color("#edb395"),Color("#e79bac")])
		pigment = GradientTexture2D.new()
		pigment.gradient = gradient
		pigment.width = 256
		pigment.height = 8
		pigment.fill_from = Vector2(0,.5)
		pigment.fill_to = Vector2(1,.5)
		fill_art = TextureRect.new()
		fill_art.texture = pigment
		fill_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fill_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ink := ShaderMaterial.new()
		ink.shader = preload("res://shaders/heart_meter.gdshader")
		fill_art.material = ink
		add_child(fill_art)

	func _cushion_seam(rect: Rect2) -> void:
		var seam := rect.grow(-5)
		var radius := minf(11,minf(seam.size.x,seam.size.y)/2)
		var thread := Color("#f6edd2")
		var x := seam.position.x+radius
		while x<seam.end.x-radius:
			var end := minf(x+3.5,seam.end.x-radius)
			draw_line(Vector2(x,seam.position.y),Vector2(end,seam.position.y),thread,1,true)
			draw_line(Vector2(x,seam.end.y),Vector2(end,seam.end.y),thread,1,true)
			x += 8
		var y := seam.position.y+radius
		while y<seam.end.y-radius:
			var end := minf(y+3.5,seam.end.y-radius)
			draw_line(Vector2(seam.position.x,y),Vector2(seam.position.x,end),thread,1,true)
			draw_line(Vector2(seam.end.x,y),Vector2(seam.end.x,end),thread,1,true)
			y += 8
		for corner in 4:
			var center := [seam.position+Vector2(radius,radius),Vector2(seam.end.x-radius,seam.position.y+radius),seam.end-Vector2(radius,radius),Vector2(seam.position.x+radius,seam.end.y-radius)][corner] as Vector2
			var start := PI+corner*PI/2
			for dash in 2: draw_arc(center,radius,start+dash*.78,start+dash*.78+.34,5,thread,1,true)
	func _draw() -> void:
		if sim == null: return
		var rail := Rect2(0,0,58,size.y) if vertical else Rect2(0,0,size.x,54)
		draw_style_box(rail_style,rail)
		var inner := rail.grow(-3)
		var length := inner.size.y if vertical else inner.size.x
		var band := Rect2(inner.position+Vector2(0,(1-sim.bar-sim.bar_length/2)*length),Vector2(inner.size.x,length*sim.bar_length)) if vertical else Rect2(inner.position+Vector2((sim.bar-sim.bar_length/2)*length,0),Vector2(length*sim.bar_length,inner.size.y))
		draw_style_box(cushion_lip,Rect2(band.position+Vector2(0,2),band.size))
		draw_style_box(green_style,band)
		_cushion_seam(band)
		var at := inner.position+Vector2(inner.size.x/2,(1-sim.face)*length) if vertical else inner.position+Vector2(sim.face*length,inner.size.y/2)
		var spot := func(v: float) -> Vector2:
			return inner.position+Vector2(inner.size.x/2,(1-v)*length) if vertical else inner.position+Vector2(v*length,inner.size.y/2)
		var diameter := minf(46,length*.10)
		var face_size := Vector2.ONE*diameter
		if face:
			var aspect := float(face.get_width())/maxf(1,face.get_height())
			face_size = Vector2(diameter,diameter/aspect) if aspect>=1 else Vector2(diameter*aspect,diameter)
		# 순간이동: 사라진 자리·나타난 자리에 퍼지는 고리 / 대시: 잔상
		if _last_face >= 0 and absf(sim.face-_last_face) > .08:
			_blinks.append([_last_face,.3])
			_blinks.append([sim.face,.3])
		if absf(sim.face_velocity) > .7 and (_trail.is_empty() or absf(_trail[-1][0]-sim.face)>.012):
			_trail.append([sim.face,.22])
		_last_face = sim.face
		for t in _trail:
			if face: draw_texture_rect(face,Rect2(spot.call(t[0])-face_size/2,face_size),false,Color(1,1,1,t[1]*1.6))
		for b in _blinks:
			var k: float = 1.0-b[1]/.3
			draw_arc(spot.call(b[0]),14+k*20,0,TAU,32,Color(0.88,0.70,0.33,1.0-k),2.5,true)
		if sim.teleport_to >= 0:
			var dest: Vector2 = spot.call(sim.teleport_to)
			if face: draw_texture_rect(face,Rect2(dest-face_size/2,face_size),false,Color(1,1,1,.35))
			draw_arc(dest,23,0,TAU,32,Color("#e1b353"),2,true)
		if sim.warning>0: draw_arc(at,23,0,TAU,32,Color("#e1b353"),2,true)
		if face:
			draw_texture_rect(face,Rect2(at-face_size/2,face_size),false)
		var meter := Rect2(83,26,14,size.y-26) if vertical else Rect2(28,83,size.x-28,14)
		draw_style_box(rail_style,meter)
		var fill := meter.grow(-2)
		if vertical:
			fill.position.y += fill.size.y*(1-sim.progress)
			fill.size.y *= sim.progress
		else: fill.size.x *= sim.progress
		if fill_art:
			fill_art.visible = sim.progress>.005
			fill_art.position = fill.position
			fill_art.size = fill.size
			fill_art.material.set_shader_parameter("meter_size",fill.size)
			fill_art.material.set_shader_parameter("fullness",sim.progress)
			fill_art.material.set_shader_parameter("vertical",vertical)
		if heart:
			var heart_at := Vector2(80,0) if vertical else Vector2(size.x-21,59)
			var pulse := 1.0+.06*sin(clock*7) if sim.progress>.80 else 1.0
			var heart_size := Vector2.ONE*20*pulse
			var heart_rect := Rect2(heart_at+(Vector2(20,20)-heart_size)/2,heart_size)
			var tint := pigment.gradient.sample(sim.progress)
			draw_texture_rect(heart,heart_rect,false,Color(tint,0.25))
			var amount := sim.progress
			var source := Rect2(0,heart.get_height()*(1-amount),heart.get_width(),heart.get_height()*amount)
			var target_rect := Rect2(heart_rect.position+Vector2(0,heart_rect.size.y*(1-amount)),Vector2(heart_rect.size.x,heart_rect.size.y*amount))
			if amount>.005: draw_texture_rect_region(heart,target_rect,source,tint)
			if sim.state == BreedChallengeSim.State.SUCCESS:
				draw_texture_rect(heart,Rect2(heart_rect.position+Vector2(-8,2),heart_size*.8),false,Color("#edb395"))
			if sim.progress>.85:
				for i in 3:
					var angle := -PI*.8+i*.65
					var at_spark := heart_rect.get_center()+Vector2(cos(angle),sin(angle))*19
					var ray := 1.6+sin(clock*4+i)*.7
					draw_line(at_spark-Vector2(ray,0),at_spark+Vector2(ray,0),Color("#e2bd79"),1.2,true)
					draw_line(at_spark-Vector2(0,ray),at_spark+Vector2(0,ray),Color("#e2bd79"),1.2,true)

func setup(model: BreedChallengeSim, f: Dictionary, m: Dictionary, other: Dictionary, portrait: bool) -> BreedChallengeView:
	sim = model
	father = f
	mother = m
	target = other
	mobile = portrait
	return self

func _ready() -> void:
	_needs_release = Input.is_physical_key_pressed(KEY_SPACE) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 90
	var dim := ColorRect.new()
	dim.color = Color(.19,.23,.13,.43)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	panel = Control.new()
	add_child(panel)
	var paper := NotebookPaper.new()
	paper.kind = "notebook"
	paper.reserve_header_end = true
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(paper)
	bond_decor = BondDecor.new()
	panel.add_child(bond_decor)
	bond_decor.visible = false
	gauge = Gauge.new()
	gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauge.sim = sim
	gauge.face = Thumbnails.get_portrait(target,192)
	panel.add_child(gauge)
	father_card = _cat_card(father)
	mother_card = _cat_card(mother)
	panel.add_child(father_card)
	panel.add_child(mother_card)
	paw = Paw.new()
	paw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(paw)
	close = UIKit.icon_button("close",cancel,30,UIKit.CREAM,UIKit.INK)
	panel.add_child(close)
	status = UIKit.center_label("",16,UIKit.INK,true)
	panel.add_child(status)
	instructions = UIKit.center_label("",10,UIKit.INK2,false)
	instructions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(instructions)
	result = VBoxContainer.new()
	result.add_theme_constant_override("separation",10)
	result.visible = false
	panel.add_child(result)
	resized.connect(_layout)
	get_window().focus_exited.connect(_pause)
	_layout()

func _cat_card(cat: Dictionary) -> Control:
	var face := UIKit.thumb(cat,192,64)
	face.texture = Thumbnails.get_portrait(cat,192)
	var label := UIKit.center_label(("♂" if cat["sex"]=="M" else "♀")+" · "+CatEngine.grade_label(cat),12,UIKit.INK,true)
	var role := UIKit.center_label("상대" if cat["id"] == target["id"] else "내 고양이",10,UIKit.GREEN_INK,true)
	return UIKit.vbox([role,face,label],4)

func _layout() -> void:
	var portrait := mobile or size.y>size.x*1.05
	panel.size = Vector2(minf(370,size.x*UIKit.UI_SCALE-32),minf(580,size.y*UIKit.UI_SCALE-32)) if portrait else Vector2(minf(740,size.x*UIKit.UI_SCALE-40),minf(400,size.y*UIKit.UI_SCALE-32))
	panel.position = (size-panel.size)/2
	var w := panel.size.x
	var h := panel.size.y
	close.position = Vector2(w-57,24)
	close.size = Vector2(30,30)
	gauge.vertical = portrait
	if portrait:
		gauge.position = Vector2((w-104)/2,54)
		gauge.size = Vector2(104,maxf(180,h-235))
	else:
		gauge.position = Vector2(50,76)
		gauge.size = Vector2(w-100,100)
	var diameter := 80.0 if portrait else 96.0
	paw.size = Vector2.ONE*diameter
	paw.position = Vector2((w-diameter)/2,h-140 if portrait else h-146)
	var gap := 12.0 if portrait else 30.0
	var card_width := minf(80 if portrait else 96,(w-diameter-gap*2-48)/2)
	var group_width := card_width*2+diameter+gap*2
	var group_left := (w-group_width)/2
	father_card.size = Vector2(card_width,108)
	mother_card.size = Vector2(card_width,108)
	father_card.position = Vector2(group_left,h-140 if portrait else h-146)
	mother_card.position = Vector2(group_left+card_width+gap*2+diameter,h-140 if portrait else h-146)
	bond_decor.size = panel.size
	bond_decor.portrait = portrait
	bond_decor.left_card = Rect2(father_card.position,father_card.size)
	bond_decor.right_card = Rect2(mother_card.position,mother_card.size)
	bond_decor.queue_redraw()
	status.position = Vector2(28,24)
	status.size = Vector2(w-94,26)
	instructions.text = "발바닥을 누르면 초록 바가 ↑, 떼면 ↓\n얼굴을 바 안에 두면 성공 게이지가 차요!" if portrait else "발바닥을 누르면 초록 바가 →, 떼면 ← 움직여요.\n고양이 얼굴을 초록 바 안에 유지하면 성공 게이지가 차요!"
	instructions.add_theme_font_size_override("font_size",11 if portrait else 12)
	instructions.position = Vector2(24,h-180 if portrait else 187)
	instructions.size = Vector2(w-48,36)
	result.position = Vector2(24,h*.40)
	result.size = Vector2(w-48,100)
	gauge.queue_redraw()
	paw.queue_redraw()

func _release() -> void:
	_pointer = false
	_space = false
	_touch = -1
	if paw:
		paw.held = false
		paw.queue_redraw()

func _pause() -> void:
	_release()
	_needs_release = true
	sim.pause()
	if sim.state == BreedChallengeSim.State.PAUSED:
		status.text = "잠시 멈춤"
		_result_buttons(true)

func _notification(what: int) -> void:
	if sim != null and what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_WINDOW_FOCUS_OUT]: _pause()

func cancel() -> void:
	_release()
	sim.cancel()
	cancelled.emit()

func _input(event: InputEvent) -> void:
	if sim.state not in [BreedChallengeSim.State.READY,BreedChallengeSim.State.PLAYING]: return
	if event is InputEventKey:
		if event.keycode == KEY_ESCAPE and event.pressed:
			cancel()
		elif event.keycode == KEY_SPACE and not event.echo:
			_space = event.pressed and not _needs_release
			if not event.pressed: _needs_release = false
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		if event.pressed and close.get_global_rect().has_point(event.position):
			cancel()
			get_viewport().set_input_as_handled()
			return
		if event.pressed and _touch == -1 and _on_paw(event.position):
			_needs_release = false
			_touch = event.index
			_pointer = true
		elif not event.pressed and event.index==_touch:
			_pointer = false
			_touch = -1
			_needs_release = false
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and _touch == -1:
		if not event.pressed:
			_pointer = false
			_needs_release = false
		elif _on_paw(event.position):
			_needs_release = false
			_pointer = true

func _on_paw(position: Vector2) -> bool:
	return (paw.get_global_transform_with_canvas().affine_inverse()*position).distance_to(paw.size/2)<=paw.size.x/2

func _result_buttons(resume_game := false) -> void:
	for child in result.get_children(): result.remove_child(child); child.queue_free()
	result.visible = true
	gauge.visible = false
	paw.visible = false
	if resume_game:
		result.add_child(UIKit.button("계속하기",func():
			sim.resume()
			result.visible = false
			gauge.visible = true
			paw.visible = true
			status.text = ""
			_release()
			_needs_release = true,"leaf"))
	else:
		instructions.visible = false
		result.add_child(UIKit.center_label("다시 만나 볼까요?",16,UIKit.INK,true))
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation",12)
		var retry := UIKit.button("",func(): retry_requested.emit(),"leaf",true)
		var center := CenterContainer.new()
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		retry.add_child(center)
		center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var price := UIKit.rich_inline("[b]다시 시도[/b]  [s]%d[/s]  [b]%d냥[/b]" % [retry_base_cost,retry_cost] if retry_cost>0 else "[b]다시 시도[/b]",12)
		price.add_theme_font_override("normal_font",Fonts.title())
		price.add_theme_font_override("bold_font",Fonts.title())
		price.add_theme_color_override("default_color",Color("#fff8e8"))
		price.mouse_filter = Control.MOUSE_FILTER_IGNORE
		center.add_child(price)
		var back := UIKit.button("돌아가기",cancel,"pale",true)
		var width := minf(192,(panel.size.x-64)/2)
		for button in [retry,back]:
			button.custom_minimum_size = Vector2(width,46)
			button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			row.add_child(button)
		result.add_child(row)

func _process(delta: float) -> void:
	# Inherit no held input from the confirmation that opened this overlay.
	if _needs_release and not Input.is_physical_key_pressed(KEY_SPACE) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): _needs_release = false
	sim.advance(delta,(_pointer or _space) and not _needs_release)
	gauge.clock += minf(delta,.1)
	for list in [gauge._trail,gauge._blinks]:
		for item in list: item[1] -= minf(delta,.1)
		while not list.is_empty() and list[0][1] <= 0: list.pop_front()
	bond_decor.progress = sim.progress
	bond_decor.active = sim.state in [BreedChallengeSim.State.READY,BreedChallengeSim.State.PLAYING,BreedChallengeSim.State.SUCCESS]
	bond_decor.queue_redraw()
	paw.held = _pointer or _space
	paw.queue_redraw()
	gauge.queue_redraw()
	if sim.state == BreedChallengeSim.State.READY: status.text = "· · ·"
	elif sim.state == BreedChallengeSim.State.PLAYING: status.text = ""
	elif sim.state == BreedChallengeSim.State.FAILED and not _announced:
		_announced = true
		status.text = ""
		_release()
		_result_buttons()
	elif sim.state == BreedChallengeSim.State.SUCCESS:
		status.text = "♥"
		_success_delay += minf(delta,.1)
		if _success_delay>=.45 and not _announced:
			_announced = true
			_release()
			succeeded.emit()
