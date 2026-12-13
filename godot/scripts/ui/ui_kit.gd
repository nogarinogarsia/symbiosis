class_name UIKit
extends RefCounted
const UI_SCALE := 0.8


## 받침에 따라 조사 고르기: josa("사랑방","으로","로") → "사랑방으로". 받침이 ㄹ이면 "으로" 대신 "로"
static func josa(word: String, with_final: String, without: String) -> String:
	if word == "":
		return word + without
	var code := word.unicode_at(word.length() - 1)
	if code < 0xAC00 or code > 0xD7A3:
		return word + without
	var final := (code - 0xAC00) % 28
	if final == 0 or (with_final == "으로" and final == 8):
		return word + without
	return word + with_final
## 공통 UI 모양 (2026-12 · 레퍼런스: 모여봐요 동물의 숲 UI + MEOW VILLAGE 컨셉 시트 + Piece by Piece의 물결 창·바느질).
## 하나의 규칙으로 통일:
## - 표면은 모두 따뜻한 크림 + 갈색 글자 + 부드러운 그림자 (창·알약·알림·버튼 모두 같은 재질, 어두운 반투명 없음)
## - 글꼴 두 가지: 창 제목·버튼은 배민 주아, 본문은 고운돋움
## - 색 역할: 초록 = 실행, 노랑 = 선택·강조, 리본 = 캐릭터 이름(고양이·이웃)에만
## - 창 머리는 종이 위 점선 헤더, 책 화면은 스프링 고리, 큰 창·버튼은 바느질 땀
## - 이모지 대신 둥근 선 아이콘(assets/ui/icons)
## 크기는 컨셉 시트 화면(가로 약 900 논리 px)의 90% 기준 (확대는 GameUI가 content_scale_factor로)

const WEB_TITLE_SIZE := 24
const WEB_NAME_SIZE := 20
const MOBILE_TITLE_SIZE := 21

const CREAM := "#fff8ea"
const PANEL := "#fff6df"
const PANEL_2 := "#f7ebcf"      # 패널 안 칸
const LINE := "#e9d6ae"         # 카드 테두리
const OUTLINE := "#c49d72"      # 패널·HUD 테두리 (따뜻한 갈색)
const OUTLINE_D := "#9c7650"
const INK := "#684b2d"
const INK2 := "#967d61"
const GREEN := "#82974a"        # 주요 동작: 따뜻한 올리브 (밝은 글자 대비 유지)
const GREEN_D := "#72843e"      # 입술·테두리
const GREEN_INK := "#43512c"
const SAGE := "#e7ebd2"         # 보조 동작: 노란 기가 도는 세이지
const SAGE_D := "#bcc795"
const SAGE_INK := "#536137"
const PEACH := "#f2a68a"        # 주의·강조
const PEACH_D := "#d68468"
const PEACH_BG := "#fde3d6"
const GOLD := "#f2bf3d"         # 선택 표시 (노랑)
const YELLOW := "#f7d25c"
const YELLOW_BG := "#fdf1c4"
const ROW := "#f2e3c8"          # 목록 줄·보조 버튼 (베이지)
const MINT := "#dce4bc"         # 기존 이름 호환: 따뜻한 선택 배경
const MINT_BAND := "#e6ebd5"    # 패널 머리 띠
const RIBBON := GREEN_D         # 이름표 리본
const DARK := Color(0.12, 0.2, 0.16, 0.66)   # 반투명 어두운 알약
const RED := "#d4573f"
const HUD := Color("#fff8ea")
# 예전 이름(다른 스크립트 호환)
const LEAF := GREEN
const LEAF_D := GREEN_D
const BLUE := GREEN

