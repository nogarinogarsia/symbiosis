class_name NotebookPaper
extends Control
## Live vector paper, not an image overlay. Contents remain real controls.
var kind := "notebook"
var paper_fill := Color("#fff8e6")
var seam_override := Color.TRANSPARENT
var leaf_accent := false
var ornaments := true
var reserve_header_end := false
var pocket_checker := true   # 도감 종이 오른쪽 위 체크무늬 (데스크톱은 계단처럼 깨져 보여서 끔)
var header_rule_y := 74.0
static var traced_points := {}
const SIDE: Texture2D = preload("res://assets/ui/reference/side-bookmark.svg")
## 건의 07: 오른쪽 아래 노란 접힌 모서리는 다음 페이지 버튼처럼 보여서 그리지 않음
const GINGHAM: Texture2D = preload("res://assets/ui/reference/gingham.svg")
const LEAF: Texture2D = preload("res://assets/ui/reference/leaf-right.svg")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _has_point(point: Vector2) -> bool:
	if kind.ends_with("_trace") and size.x > 0 and size.y > 0:
		return Geometry2D.is_point_in_polygon(point * Vector2(1672,941) / size, _trace_points())
	return Rect2(Vector2.ZERO,size).has_point(point)

func _draw() -> void:
	if size.x < 40 or size.y < 40: return
	if kind in ["collection_trace", "showcase_trace", "pocket_trace", "sheet_trace"]:
		draw_set_transform(Vector2.ZERO, 0, size / Vector2(1672, 941))
		var contour := _trace_points()
		var shadow := PackedVector2Array()
		for point in contour: shadow.append(point + Vector2(0, 4))
		draw_colored_polygon(shadow, Color(0.32, 0.25, 0.12, 0.1))
		if kind == "sheet_trace":
			var cover := PackedVector2Array()
			for point in contour: cover.append(point+Vector2(-10,3))
			draw_colored_polygon(cover, Color("#b8c78b"))
		draw_colored_polygon(contour, Color("#fff6df"))
		_paper_finish(contour)
		if not ornaments:
			draw_set_transform(Vector2.ZERO)
			return
		if kind == "collection_trace":
			_sprig(Vector2(1090,155), -0.7)
			_sprig(Vector2(1605,185), 0.7)
			for p in [Vector2(1030,228), Vector2(1028,307), Vector2(1034,389), Vector2(1014,496), Vector2(990,577)]:
				draw_circle(p + Vector2(5,0), 6, Color("#b28c57"))
				draw_line(p - Vector2(13,0), p + Vector2(5,0), Color("#bb8e51"), 8, true)
				draw_line(p - Vector2(12,2), p + Vector2(3,-2), Color("#eac991"), 3, true)
		elif kind == "showcase_trace":
			_sprig(Vector2(1002,171), -0.65)
			_sprig(Vector2(1381,173), 0.7)
			var tab := Rect2(1570,218,76,78)
			draw_style_box(UIKit.sb("#8a9b50", 14),tab)
			draw_texture_rect(UIKit.icon_tex("paw"),Rect2(1588,236,40,40),false,Color("#fff8e6"))
			draw_colored_polygon(PackedVector2Array([Vector2(1534,873),Vector2(1591,824),Vector2(1588,866)]),Color("#f4d064"))
		elif kind == "pocket_trace":
			for y in 4:
				for x in 5:
					var pos := Vector2(1490 + x*17, 178+y*14)
					if Geometry2D.is_point_in_polygon(pos, contour):
						draw_rect(Rect2(pos,Vector2(17,14)),Color(0.91,0.73,0.30,0.10 if (x+y)%2 else 0.20))
		draw_set_transform(Vector2.ZERO)
		return
	var outline := _outline()
	var shadow := PackedVector2Array()
	for point in outline: shadow.append(point + Vector2(0, 4))
	draw_colored_polygon(shadow, Color(0.25, 0.18, 0.08, 0.12))
	if kind == "notebook":
		var cover := PackedVector2Array()
		for point in outline: cover.append(Vector2(point.x * 1.03 - 10, point.y + 3))
		draw_colored_polygon(cover, Color("#b7c58b"))
	draw_colored_polygon(outline,paper_fill)
	if kind == "notebook":
		for i in mini(5,maxi(1,int((size.y-130)/36)+1)):
			var y := 100.0 + i * maxf(36, (size.y - 170) / 4)
			draw_circle(Vector2(8, y), 4, Color("#b49060"))
			draw_line(Vector2(-9, y), Vector2(10, y), Color("#b78c52"), 5, true)
			draw_line(Vector2(-8, y - 1), Vector2(8, y - 1), Color("#e4bc7c"), 2, true)

	elif kind == "pocket" and pocket_checker:
		for y in 4:
			for x in 6:
				var p := Vector2(size.x - 113 + x * 14, 10 + y * 11)
				if x + y > 2:
					draw_rect(Rect2(p, Vector2(14, 11)), Color(0.94, 0.76, 0.33, 0.12 if (x+y)%2 else 0.23))
	if kind == "notebook":
		_stitches(Rect2(Vector2(11,11),size-Vector2(22,22)),Color("#e4d3aa"))
		if size.x >= 440: draw_texture_rect(GINGHAM,Rect2(size.x-132,13,86,48),false,Color(1,1,1,0.62))
	if kind == "card":
		_stitches(Rect2(Vector2(9, 9), size - Vector2(18, 18)),seam_override if seam_override.a>0 else Color("#e7b59d"))
	else:
		if size.x >= 400 and not reserve_header_end: draw_texture_rect(LEAF,Rect2(size.x-99,34,29,27),false)
		draw_set_transform(Vector2.ZERO)
	# Bookmarks sit above the seam, like physical tabs sewn onto the cover.
	if kind == "notebook":
		draw_texture_rect(SIDE,Rect2(size.x-28,106,36,42),false)
		var paw := UIKit.icon_tex("paw")
		if paw: draw_texture_rect(paw,Rect2(Vector2(size.x-19,117),Vector2(18,20)),false,Color("#fff7de"))

	if leaf_accent: draw_texture_rect(LEAF,Rect2(size.x-54,18,30,26),false)


