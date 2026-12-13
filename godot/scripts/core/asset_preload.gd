class_name AssetPreload
extends RefCounted
## 최적화: 게임을 열자마자 큰 모델(GLB)을 여러 스레드에서 한꺼번에 불러 둠.
## 그동안 메인 스레드는 지형·UI를 만들고, 실제로 쓸 때 get()이 (아직이면 기다렸다가) 꺼내 줌.
## 요청하지 않은 파일은 예전처럼 바로 load().

static var _requested := {}


static func start(paths: Array) -> void:
	for p in paths:
		if p is String and not _requested.has(p) and ResourceLoader.exists(p):
			if ResourceLoader.load_threaded_request(p, "", true) == OK:
				_requested[p] = true


static func get_resource(path: String) -> Resource:
	if _requested.has(path):
		_requested.erase(path)
		var r := ResourceLoader.load_threaded_get(path)
		if r != null:
			return r
	return load(path) if ResourceLoader.exists(path) else null


## 이번 판에 쓸 모델 목록: 고양이·집사·이웃(무작위로 고른 5명)·맵 배치에 쓴 배경 에셋
static func game_assets() -> Array:
	var out := [ModelCat.ADULT_PATH, ModelCat.KITTEN_PATH, HumanModel.main_path(), GrandmaModel.model_path()]
	var layout := MapLayout.current()
	var slots: Array = layout["places"]["neighbors"].get("slots", [])
	HumanModel.choose_npcs(slots.size() if not slots.is_empty() else 5)
	out.append_array(HumanModel.chosen_paths())
	var ids := {}
	for item in ThemeAssets.apply_props(layout["props"]):
		ids[item["asset"]] = true
	for id in MapLayout.place_asset_ids(layout):
		ids[id] = true
	for id in ids:
		var e := Props.entry(id)
		if not e.is_empty():
			out.append(ThemeAssets.path(Props.BASE + e["file"]))
	return out
