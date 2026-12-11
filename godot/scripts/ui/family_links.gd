class_name FamilyLinks
extends Control
## Family rows connect through real geometry instead of a text glyph.
var pairs := 1
## 컴퓨터: 실제 카드 위치로 선을 그림 (위 줄 카드 2장씩 → 아래 줄 카드 1장). 비어 있으면 예전 비율 방식(모바일)
var uppers: Array = []
var lowers: Array = []

func link(upper_cells: Array, lower_cells: Array) -> void:
	uppers = upper_cells
	lowers = lower_cells
	for cell in uppers + lowers:
		cell.item_rect_changed.connect(queue_redraw)
	item_rect_changed.connect(queue_redraw)

func _center_x(cell: Control) -> float:
	return cell.get_global_rect().get_center().x - get_global_rect().position.x

func _ready() -> void:
	custom_minimum_size.y = 24
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	if not uppers.is_empty():
		_draw_linked()
		return
	for i in pairs:
		var left := size.x*(float(i)/pairs+0.125/pairs*2)
		var right := size.x*(float(i)/pairs+0.375/pairs*2)
		var mid := (left+right)/2
		var points := PackedVector2Array([Vector2(left,1),Vector2(left,9),Vector2(right,9),Vector2(right,1)])
		draw_polyline(points,Color("#c4b57b"),1.5,true)
		draw_line(Vector2(mid,9),Vector2(mid,size.y-2),Color("#c4b57b"),1.5,true)
		draw_circle(Vector2(mid,size.y-3),2.3,Color("#f0ca62"))


func _draw_linked() -> void:
	var line := Color("#c4b57b")
	for i in lowers.size():
		if i*2+1 >= uppers.size(): break
		var left := roundf(_center_x(uppers[i*2]))
		var right := roundf(_center_x(uppers[i*2+1]))
		var mid := roundf((left+right)/2)
		var target := roundf(_center_x(lowers[i]))
		draw_polyline(PackedVector2Array([Vector2(left,1),Vector2(left,9),Vector2(right,9),Vector2(right,1)]),line,1.5,true)
		if absf(target-mid) < 1.0:
			draw_line(Vector2(mid,9),Vector2(mid,size.y-2),line,1.5,true)
		else:
			# 가운데가 아래 카드와 어긋나면 꺾어서 아래 카드 가운데로
			var bend := roundf((9+size.y)/2)
			draw_polyline(PackedVector2Array([Vector2(mid,9),Vector2(mid,bend),Vector2(target,bend),Vector2(target,size.y-2)]),line,1.5,true)
		draw_circle(Vector2(target,size.y-3),2.3,Color("#f0ca62"))