const ICON_DIR := "res://assets/ui/icons/"
## 글자 앞 이모지 → 선 아이콘
const EMOJI_ICON := {
	"🐱": "cat", "🐈": "cat", "🗺": "map", "⚙": "gear", "🪙": "coin", "🐾": "paw", "👀": "eye", "💞": "heart", "💗": "heart",
	"💕": "heart", "💌": "heart", "🏡": "fence", "🏠": "home", "🏘": "people", "🏪": "shop", "🛍": "shop", "📖": "book", "🕒": "clock",
	"🧹": "broom", "🐟": "bowl", "🧶": "yarn", "🤲": "hand", "🔍": "search", "🔎": "search", "≡": "list", "🔒": "lock", "✔": "check",
	"×": "close", "←": "back", "🔄": "swap", "🏷": "tag", "🔊": "sound", "❔": "help", "💾": "save", "📂": "folder", "⬇": "download",
	"⬆": "upload", "📍": "pin", "💡": "bulb", "🍼": "bottle", "🎨": "palette", "◐": "pattern", "🌳": "family", "🧬": "dna",
	"🧪": "flask", "📈": "chart", "🎁": "gift", "🌙": "moon", "⏩": "skip", "⚠": "warn", "ⓘ": "info", "☆": "star", "⭐": "star",
	"🍙": "body", "〰": "hair", "＋": "plus", "🎵": "music", "🌿": "leaf", "📄": "file", "▽": "filter", "▶": "play", "⚡": "lightning",
	"✨": "sparkle", "🍬": "star", "👒": "star", "🎀": "heart",
}

static var _icons := {}


