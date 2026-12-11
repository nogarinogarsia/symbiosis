class_name Fonts
extends RefCounted
## UI 글꼴: 제목·버튼은 온글잎 박다현체(온글잎·보이저엑스 무료 배포, 12/8 배민 주아에서 교체).
## 본문은 컴퓨터 화면 나눔스퀘어라운드(네이버 무료 배포, 12/11 고운돋움에서 교체), 모바일(세로) 화면은 고운돋움(SIL OFL 1.1) 그대로.
## 이모지는 Noto Color Emoji(웹) / 시스템 이모지 글꼴로 대체.
const TITLE_PATH := "res://assets/fonts/OwnglyphParkDaHyun.ttf"
const BODY_PATH := "res://assets/fonts/NanumSquareRoundR.ttf"
const MOBILE_BODY_PATH := "res://assets/fonts/GowunDodum-Regular.ttf"
const EMOJI_PATH := "res://assets/fonts/NotoColorEmoji.ttf"

const DISPLAY_PATH := TITLE_PATH

static var _title: Font
static var _body: FontVariation
static var _body_desktop: Font
static var _body_mobile: Font
static var _display: Font


## 창 제목·이름표·큰 숫자에만 쓰는 둥근 글꼴 (모여봐요 동물의 숲처럼 제목은 둥글게, 나머지는 깔끔하게)
static func display() -> Font:
	if _display == null:
		_display = title()
	return _display


static func _fallbacks() -> Array[Font]:
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Malgun Gothic", "Apple SD Gothic Neo", "Noto Sans KR", "sans-serif"])
	var emoji := SystemFont.new()
	emoji.font_names = PackedStringArray(["Segoe UI Emoji", "Apple Color Emoji", "Noto Color Emoji"])
	var out: Array[Font] = []
	# 웹은 시스템 글꼴을 못 쓰므로 Noto Color Emoji(OFL)를 함께 넣어 모든 기기에서 같은 이모지로
	if ResourceLoader.exists(EMOJI_PATH):
		out.append(load(EMOJI_PATH))
	out.append(load("res://assets/fonts/GowunDodum-Regular.ttf"))   # 없는 기호(①, ⓘ 등)
	out.append(sys)
	out.append(emoji)
	return out


static func _make(path: String) -> Font:
	var f: FontFile = (load(path) as FontFile).duplicate()
	f.fallbacks = _fallbacks()
	return f


## 박다현체는 같은 크기에서 글자가 주아체보다 작고 살짝 아래에 앉음 →
## 메모리 안에서만 크게(파일은 그대로) + 기준선을 조금 올려 버튼·알약 가운데에 오게
const TITLE_SCALE := 1.2
const TITLE_BASELINE := -0.05

static func title() -> Font:
	if _title == null:
		var v := FontVariation.new()
		v.base_font = _scaled(_make(TITLE_PATH), TITLE_SCALE)
		v.baseline_offset = TITLE_BASELINE
		_title = v
	return _title


## 글꼴 데이터의 head.unitsPerEm만 줄여 글자·간격·줄 높이를 함께 키움 (원본 파일은 수정하지 않음)
static func _scaled(src: FontFile, k: float) -> FontFile:
	var d: PackedByteArray = src.data.duplicate()
	if d.size() < 12: return src
	var tables := (d[4] << 8) | d[5]
	for i in tables:
		var rec := 12 + i * 16
		if d.slice(rec, rec + 4).get_string_from_ascii() == "head":
			var off := (d[rec + 8] << 24) | (d[rec + 9] << 16) | (d[rec + 10] << 8) | d[rec + 11]
			var upem := (d[off + 18] << 8) | d[off + 19]
			var nu := int(round(upem / k))
			d[off + 18] = (nu >> 8) & 0xff
			d[off + 19] = nu & 0xff
			var out := FontFile.new()
			out.data = d
			out.fallbacks = src.fallbacks
			return out
	return src


static func body() -> Font:
	if _body == null:
		_body_desktop = _make(BODY_PATH)
		_body = FontVariation.new()
		_body.base_font = _body_desktop
	return _body


## 세로(모바일) 배치면 본문 글꼴을 예전 고운돋움으로 (모바일 화면은 바꾸지 않음)
static func set_narrow(narrow: bool) -> void:
	var f := body() as FontVariation
	if narrow and _body_mobile == null:
		_body_mobile = _make(MOBILE_BODY_PATH)
	var want: Font = _body_mobile if narrow else _body_desktop
	if f.base_font != want:
		f.base_font = want