func _trace_points() -> PackedVector2Array:
	if not traced_points.has(kind):
		var source := FileAccess.get_file_as_string("res://assets/ui/paper/" + kind.replace("_trace", "") + ".json")
		var points := PackedVector2Array()
		for xy in JSON.parse_string(source):
			points.append(Vector2(float(xy[0]), float(xy[1])))
		traced_points[kind] = points
	return traced_points[kind]


## Subtle fibers and a stitched inset give the paper its material identity.
func _paper_finish(points: PackedVector2Array) -> void:
	var closed := points.duplicate()
	closed.append(points[0])
	draw_polyline(closed, Color(0.72,0.59,0.36,0.14), 1.0, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 39127
	for i in 1300:
		var p := Vector2(rng.randf_range(570,1640), rng.randf_range(65,910))
		if Geometry2D.is_point_in_polygon(p, points):
			draw_line(p,p+Vector2(1.7,0.4),Color(0.60,0.45,0.22,0.055),0.7,true)
	if kind == "showcase_trace":
		var inset := PackedVector2Array()
		var center := Vector2(1250,490)
		for p in points: inset.append(center+(p-center)*Vector2(0.955,0.975))
		_dashed_path(inset,Color("#ead8ad"),7,5,1.2)


func _wave_rule(start: Vector2, width: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 41:
		var x := width * float(i)/40
		points.append(start+Vector2(x, sin(x/60)*3))
	draw_polyline(points,color,2,true)


func _dashed_path(points: PackedVector2Array, color: Color, dash: float, gap: float, width: float) -> void:
	var phase := 0.0
	for i in points.size():
		var a := points[i]
		var b := points[(i+1)%points.size()]
		var length := a.distance_to(b)
		var traveled := 0.0
		while traveled < length:
			var local := fmod(phase,dash+gap)
			var step := maxf(0.02,minf(length-traveled,(dash if local < dash else dash+gap)-local))
			if local < dash:
				draw_line(a.lerp(b,traveled/maxf(length,0.001)),a.lerp(b,minf(1,(traveled+step)/maxf(length,0.001))),color,width,true)
			traveled += step
			phase += step


func _sprig(center: Vector2, angle: float) -> void:
	draw_line(center + Vector2(-9,15), center + Vector2(12,-17), Color("#a6b76f"), 2, true)
	for i in 3:
		var p := center + Vector2(i * 8 - 8, 8 - i * 11)
		var leaf := PackedVector2Array()
		for k in 24:
			var a := float(k) / 24 * TAU
			leaf.append(p + Vector2(cos(a)*12,sin(a)*5).rotated(angle + (0.6 if i % 2 else -0.4)))
		draw_colored_polygon(leaf, Color("#adbd7a"))

func _stitches(_r: Rect2, color: Color) -> void:
	var outline := _outline()
	var center := size / 2
	var points := PackedVector2Array()
	for p in outline:
		points.append(center + (p-center) * (size - Vector2(22, 22)) / size)
	points.append(points[0])
	var distance := 0.0
	for i in points.size()-1:
		var a := points[i]
		var b := points[i+1]
		var length := a.distance_to(b)
		var traveled := 0.0
		while traveled < length:
			var phase := fmod(distance, 11.0)
			var step := minf(length-traveled, (6.0 if phase < 6.0 else 11.0)-phase)
			step = maxf(step,0.01)
			if phase < 6.0:
				draw_line(a.lerp(b,traveled / maxf(length,0.001)),a.lerp(b,minf(1,(traveled+step)/maxf(length,0.001))),color,1.3,true)
			traveled += step
			distance += step


## Bézier outline traced from the approved concepts in normalized proportions.
## A broad paper wave, no stock rounded-rectangle border or repeated top bumps.
func _outline() -> PackedVector2Array:
	var w := size.x
	var h := size.y
	var points := PackedVector2Array()
	if kind == "pocket":
		points.append(Vector2(30, 45))
		_curve(points, Vector2(55,-5), Vector2(w*.20,10), Vector2(w*.28,12))
		_curve(points, Vector2(w*.39,27), Vector2(w*.45,-8), Vector2(w*.58,8))
		_curve(points, Vector2(w*.72,28), Vector2(w*.88,-6), Vector2(w-35,22))
		_curve(points, Vector2(w+12,44), Vector2(w-8,h*.32), Vector2(w-5,h*.48))
		_curve(points, Vector2(w+10,h*.73), Vector2(w-6,h-12), Vector2(w-45,h-5))
		_curve(points, Vector2(w*.74,h+8), Vector2(w*.66,h-15), Vector2(w*.52,h-5))
		_curve(points, Vector2(w*.36,h+8), Vector2(w*.28,h-8), Vector2(40,h-12))
		_curve(points, Vector2(-12,h-22), Vector2(8,h*.75), Vector2(7,h*.56))
		_curve(points, Vector2(-7,h*.35), Vector2(12,68), points[0])
	elif kind == "card":
		points.append(Vector2(31, 9))
		_curve(points, Vector2(w*.28,-1), Vector2(w*.64,4), Vector2(w-30,3))
		_curve(points, Vector2(w+4,5), Vector2(w-1,35), Vector2(w-3,h-26))
		_curve(points, Vector2(w-5,h-8), Vector2(w-20,h-1), Vector2(w-40,h-4))
		for i in range(1, 49):
			var t := float(i)/48
			points.append(Vector2(lerpf(w-40, 30, t), h - 5 + sin(t * TAU * 7) * 2.8))
		_curve(points, Vector2(3,h-3), Vector2(-5,h-23), Vector2(3,35))
		_curve(points, Vector2(5,18), Vector2(16,10), points[0])
	else:
		points.append(Vector2(36, 21))
		_curve(points, Vector2(w*.16,1), Vector2(w*.25,23), Vector2(w*.32,12))
		_curve(points, Vector2(w*.38,-9), Vector2(w*.42,-8), Vector2(w*.47,10))
		_curve(points, Vector2(w*.53,-4), Vector2(w*.58,-2), Vector2(w*.63,14))
		_curve(points, Vector2(w*.74,8), Vector2(w-22,8), Vector2(w-10,36))
		_curve(points, Vector2(w-4,h*.3), Vector2(w-8,h*.65), Vector2(w-3,h-39))
		_curve(points, Vector2(w+3,h-4), Vector2(w-32,h+5), Vector2(w-66,h-2))
		_curve(points, Vector2(w*.59,h-8), Vector2(w*.3,h+8), Vector2(26,h-2))
		_curve(points, Vector2(-13,h-8), Vector2(10,h*.7), Vector2(9,h*.51))
		_curve(points, Vector2(12,h*.28), Vector2(-5,41), points[0])
	return points

func _curve(points: PackedVector2Array, a: Vector2, b: Vector2, end: Vector2) -> void:
	var start := points[points.size()-1]
	for i in range(1, 21):
		points.append(start.bezier_interpolate(a, b, end, float(i)/20))
