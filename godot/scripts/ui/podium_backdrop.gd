class_name PodiumBackdrop
extends Control
## Flat-bottom cloud silhouettes, matching the supplied six cloud references.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	var screen := get_viewport_rect().size
	if not (screen.x < 600 or screen.y > screen.x*1.05): _make_clipped_garland()
func _draw() -> void:
	draw_style_box(UIKit.sb("#c6e5f1",24),Rect2(Vector2.ZERO,size))
	var specs := [[.05,.20,.24,0],[.43,.12,.20,1],[.77,.29,.18,2],[.13,.49,.15,3],[.65,.51,.20,5]]
	for spec in specs:
		_cloud(Vector2(size.x*spec[0],size.y*spec[1]),size.x*spec[2],minf(size.y*.14,size.x*spec[2]*.30),spec[3])
	_garland()

func _garland() -> void:
	var screen := get_viewport_rect().size
	if screen.x < 600 or screen.y > screen.x*1.05:
		_garland_strand(self,Vector2(.01,.13),Vector2(.49,.02),0)
		_garland_strand(self,Vector2(.51,.02),Vector2(.99,.26),2)
		return
	if _garland_layer: _garland_layer.queue_redraw()

## 컴퓨터: 줄은 하늘 테두리 밖에서 들어와 밖으로 나가고, 하늘(둥근 모서리) 모양으로 잘림 — 클리핑 마스크
func _make_clipped_garland() -> void:
	clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_garland_layer = Control.new()
	_garland_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_garland_layer)
	_garland_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_garland_layer.draw.connect(func():
		_garland_strand(_garland_layer,Vector2(-.03,.12),Vector2(.5,-.04),0)
		_garland_strand(_garland_layer,Vector2(.5,-.04),Vector2(1.03,.30),2))

var _garland_layer: Control

func _garland_strand(target: CanvasItem, start: Vector2, end: Vector2, color_offset: int) -> void:
	var area: Vector2 = (target as Control).size
	var cord := PackedVector2Array()
	for i in 65:
		var x := float(i)/64
		cord.append((start.lerp(end,x)+Vector2(0,.105*sin(x*PI)))*area)
	target.draw_polyline(cord,Color("#a68a58"),2.3,true)
	var colors := ["#f2a996","#bddb88","#ffe28c","#fff4d1","#a8d9e3"]
	for i in 4:
		var x := float(i+1)/5
		var center := (start.lerp(end,x)+Vector2(0,.105*sin(x*PI)))*area
		var width := minf(58,area.x*.078)
		var tangent := Vector2((end.x-start.x)*area.x,(end.y-start.y+.105*PI*cos(x*PI))*area.y).normalized()
		var down := Vector2(-tangent.y,tangent.x)
		target.draw_colored_polygon(PackedVector2Array([center-tangent*width/2,center+tangent*width/2,center+down*width*1.18]),Color(colors[(i+color_offset)%colors.size()]))
func _cloud(origin: Vector2,width: float,height: float,variant: int) -> void:
	origin.y = maxf(origin.y,height+7)
	var lobes: Array = [
		[[.25,.25,1.0],[.55,.21,.58],[.76,.22,.28]],
		[[.18,.18,.40],[.45,.22,.85],[.72,.25,.44]],
		[[.24,.20,.47],[.48,.24,.95],[.74,.25,.55]],
		[[.18,.18,.28],[.50,.20,.75],[.72,.26,.35]],
		[[.22,.20,.45],[.43,.28,1.0],[.76,.23,.50]],
		[[.20,.20,.40],[.45,.23,.70],[.74,.25,.45]]][variant]
	var points := PackedVector2Array([origin])
	for i in 81:
		var x := float(i)/80
		var top := 0.0
		for lobe in lobes:
			var distance: float = (x-lobe[0])/lobe[1]
			if absf(distance)<1: top = maxf(top,sqrt(1-distance*distance)*lobe[2])
		points.append(origin+Vector2(x*width,-top*height))
	points.append(origin+Vector2(width,0))
	draw_colored_polygon(points,Color("#fffaf0"))
