class_name FxBurst
extends Control
## 화면 이펙트 (월드 이펙트와 같은 "스티커" 스타일: 흰 테두리 + 금색/분홍 면)
## 금색 별 스티커들이 바깥으로 톡 튀어 나갔다 사라지고, 가운데 아이콘(하트·핀)은 위로 떠오름.
## 클릭·도착·돌봄에 같은 모양을 크기만 달리해서 씀. 끝나면 스스로 사라짐.

var stars := 4
var spread := 22.0
var star_size := 10.0
var life := 0.5
var icon: Texture2D
var icon_size := 26.0
var rise := 0.0
## 목적지 클릭처럼 흰색·금색 고리가 퍼짐 (UI 클릭용, 반지름 px)
var rings := 0.0
var t := 0.0
const GLINT: Texture2D = preload("res://assets/ui/reference/fx-trail.svg")
var _star: Texture2D
var _angles: Array = []


static func spawn(parent: Control, pos: Vector2, opts := {}) -> FxBurst:
	var b := FxBurst.new()
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in opts:
		if k in b:
			b.set(k, opts[k])
	b.position = pos
	b.size = Vector2.ZERO
	parent.add_child(b)
	return b


func _ready() -> void:
	_star = UIKit.icon_tex("star_sticker")
	var off := randf() * TAU
	for i in stars:
		_angles.append(off + TAU * i / maxf(1, stars) + randf_range(-0.25, 0.25))


func _process(delta: float) -> void:
	t += delta
	if t >= life:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := clampf(t / life, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - k, 3.0)
	var a := 1.0 - k * k
	if rings > 0:
		for i in 2:
			var kk := clampf((t - i * 0.06) / maxf(0.01, life - i * 0.06), 0.0, 1.0)
			var ee := 1.0 - pow(1.0 - kk, 2.0)
			var rad := rings * (0.3 + ee * (0.85 if i == 0 else 1.15))
			var col := Color("#ffffff") if i == 0 else Color("#f6c445")
			col.a = 0.9 * (1.0 - kk)
			if col.a > 0.01: draw_arc(Vector2.ZERO, rad, 0, TAU, 40, col, 3.0 - i * 0.6, true)
	if _star:
		for i in _angles.size():
			var ang: float = _angles[i]
			var d := Vector2(cos(ang), sin(ang)) * spread * e
			var pop := sin(minf(1.0, k * 1.6) * PI) * 0.6 + 0.6 * (1.0 - k)
			var sz := star_size * (0.75 + 0.25 * float(i % 2)) * pop
			if sz > 0.5:
				draw_texture_rect(_star, Rect2(d - Vector2(sz, sz) / 2, Vector2(sz, sz)), false, Color(1, 1, 1, a))
	if icon:
		for side in [-1,1]:
			var offset := Vector2(side*(icon_size*.65+5*e),-rise*e-9)
			var glint_size := 9.0*sin(k*PI)
			draw_texture_rect(GLINT,Rect2(offset-Vector2.ONE*glint_size/2,Vector2.ONE*glint_size),false,Color(1,1,1,a))
		var bounce := 1.0 + 0.3 * sin(minf(1.0, k * 2.2) * PI)
		var s2 := icon_size * bounce
		var off := Vector2(0, -rise * e)
		draw_texture_rect(icon, Rect2(off - Vector2(s2, s2) / 2, Vector2(s2, s2)), false, Color(1, 1, 1, minf(1.0, a * 1.6)))
