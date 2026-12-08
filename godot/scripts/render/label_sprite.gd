class_name LabelSprite
extends Sprite3D
## 웹 world.js label(): 둥근 말풍선 캔버스(320×96)를 스프라이트로 띄운다. 항상 위에 그려짐(depthTest false).

var _vp: SubViewport


static func make(text: String, bg := "#fffaf0", fg := "#6b4f3a", scale := 1.0) -> LabelSprite:
	var s := LabelSprite.new()
	s._vp = SubViewport.new()
	s._vp.size = Vector2i(320, 96)
	s._vp.transparent_bg = true
	s._vp.disable_3d = true
	s._vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var panel := Panel.new()
	panel.position = Vector2(4, 4)
	panel.size = Vector2(312, 88)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(bg)
	style.border_color = Color(1, 1, 1)
	style.set_border_width_all(8)
	style.set_corner_radius_all(44)
	style.anti_aliasing = true
	panel.add_theme_stylebox_override("panel", style)
	s._vp.add_child(panel)
	var label := Label.new()
	label.text = text
	label.position = Vector2(0, 3)
	label.size = Vector2(320, 96)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", Fonts.title())
	label.add_theme_font_size_override("font_size", 44)
	label.add_theme_color_override("font_color", Color(fg))
	s._vp.add_child(label)
	s.add_child(s._vp)
	s.texture = s._vp.get_texture()
	s.pixel_size = 3.6 * scale / 320.0
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.no_depth_test = true
	s.render_priority = 20
	s.shaded = false
	s.double_sided = true
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return s


## 고양이 신분표(UIKit.cat_tags)와 같은 모양의 알약 줄을 월드에 띄운다.
## parts: [[글자, 바탕색, 글자색, 테두리색(없으면 "")], ...] — 각 알약을 3픽셀 간격으로 나란히
const PILL_FONT := 38

static func make_pills(parts: Array, scale := 1.0) -> LabelSprite:
	var s := LabelSprite.new()
	s._vp = SubViewport.new()
	s._vp.transparent_bg = true
	s._vp.disable_3d = true
	s._vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	# 화면 밖(트리 밖)에서는 컨테이너 최소 크기가 계산되지 않으므로 글자 폭으로 직접 자리를 잡는다
	var font := Fonts.title()
	var x := 4.0
	var h := font.get_height(PILL_FONT) + 15.0
	for part in parts:
		var pill := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(part[1])
		var border: String = part[3] if part.size() > 3 else ""
		if border != "":
			style.border_color = Color(border)
			style.set_border_width_all(4)
		style.set_corner_radius_all(99)
		style.anti_aliasing = true
		style.content_margin_left = 28
		style.content_margin_right = 28
		# 한글 글꼴은 아래 여백이 커서 글자가 위로 떠 보이므로, 글자 칸을 4.5픽셀 내려 실제 글자가 가운데 오게
		style.content_margin_top = 11
		style.content_margin_bottom = 2
		pill.add_theme_stylebox_override("panel", style)
		var label := Label.new()
		label.text = part[0]
		label.add_theme_font_override("font", Fonts.title())
		label.add_theme_font_size_override("font_size", PILL_FONT)
		label.add_theme_color_override("font_color", Color(part[2]))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pill.add_child(label)
		var w := font.get_string_size(str(part[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, PILL_FONT).x + 56.0
		pill.position = Vector2(x, 4)
		pill.size = Vector2(w, h)
		s._vp.add_child(pill)
		x += w + 10.0
	s._vp.size = Vector2i(ceili(x - 10.0) + 4, ceili(h) + 8)
	s.add_child(s._vp)
	s.texture = s._vp.get_texture()
	s.pixel_size = 3.6 * scale / 320.0
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.no_depth_test = true
	s.render_priority = 20
	s.shaded = false
	s.double_sided = true
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return s
