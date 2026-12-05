class_name ThemeAssets
extends RefCounted
## 테마 맵(크리스마스) 파일 바꿔 끼우기 — 웹 js/look.js 와 같은 방식.
## res://assets/web/themes/<테마>/files.json 에 적힌 파일(예: "models/props/fir_tree.glb", "textures/grass_soft.png")만
## 테마 폴더 것으로 바꾸고, 나머지는 원래 res://assets/web/ 파일 그대로 씀.
## props-extra.json: 테마 맵에만 더하는 소품(props)·숨기는 기본 소품(hide: "에셋@x,z")·다른 소품 위에 올리기(on/lift)

const ROOT := "res://assets/web/"
const DIRS := {"christmas": "res://assets/web/themes/christmas/"}

static var _files_theme := ""
static var _files := {}
static var _extra_theme := ""
static var _extra := {}


static func active() -> bool:
	return DIRS.has(Params.MAP_THEME)


static func dir() -> String:
	return DIRS.get(Params.MAP_THEME, ROOT)


static func _read_json(path: String):
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


static func files() -> Dictionary:
	if _files_theme != Params.MAP_THEME:
		_files_theme = Params.MAP_THEME
		_files = {}
		if active():
			var list = _read_json(dir() + "files.json")
			if list is Array:
				for rel in list: _files[str(rel)] = true
	return _files


## 원래 경로(res://assets/web/...) → 테마 맵이고 목록에 있으면 테마 폴더 경로
static func path(full: String) -> String:
	if not active() or not full.begins_with(ROOT):
		return full
	var rel := full.substr(ROOT.length())
	if files().has(rel) and ResourceLoader.exists(dir() + rel):
		return dir() + rel
	return full


static func extra() -> Dictionary:
	if _extra_theme != Params.MAP_THEME:
		_extra_theme = Params.MAP_THEME
		_extra = {}
		if active():
			var data = _read_json(dir() + "props-extra.json")
			if data is Dictionary: _extra = data
	return _extra


## 숨길 소품 키 "에셋@x,z" (x·z는 배치 파일 숫자를 웹 JS 문자열과 같게: 정수면 소수점 없이)
static func prop_key(item: Dictionary) -> String:
	return "%s@%s,%s" % [item.get("asset", ""), _num(item.get("x", 0.0)), _num(item.get("z", 0.0))]


static func _num(v) -> String:
	var f := float(v)
	if is_equal_approx(f, roundf(f)): return str(int(roundf(f)))
	var s := String.num(f, 6)
	return s


## 배치 목록 + 테마 추가 소품, 숨긴 기본 소품은 뺌
static func apply_props(props: Array) -> Array:
	if not active():
		return props
	var ex := extra()
	var hidden := {}
	for h in ex.get("hide", []): hidden[str(h)] = true
	var out := []
	for item in props:
		if not hidden.has(prop_key(item)): out.append(item)
	for item in ex.get("props", []):
		var it: Dictionary = item.duplicate(true)
		it["themeExtra"] = true
		out.append(it)
	return out


## 사람 캐릭터 파일 (테마 맵이면 겨울 옷 버전)
static func main_human() -> Dictionary:
	if Params.MAP_THEME == "christmas" and ResourceLoader.exists(dir() + "characters/main_winter.glb"):
		return {"glb": dir() + "characters/main_winter.glb", "smile": dir() + "characters/main_winter_smile.png"}
	return {}


static func npc_dir() -> String:
	if Params.MAP_THEME == "christmas" and FileAccess.file_exists(dir() + "characters/npcs/manifest.json"):
		return dir() + "characters/npcs/"
	return ""


static func grandma() -> Dictionary:
	if Params.MAP_THEME == "christmas" and ResourceLoader.exists(dir() + "characters/npc03/npc_03_nordic.glb"):
		return {"glb": dir() + "characters/npc03/npc_03_nordic.glb", "smile": dir() + "characters/npc03/npc_03_nordic_smile.png", "scale": 1.2595211971716092}
	return {}