static func sb(bg, radius := 0, border := 0, border_color = "#ffffff", pad := Vector4(0, 0, 0, 0), shadow := 0, shadow_color := Color(0.55, 0.42, 0.28, 0.16)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(bg) if bg is String else bg
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = Color(border_color) if border_color is String else border_color
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w
	s.anti_aliasing = true
	if shadow > 0:
		s.shadow_color = shadow_color
		s.shadow_size = 1
		s.shadow_offset = Vector2(0, shadow)
	return s


## 떠 있는 패널·팝업 바탕 (크림 + 갈색 테두리 + 부드러운 그림자)
static func panel_style(radius := 22, pad := Vector4(14, 12, 14, 12)) -> StyleBoxFlat:
	var s := sb(PANEL, radius, 1, LINE, pad)
	s.shadow_color = Color(0.25, 0.17, 0.08, 0.22)
	s.shadow_size = 4
	s.shadow_offset = Vector2(0, 3)
	return s


## HUD·알림·안내 알약: 창과 같은 크림 재질 + 부드러운 그림자 (예전 어두운 알약 자리도 모두 이것)
static func hud_style(radius := 99, pad := Vector4(12, 4, 14, 4)) -> StyleBoxFlat:
	var s := sb(PANEL, radius, 0, "#ffffff", pad)
	s.shadow_color = Color(0.3, 0.2, 0.08, 0.2)
	s.shadow_size = 6
	s.shadow_offset = Vector2(0, 3)
	return s


static func dark_style(radius := 99, pad := Vector4(12, 4, 14, 4)) -> StyleBoxFlat:
	return hud_style(radius, pad)


## 키 표시: 갈색 동그라미 안 흰 글자 (동물의 숲 버튼 안내처럼)
static func key_badge(key: String) -> Control:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", sb(INK, 99, 0, "#ffffff", Vector4.ZERO))
	p.custom_minimum_size = Vector2(17, 17)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(key, 10, "#ffffff", true, false)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	return p


## 창 제목용 둥근 글자
static func display_label(text: String, size := 15, color = INK) -> Label:
	var l := label(text, size, color, true, false)
	l.add_theme_font_override("font", Fonts.display())
	return l


static func lip_style(bg, lip, radius := 14, border := 0, border_color = "#ffffff", pad := Vector4(16, 7, 16, 7), lip_h := 4) -> StyleBoxFlat:
	var s := sb(bg, radius, border, border_color, pad)
	s.shadow_color = Color(lip) if lip is String else lip
	s.shadow_size = 1
	s.shadow_offset = Vector2(0, lip_h)
	return s


static func base_theme() -> Theme:
	var t := Theme.new()
	t.default_font = Fonts.body()
	t.default_font_size = 12
	var field := sb("#fffdf6", 12, 2, LINE, Vector4(10, 6, 10, 6))
	var focus := sb("#fffdf6", 12, 2, GREEN, Vector4(10, 6, 10, 6))
	for type in ["LineEdit", "OptionButton", "SpinBox"]:
		t.set_stylebox("normal", type, field)
		t.set_stylebox("focus", type, focus)
		t.set_stylebox("hover", type, field)
		t.set_stylebox("pressed", type, field)
		t.set_stylebox("read_only", type, field)
		t.set_color("font_color", type, Color(INK))
		t.set_color("font_hover_color", type, Color(INK))
		t.set_color("font_pressed_color", type, Color(INK))
		t.set_color("font_focus_color", type, Color(INK))
		t.set_color("font_placeholder_color", type, Color(INK2))
		t.set_color("caret_color", type, Color(INK))
	t.set_stylebox("panel", "PopupMenu", sb("#fffdf6", 10, 2, OUTLINE, Vector4(6, 6, 6, 6)))
	t.set_stylebox("hover", "PopupMenu", sb(SAGE, 6))
	t.set_color("font_color", "PopupMenu", Color(INK))
	t.set_color("font_hover_color", "PopupMenu", Color(INK))
	t.set_stylebox("background", "ProgressBar", sb("#ece0c7", 99))
	t.set_stylebox("fill", "ProgressBar", sb(GREEN, 99))
	t.set_color("font_color", "ProgressBar", Color(0, 0, 0, 0))
	t.set_stylebox("scroll", "VScrollBar", sb(Color(0, 0, 0, 0), 99, 0, "#ffffff", Vector4(2, 0, 2, 0)))
	t.set_stylebox("grabber", "VScrollBar", sb("#e3cfa9", 99))
	t.set_stylebox("grabber_highlight", "VScrollBar", sb("#d6bd90", 99))
	t.set_stylebox("grabber_pressed", "VScrollBar", sb("#d6bd90", 99))
	t.set_stylebox("slider", "HSlider", sb("#ece0c7", 99, 0, "#ffffff", Vector4(0, 4, 0, 4)))
	t.set_stylebox("grabber_area", "HSlider", sb(GREEN, 99, 0, "#ffffff", Vector4(0, 4, 0, 4)))
	t.set_stylebox("grabber_area_highlight", "HSlider", sb(GREEN, 99, 0, "#ffffff", Vector4(0, 4, 0, 4)))
	t.set_color("font_color", "LinkButton", Color(GREEN_INK))
	t.set_color("font_color", "TooltipLabel", Color(INK))
	t.set_stylebox("panel", "TooltipPanel", sb(PANEL, 8, 2, OUTLINE, Vector4(8, 4, 8, 4)))
	for state in ["on","off"]:
		t.set_icon("checked" if state == "on" else "unchecked","CheckButton",load("res://assets/ui/reference/toggle-"+state+".svg"))
	for state in ["checked","unchecked"]:
		t.set_icon(state,"CheckBox",load("res://assets/ui/reference/box-"+state+".svg"))
	for state in ["grabber","grabber_highlight","grabber_disabled"]:
		t.set_icon(state,"HSlider",load("res://assets/ui/reference/slider-knob.svg"))
	for type in ["CheckBox", "CheckButton"]:
		t.set_color("font_color", type, Color(INK))
		t.set_color("font_hover_color", type, Color(INK))
		t.set_color("font_pressed_color", type, Color(INK))
		t.set_color("font_focus_color", type, Color(INK))
	return t


# ───── 아이콘 ─────
static func icon_tex(name: String) -> Texture2D:
	if not _icons.has(name):
		var overrides := {"paw":"paw","search":"search","family":"family-two","check_badge":"check-gold"}
		var p: String = "res://assets/ui/reference/"+str(overrides[name])+".svg" if overrides.has(name) else ICON_DIR + name + ".svg"
		_icons[name] = load(p) if ResourceLoader.exists(p) else null
	return _icons[name]


static func icon(name: String, size := 16, color = INK) -> TextureRect:
	var t := TextureRect.new()
	t.texture = icon_tex(name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(size, size)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if name not in ["coin", "sparkle_gold", "check_badge", "stamp", "stamp_white"]:
		t.modulate = Color(color) if color is String else color
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## "🐾 돌보기" → ["paw", "돌보기"]. 앞 이모지가 아이콘으로 바뀌지 않으면 ["", 원문]
static func split_icon(text: String) -> Array:
	var t := text.strip_edges()
	if t.is_empty():
		return ["", text]
	var first := t.substr(0, 1)
	if EMOJI_ICON.has(first):
		var rest := t.substr(1)
		if rest.begins_with("️"):
			rest = rest.substr(1)
		return [EMOJI_ICON[first], rest.strip_edges()]
	return ["", text]


## 앞 이모지를 아이콘으로 바꾼 한 줄 (아이콘 + 글자)
static func ilabel(text: String, size := 12, color = INK, icon_color = null) -> Control:
	var s := split_icon(text)
	var l := label(s[1], size, color, true, false)
	if s[0] == "":
		return l
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(size * 0.4))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(icon(s[0], int(size * 1.25), icon_color if icon_color != null else color))
	h.add_child(l)
	return h


# ───── 글자 ─────
static func label(text: String, size := 12, color = INK, title := false, wrap := true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Fonts.title() if title else Fonts.body())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(color) if color is String else color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func center_label(text: String, size := 12, color = INK, title := false) -> Label:
	var l := label(text, size, color, title, false)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.tooltip_text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func rich(bbcode: String, size := 12, color := INK) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = bbcode
	r.add_theme_font_override("normal_font", Fonts.body())
	r.add_theme_font_override("bold_font", Fonts.title())
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_color_override("default_color", Color(color))
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return r


static func rich_inline(bbcode: String, size := 12, color := INK) -> RichTextLabel:
	var r := rich(bbcode, size, color)
	r.autowrap_mode = TextServer.AUTOWRAP_OFF
	r.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return r


static func h2(text: String, size := 16) -> Label:
	return label(text, size, INK, true, false)


static func h3(text: String) -> Label:
	return label(text, 13, INK2, true)


static func hint(text: String) -> Label:
	var note := label("",10,INK2)
	note.visible = false
	return note


## 가운데 글자 + 양옆 선 ("── 함께할 수 있는 고양이 ──")
static func section(text: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation",9)
	h.add_child(icon("leaf",18,GREEN))
	var title := label(text,14,INK,true,true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(title)
	var leaf := TextureRect.new()
	leaf.texture = load("res://assets/ui/reference/leaf-right.svg")
	leaf.custom_minimum_size = Vector2(27,25)
	leaf.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	leaf.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	h.add_child(leaf)
	return h


const BTN := {
	"yellow": ["#f5d369", "#e1bd56", INK, "#f5d369"],
	"leaf": [GREEN,GREEN_D,"#ffffff",GREEN_D],"green": [GREEN,GREEN_D,"#ffffff",GREEN_D],"blue": [GREEN,GREEN_D,"#ffffff",GREEN_D],
	"peach": [PEACH,PEACH_D,"#ffffff",PEACH_D],"gray": ["#e0e7b9","#c5d096",INK,"#e0e7b9"],"sage": ["#e0e7b9","#c5d096",INK,"#e0e7b9"],
	"pale": ["#fff0d0","#ddc59b",INK,"#d5bb8d"]
}

static func button(text: String, cb: Callable = Callable(), variant := "leaf", small := false, disabled := false) -> Button:
	var b := Button.new()
	var parts := split_icon(text)
	b.text = parts[1]
	b.clip_text = parts[1].length() > 12
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.tooltip_text = parts[1]
	b.focus_mode = Control.FOCUS_ALL
	var c: Array = BTN[variant]
	var chip: bool = false
	var pad := Vector4(11, 5, 12, 5) if small else Vector4(16, 8, 18, 8)
	var r := 11 if small else 14
	var lip := 1 if small else 2
	r = 99
	b.add_theme_stylebox_override("normal", lip_style(c[0], c[1], r, 0, c[3], pad, lip))
	b.add_theme_stylebox_override("hover", lip_style(Color(c[0]).lightened(0.035), c[1], r, 0, c[3], pad, lip))
	b.add_theme_stylebox_override("pressed", lip_style(Color(c[0]).darkened(0.03), c[1], r, 0, c[3], Vector4(pad.x, pad.y + 2, pad.z, pad.w - 2), 1))
	b.add_theme_stylebox_override("disabled", lip_style("#ece5d6", "#ddd2bd", r, 0, "#ddd2bd", pad, lip))
	b.add_theme_stylebox_override("focus", sb(Color(0, 0, 0, 0), r, 2, GOLD, pad))
	b.add_theme_font_override("font", Fonts.title())
	b.add_theme_font_size_override("font_size", 12 if small else 14)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, Color(c[2]))
	b.add_theme_color_override("font_disabled_color", Color("#b5a78e"))
	if parts[0] != "":
		b.icon = icon_tex(parts[0])
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 15 if small else 20)
		b.add_theme_constant_override("h_separation", 5)
		for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
			b.add_theme_color_override(k, Color(c[2]))
		b.add_theme_color_override("icon_disabled_color", Color("#b5a78e"))
	elif chip:
		_icon_chip(b, parts[0], Color(c[2]), variant in ["leaf", "green", "blue", "peach"])
	if not small and variant != "peach":
		var art: String = {"leaf":"sage","green":"sage","blue":"sage","gray":"palegreen","sage":"palegreen","yellow":"yellow","pale":"cream"}[variant]
		var backdrop := CapsuleButtonArt.new()
		backdrop.texture = load("res://assets/ui/reference/button-"+art+".svg")
		backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		backdrop.show_behind_parent = true
		b.add_child(backdrop)
		backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pad = Vector4(20,8,22,10)
		for state in ["normal","hover","pressed","disabled"]:
			var wash := Color.TRANSPARENT
			if state == "hover": wash = Color(1,1,1,0.08)
			if state == "pressed": wash = Color(0.3,0.25,0.1,0.07)
			if state == "disabled": wash = Color(0.94,0.91,0.83,0.82)
			b.add_theme_stylebox_override(state,sb(wash,99,0,"#ffffff",pad))
	b.disabled = disabled
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size.y = 32 if small else 46
	var text_width := Fonts.title().get_string_size(parts[1],HORIZONTAL_ALIGNMENT_LEFT,-1,12 if small else 14).x
	b.custom_minimum_size.x = minf(176 if small else 224,text_width+pad.x+pad.z+(22 if parts[0] != "" else 0))
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


## 버튼 왼쪽 동그란 칩 안의 아이콘 (Piece by Piece 버튼의 키 표시처럼)
static func _icon_chip(b: Button, name: String, color: Color, on_color: bool) -> void:
	var holder := Panel.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_theme_stylebox_override("panel", sb(Color(1, 1, 1, 0.28) if on_color else Color(1, 1, 1, 0.85), 99))
	holder.custom_minimum_size = Vector2(20, 20)
	holder.size = Vector2(20, 20)
	var ic := icon(name, 13, color)
	ic.position = Vector2(3.5, 3.5)
	ic.size = Vector2(13, 13)
	holder.add_child(ic)
	b.add_child(holder)
	var place := func():
		holder.position = Vector2(6, (b.size.y - 20) / 2.0 - 1)
	b.resized.connect(place)
	place.call()


## 동그란 아이콘 버튼. text가 아이콘 이름(예: "close")이거나 이모지/글자
static func icon_button(text: String, cb: Callable, size := 26, bg = Color(0, 0, 0, 0), color := INK, font_size := 14) -> Button:
	var b := Button.new()
	var name: String = text if icon_tex(text) != null and text.length() > 1 else (split_icon(text)[0] if split_icon(text)[0] != "" else "")
	var clear: bool = bg is Color and bg.a == 0
	var st := sb(bg, 99)
	var hv := sb(Color(ROW), 99) if clear else sb(Color(bg).lightened(0.08) if bg is String else bg.lightened(0.08), 99)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	b.add_theme_stylebox_override("focus", sb(Color(0, 0, 0, 0), 99, 2, GOLD))
	if name != "":
		b.icon = icon_tex(name)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.expand_icon = true
		var pad := int(size * 0.24)
		for k in ["normal", "hover", "pressed", "focus"]:
			var s: StyleBox = b.get_theme_stylebox(k)
			s.content_margin_left = pad
			s.content_margin_right = pad
			s.content_margin_top = pad
			s.content_margin_bottom = pad
		for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
			b.add_theme_color_override(k, Color(color))
	else:
		b.text = text
		b.add_theme_font_override("font", Fonts.title())
		b.add_theme_font_size_override("font_size", font_size)
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, Color(color))
	b.custom_minimum_size = Vector2(size, size)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(cb)
	return b


