class_name VillageBallot
extends RefCounted
## Local-only SNS prototype. Existing saves may omit this field.
static func valid(data, cats: Dictionary) -> bool:
	if not data is Dictionary or not data.get("entries") is Array or not data.get("voted") is Array: return false
	if data["entries"].size()>50: return false
	var seen := {}
	for entry in data["entries"]:
		if not entry is Dictionary or not entry.get("catId") is String or not cats.has(entry["catId"]): return false
		var votes = entry.get("votes")
		if not (votes is int or votes is float) or not is_finite(float(votes)) or votes<0 or votes>1000000000 or floor(votes)!=votes: return false
		if seen.has(entry["catId"]): return false
		if entry.has("owner") and (not entry["owner"] is String or entry["owner"].length()>80): return false
		if entry.has("supporters"):
			if not entry["supporters"] is Dictionary or entry["supporters"].size()>50: return false
			var counted := 0
			for who in entry["supporters"]:
				var count = entry["supporters"][who]
				if not who is String or who.length()>80 or not (count is int or count is float): return false
				if not is_finite(float(count)) or count<1 or count>votes or floor(count)!=count: return false
				counted += int(count)
			if counted>votes: return false
		seen[entry["catId"]] = true
	var voted := {}
	for id in data["voted"]:
		if not id is String or not seen.has(id) or voted.has(id): return false
		for entry in data["entries"]:
			if entry["catId"] == id and entry["votes"] < 1: return false
		voted[id] = true
	return true

static func seed_entries(npcs: Array) -> Dictionary:
	var entries := []
	for i in mini(3,npcs.size()):
		if not npcs[i]["cats"].is_empty(): entries.append({"catId":npcs[i]["cats"][0],"votes":[17,12,9][i],"owner":npcs[i]["name"]})
	return {"entries":entries,"voted":[]}

static func post(data: Dictionary,id: String,owned: Array) -> bool:
	# 전시 모드에서 앞사람들이 남긴 고양이("hall")는 이 판의 게시 한도(50)에 세지 않는다
	if not owned.has(id) or data["entries"].filter(func(e): return not e.get("hall",false)).size()>=50: return false
	for entry in data["entries"]:
		if entry["catId"] == id: return false
	data["entries"].append({"catId":id,"votes":0,"owner":"나"})
	return true

static func vote(data: Dictionary,id: String,voter := "나") -> bool:
	for entry in data["entries"]:
		if entry["catId"] != id: continue
		if int(entry["votes"])>=1000000000: return false
		entry["votes"] = int(entry["votes"])+1
		if not entry.has("supporters"): entry["supporters"] = {}
		entry["supporters"][voter] = int(entry["supporters"].get(voter,0))+1
		return true
	return false

static func leader(data: Dictionary) -> Dictionary:
	var best := {}
	for entry in data.get("entries",[]):
		if best.is_empty() or entry["votes"]>best["votes"]: best = entry
	return best

static func ranked(data: Dictionary) -> Array:
	var entries: Array = data.get("entries",[]).duplicate()
	var order := {}
	for i in entries.size(): order[entries[i]["catId"]] = i
	entries.sort_custom(func(a,b): return order[a["catId"]]<order[b["catId"]] if a["votes"]==b["votes"] else a["votes"]>b["votes"])
	return entries
