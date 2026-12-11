class_name Matchmaker
extends RefCounted
## Exact Mendelian probabilities; suggestions never perform breeding remotely.
static func options(game: GameState,owned_id: String) -> Dictionary:
	var own = game.cat(owned_id)
	var choices := {}
	if own == null or not game.mine.has(owned_id) or own.get("personality") == null: return choices
	var partners: Array = game.shop_cats().duplicate()
	for npc in game.npcs:
		for id in npc["cats"]: partners.append(game.cat(id))
	for partner in partners:
		if partner == null or partner["sex"] == own["sex"] or partner.get("personality") == null: continue
		if CatEngine.is_forbidden_pair(own,partner) != "": continue
		var father: Dictionary = own if own["sex"] == "M" else partner
		var mother: Dictionary = own if own["sex"] == "F" else partner
		var distribution := Genetics.offspring_distribution(father["genome"],mother["genome"])
		var same: bool = own["grade"] == partner["grade"]
		var fur_chance: float = Params.bonus_row(own["grade"])[0] if same else 0.0
		for phenotype in distribution:
			var chance: float = distribution[phenotype]*(1-fur_chance)
			if chance<=0: continue
			if phenotype == "calico":
				for pattern in 3: _add(choices,"calico:"+str(pattern),partner["id"],chance/3)
			else: _add(choices,phenotype,partner["id"],chance)
		if same:
			for special in CatEngine.SPECIAL_KEYS: _add(choices,special,partner["id"],fur_chance/4)
			var alien_share := fur_chance*CatEngine.ALIEN_KEYS.size()/CatEngine.SPECIAL_KEYS.size()
			_add(choices,"costume:alienglasses",partner["id"],alien_share)
			for tier in 3:
				var pool := Params.skin_pool(tier)
				for costume in pool: _add(choices,"costume:"+costume,partner["id"],(1-alien_share)*float(Params.bonus_row(own["grade"])[tier+1])/pool.size())
	return choices

static func _add(choices: Dictionary,key: String,partner: String,chance: float) -> void:
	if chance<=0: return
	if not choices.has(key): choices[key] = []
	choices[key].append({"partner":partner,"chance":chance})

static func percent(chance: float) -> String:
	return "<0.1%" if chance<.001 else "%s%%" % ("%.1f" % (chance*100)).trim_suffix(".0")