## 제목 리본: 위 테두리에 걸치는 크림색 알약 (아이콘 + 제목)
static func banner(title: String, icon_name := "paw", size := 13) -> PanelContainer:
	var p := PanelContainer.new()
	var s := sb(Color.TRANSPARENT,0,0,"#ffffff",Vector4(20,6,20,7))
	s.skew = Vector2.ZERO
	s.shadow_color = Color(0.1, 0.2, 0.12, 0.25)
	s.shadow_size = 0
	s.shadow_offset = Vector2(0, 2)
	p.add_theme_stylebox_override("panel",s)
	var ribbon: Texture2D = load("res://assets/ui/reference/name-ribbon.svg")
	p.draw.connect(func(): p.draw_texture_rect(ribbon,Rect2(Vector2.ZERO,p.size),false))
	p.resized.connect(p.queue_redraw)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	if icon_name != "":
		h.add_child(icon(icon_name, int(size * 1.1), "#ffffff"))
	var tl := label(title, size, "#ffffff", true, false)
	tl.add_theme_font_override("font", Fonts.display())
	h.add_child(tl)
	p.add_child(h)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func segmented(items: Array, current: String, cb: Callable, size := 11) -> Control:
	var bg := PanelContainer.new()
	bg.add_theme_stylebox_override("panel", sb(ROW, 99, 0, "#ffffff", Vector4(3, 3, 3, 3)))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	bg.add_child(h)
	for it in items:
		var key: String = it[0]
		var on := key == current
		var parts := split_icon(it[1])
		var b := Button.new()
		b.text = parts[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var st := lip_style(GREEN, GREEN_D, 99, 0, "#ffffff", Vector4(10, 3, 10, 3), 2) if on else sb(Color(0, 0, 0, 0), 99, 0, "#ffffff", Vector4(10, 3, 10, 3))
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st if on else sb("#ead6b2", 99, 0, "#ffffff", Vector4(10, 3, 10, 3)))
		b.add_theme_stylebox_override("pressed", st)
		b.add_theme_stylebox_override("focus", st)
		b.add_theme_font_override("font", Fonts.title())
		b.add_theme_font_size_override("font_size", size)
		var col := Color.WHITE if on else Color(INK)
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, col)
		if parts[0] != "":
			b.icon = icon_tex(parts[0])
			b.add_theme_constant_override("icon_max_width", size + 2)
			for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
				b.add_theme_color_override(k, col)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(func(): cb.call(key))
		h.add_child(b)
	return bg


static func folder_tabs(items: Array, current: String, cb: Callable, size := 11) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	for it in items:
		var key: String = it[0]
		var on := key == current
		var parts := split_icon(it[1])
		var b := Button.new()
		b.text = parts[1]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var st := lip_style(GREEN if on else ROW, GREEN_D if on else "#dcc69f", 12, 0, "#ffffff", Vector4(8, 5, 8, 5), 3)
		for k in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(k, st)
		b.add_theme_font_override("font", Fonts.title())
		b.add_theme_font_size_override("font_size", size)
		var col := Color.WHITE if on else Color(INK)
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, col)
		if parts[0] != "":
			b.icon = icon_tex(parts[0])
			b.add_theme_constant_override("icon_max_width", size + 4)
			for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
				b.add_theme_color_override(k, col)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(func(): cb.call(key))
		h.add_child(b)
	return h


static func chip(text: String, on := false, cb: Callable = Callable()) -> Control:
	var bg := MINT if on else ROW
	var border := MINT if on else ROW
	var color := GREEN_INK if on else INK
	if cb.is_valid():
		var b := Button.new()
		b.text = text
		var st := sb(bg, 99, 2, border, Vector4(10, 1, 10, 1))
		for k in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(k, st)
		b.add_theme_font_override("font", Fonts.title())
		b.add_theme_font_size_override("font_size", 10)
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, Color(color))
		b.pressed.connect(cb)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		return b
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb(bg, 99, 2, border, Vector4(9, 1, 9, 1)))
	p.add_child(ilabel(text, 11, color))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func badge(text: String, color: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb(Color(color).lerp(Color("#fff8ea"), 0.7), 99, 0, "#ffffff", Vector4(8, 0, 8, 1)))
	p.add_child(label(text, 10, Color(color).darkened(0.3), true, false))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return p


## 카드 머리표 ("아빠"·"엄마" 같은 알약)
static func tab_pill(text: String, color: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb(color, 99, 0, "#ffffff", Vector4(10, 0, 10, 1)))
	p.add_child(label(text, 11, "#ffffff", true, false))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return p


static func box(children: Array, bg := "#ffffff", border := LINE, radius := 14, border_w := 2, pad := 10) -> PanelContainer:
	var p := PanelContainer.new()
	# Piece by Piece처럼 테두리 없이 면으로: 흰 칸은 연한 베이지로
	var fill = "#fbf3e3" if (bg is String and bg == "#ffffff") else bg
	p.add_theme_stylebox_override("panel", paper_style(maxi(16,pad)) if bg is String and bg == "#ffffff" else sb(fill, radius, 0, border, Vector4(pad, pad, pad, pad)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	for c in children:
		if c != null:
			v.add_child(c)
	p.add_child(v)
	return p


static func row(children: Array, sep := 6, wrap := true) -> Container:
	var r: Container = HFlowContainer.new() if wrap else HBoxContainer.new()
	r.add_theme_constant_override("h_separation" if wrap else "separation", sep)
	if wrap:
		r.add_theme_constant_override("v_separation", 9)
	for c in children:
		if c != null:
			r.add_child(c)
	return r


static func hbox(children: Array, sep := 6) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", sep)
	for c in children:
		if c != null:
			r.add_child(c)
	return r


static func pair(a: Control, b: Control, sep := 12) -> HBoxContainer:
	a.custom_minimum_size.x = minf(a.custom_minimum_size.x,110)
	b.custom_minimum_size.x = minf(b.custom_minimum_size.x,110)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return hbox([a, b], sep)


static func vbox(children: Array, sep := 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	for c in children:
		if c != null:
			v.add_child(c)
	return v


static func expand() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func bar(ratio: float, height := 10) -> Control:
	var back := Panel.new()
	back.custom_minimum_size = Vector2(0, height)
	back.add_theme_stylebox_override("panel", sb("#efe3cb", 99))
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := Panel.new()
	fill.add_theme_stylebox_override("panel", sb(GREEN, 99))
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(fill)
	back.resized.connect(func():
		fill.position = Vector2.ZERO
		var w := back.size.x * clampf(ratio, 0, 1)
		fill.size = Vector2(maxf(back.size.y, w) if ratio > 0 else 0.0, back.size.y))
	return back


static func grid(children: Array, width: float, min_w := 96.0, gap := 7) -> GridContainer:
	var g := GridContainer.new()
	g.columns = maxi(1, int(floor((width + gap) / (min_w + gap))))
	g.add_theme_constant_override("h_separation", gap)
	g.add_theme_constant_override("v_separation", gap)
	for c in children:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(c)
	return g


static func grid_cols(children: Array, cols: int, gap := 7) -> GridContainer:
	var g := GridContainer.new()
	g.columns = maxi(1, cols)
	g.add_theme_constant_override("h_separation", gap)
	g.add_theme_constant_override("v_separation", gap)
	for c in children:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(c)
	return g


## 실제 고양이 모델을 찍은 이미지 (Thumbnails)
static func thumb(cat: Dictionary, px := 130, display := 0) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Thumbnails.get_texture(cat, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var d := display if display > 0 else px
	t.custom_minimum_size = Vector2(d, d)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## 고양이 그림 칸: 밝은 크림 바탕 + 아래쪽 따뜻한 그라데이션 (컨셉 카드처럼)
static func thumb_bg(cat: Dictionary, px := 130, display := 0, radius := 12) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb("#f7ecd6", radius))
	p.add_child(thumb(cat, px, display))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## 이웃 NPC 실제 모델 얼굴 이미지
static func npc_portrait(index: int, px := 128, display := 64) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Thumbnails.get_npc_texture(index, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(display, display)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## 고양이 신분표: [성별 알약][이름 알약][등급 알약] — 도감 밖 모든 곳에서 같은 모양으로 쓴다.
## 등급 알약은 등급별 색을 항상 유지한다.
const SEX_COLORS := {"M": "#5d9ad6", "F": "#e57a9c"}

static func cat_tags(c: Dictionary, size := 11, max_name := 7, center := true, show_sex := true) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if center: row.alignment = BoxContainer.ALIGNMENT_CENTER
	var pad_y := maxi(0, size / 10)
	var sex_col: String = SEX_COLORS.get(c["sex"], INK)
	var sex := PanelContainer.new()
	sex.add_theme_stylebox_override("panel", sb(Color(sex_col).lerp(Color("#fff8ea"), 0.72), 99, 0, "#ffffff", Vector4(6, pad_y, 6, pad_y + 1)))
	var mark := illustration("male" if c["sex"] == "M" else "female", int(size * 1.1), int(size * 1.3))
	mark.modulate = Color(sex_col).darkened(0.15)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sex.add_child(mark)
	var full: String = str(c["name"])
	var shown := full if full.length() <= max_name else full.left(max_name - 1) + "…"
	var name_pill := PanelContainer.new()
	name_pill.add_theme_stylebox_override("panel", sb("#fff3dc", 99, 1, LINE, Vector4(8, pad_y, 8, pad_y + 1)))
	name_pill.add_child(label(shown, size + 1, INK, true, false))
	name_pill.tooltip_text = full
	var gi := clampi(int(c.get("grade", 0)), 0, Params.GRADE_COLORS.size() - 1)
	var grade_col: String = Params.GRADE_COLORS[gi]
	var grade := PanelContainer.new()
	grade.add_theme_stylebox_override("panel", sb(Color(grade_col).lerp(Color("#fff8ea"), 0.7), 99, 0, "#ffffff", Vector4(8, pad_y, 8, pad_y + 1)))
	grade.add_child(label(Params.GRADES[gi], size, Color(grade_col).darkened(0.3), true, false))
	for pill in ([sex, name_pill, grade] if show_sex else [name_pill, grade]):
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(pill)
	return row


static func sex_text(c: Dictionary) -> String:
	return "[color=#5d9ad6]♂[/color]" if c["sex"] == "M" else "[color=#e57a9c]♀[/color]"


static func sex_label(c: Dictionary, size := 12) -> Label:
	return label("♂" if c["sex"] == "M" else "♀", size, "#5d9ad6" if c["sex"] == "M" else "#e57a9c", true, false)


static func fmt(ms: float) -> String:
	var s := ceili(ms / 1000.0)
	if s >= 3600:
		return "%d시간 %d분" % [s / 3600, (s % 3600) / 60]
	return "%d:%02d" % [s / 60, s % 60]


static func spacer(h := 6) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func divider() -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 4
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer


## 정보 줄: 아이콘 이름 · 오른쪽 값 (컨셉의 상세 표)
static func info_row(icon_text: String, name: String, value, size := 11) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var ic: String = split_icon(icon_text)[0] if icon_text != "" else ""
	if ic != "":
		h.add_child(icon(ic, size + 4, INK2))
	var n := label(name, size, INK2, true, false)
	n.custom_minimum_size = Vector2(62, 0)
	h.add_child(n)
	if value is Control:
		h.add_child(value)
	else:
		var v := label(str(value), size, INK, true, true)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
	return h


## Nine-slice paper asset: stitch stays a fixed distance from the card edge.
static func paper_style(pad := 22) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = load("res://assets/ui/reference/inset-paper.svg")
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		style.set_texture_margin(side,20)
		style.set_content_margin(side,maxi(22,pad))
	return style


static func illustration(name: String, width := 132, height := 96) -> TextureRect:
	var image := TextureRect.new()
	image.texture = load("res://assets/ui/reference/"+name+".svg")
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2(width,height)
	image.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return image


static func feature_note(art: String, title: String, description: String) -> Control:
	var copy := vbox([label(title,14,INK,true)],5)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return box([hbox([illustration(art,64,62),copy],12)],"#ffffff",LINE,16,1,16)


static func guide_line(icon_name: String, title: String, description: String) -> Control:
	var copy := vbox([label(title,13,INK,true),label(description,11,INK2)],4)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var symbol := icon(icon_name,22,GREEN)
	symbol.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return hbox([symbol,copy],12)


## Two readable lines for user names; full text remains available on hover.
static func cat_caption(text: String, size := 12) -> Label:
	var caption := label(text,size,INK,true,true)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.max_lines_visible = 2
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.tooltip_text = text
	return caption
