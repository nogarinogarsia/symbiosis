class_name Genetics
extends RefCounted
## CAT_STAGE1_SPEC: 독립 B/D/S/C + X연관 O. 보너스와 분리된 순수 유전 엔진.
const AUTOSOMAL := ["B", "D", "S", "C"]
const LOCI: Array[String] = ["B", "D", "S", "C", "O"]
const ALLELES := {"B":["B","b"],"D":["D","d"],"S":["S","s"],"C":["C","cs"],"O":["O","o"]}
const PHENOTYPES := {
	"black":{"name":"블랙","grade":"common","base":"black","bicolor":false},
	"black_bicolor":{"name":"블랙 바이컬러","grade":"common","base":"black","bicolor":true},
	"chocolate":{"name":"초콜릿","grade":"common","base":"chocolate","bicolor":false},
	"blue":{"name":"블루","grade":"common","base":"blue","bicolor":false},
	"chocolate_bicolor":{"name":"초콜릿 바이컬러","grade":"common","base":"chocolate","bicolor":true},
	"blue_bicolor":{"name":"블루 바이컬러","grade":"uncommon","base":"blue","bicolor":true},
	"lilac":{"name":"라일락","grade":"uncommon","base":"lilac","bicolor":false},
	"lilac_bicolor":{"name":"라일락 바이컬러","grade":"rare","base":"lilac","bicolor":true},
	"white":{"name":"화이트","grade":"uncommon","base":"white","bicolor":false},
	"cheese":{"name":"치즈","grade":"uncommon","base":"cheese","bicolor":false},
	"calico":{"name":"삼색","grade":"rare","base":"calico","bicolor":true},
	"siamese":{"name":"샴","grade":"epic","base":"siamese","bicolor":false},
	"ragdoll":{"name":"랙돌","grade":"epic","base":"ragdoll","bicolor":true},
}
const PHENOTYPE_ORDER: Array[String] = ["black","black_bicolor","chocolate","blue","chocolate_bicolor","blue_bicolor","lilac","lilac_bicolor","white","cheese","calico","siamese","ragdoll"]
const GRADE_ORDER: Array[String] = ["common","uncommon","rare","epic","mythic"]
const GRADE_NAMES := {"common":"커먼","uncommon":"언커먼","rare":"레어","epic":"에픽","mythic":"미시컬"}
const COSTUMES: Array[String] = ["chef","navy","detective","hanbok","monster","pinkmonster","wizard","crown","princess","alienglasses","rudolph","candycane","snowberry","snowman","festivefir","nutcracker","midnightrabbit","matchgirl","storybookwolf","santa"]
const COSTUME_NAMES := {"chef":"요리사","navy":"선장","detective":"탐정","hanbok":"한복","monster":"몬스터","pinkmonster":"핑크 몬스터","wizard":"마법사","crown":"왕관","princess":"프린세스","alienglasses":"선글라스","rudolph":"루돌프","candycane":"캔디케인","snowberry":"스노우베리","snowman":"눈사람","festivefir":"축제 전나무","nutcracker":"호두까기","midnightrabbit":"미드나잇 래빗","matchgirl":"성냥팔이","storybookwolf":"동화 늑대","santa":"산타"}

static func parse_genotype(text: String) -> Dictionary:
	var s := text.replace(" ", "")
	assert(s.length() == 6, "기본 예제는 B/D/S 6글자")
	var genome := {}
	for i in 3: genome[LOCI[i]] = [s[i*2],s[i*2+1]]
	return genome

static func normalize(genome: Dictionary, sex := "F") -> Dictionary:
	var out := genome.duplicate(true)
	if not out.has("C"): out["C"] = ["C","C"]
	if not out.has("O"): out["O"] = ["o"] if sex == "M" else ["o","o"]
	if sex == "M": out["O"] = [out["O"][0]]
	elif out["O"].size() == 1: out["O"].append(out["O"][0])
	return out

static func genotype_string(genome: Dictionary) -> String:
	var out := ""
	for locus in LOCI:
		if not genome.has(locus): continue
		var pair: Array = genome[locus].duplicate()
		pair.sort_custom(func(a,b): return a == locus and b != locus)
		if locus == "O": out += " X" + "/X".join(pair) + ("Y" if pair.size() == 1 else "")
		elif locus == "C": out += " " + "/".join(pair)
		else: out += "".join(pair)
	return out

static func has_dominant(genome: Dictionary,locus: String) -> bool:
	return locus in genome[locus]

static func phenotype_id(genome: Dictionary) -> String:
	if genome.get("C",["C","C"]) == ["cs","cs"]: return "ragdoll" if has_dominant(genome,"S") else "siamese"
	var orange: Array = genome.get("O",["o"])
	if orange.size() == 2 and orange[0] != orange[1]: return "calico"
	if "O" in orange: return "cheese"
	if genome["S"] == ["S","S"]: return "white"
	var dense := has_dominant(genome,"D")
	var base := ("black" if dense else "blue") if has_dominant(genome,"B") else ("chocolate" if dense else "lilac")
	return base + "_bicolor" if has_dominant(genome,"S") else base

static func grade_of(genome: Dictionary) -> String:
	return PHENOTYPES[phenotype_id(genome)]["grade"]

static func cross(father: Dictionary,mother: Dictionary,rng: RandomNumberGenerator,sex := "") -> Dictionary:
	var child_sex := ("M" if rng.randf() < 0.5 else "F") if sex == "" else sex
	var f := normalize(father,"M")
	var m := normalize(mother,"F")
	var child := {}
	for locus in AUTOSOMAL: child[locus] = [f[locus][rng.randi_range(0,1)],m[locus][rng.randi_range(0,1)]]
	var ma: String = m["O"][rng.randi_range(0,1)]
	child["O"] = [ma] if child_sex == "M" else [f["O"][0],ma]
	return child

static func describe(genome: Dictionary,sex: String,costume := "") -> Dictionary:
	var g := normalize(genome,sex)
	var id := phenotype_id(g)
	var info: Dictionary = PHENOTYPES[id]
	return {"genome":g,"genotype":genotype_string(g),"sex":sex,"phenotype":id,"name":info["name"],"grade":info["grade"],"base":info["base"],"bicolor":info["bicolor"],"costume":costume}

static func breed(father: Dictionary,mother: Dictionary,rng: RandomNumberGenerator) -> Dictionary:
	var sex := "M" if rng.randf() < 0.5 else "F"
	return describe(cross(father,mother,rng,sex),sex)

static func offspring_distribution(father: Dictionary,mother: Dictionary) -> Dictionary:
	var dist := {}
	for id in PHENOTYPE_ORDER: dist[id] = 0.0
	_enumerate(normalize(father,"M"),normalize(mother,"F"),0,{},1.0,dist)
	return dist

static func _enumerate(f: Dictionary,m: Dictionary,index: int,g: Dictionary,p: float,dist: Dictionary) -> void:
	if index == AUTOSOMAL.size():
		for ma in m["O"]:
			g["O"] = [ma]
			dist[phenotype_id(g)] += p*0.25
			g["O"] = [f["O"][0],ma]
			dist[phenotype_id(g)] += p*0.25
		return
	var loc: String = AUTOSOMAL[index]
	for fa in f[loc]:
		for ma in m[loc]:
			g[loc] = [fa,ma]
			_enumerate(f,m,index+1,g,p*0.25,dist)

static func costume_chance(a: String,b: String) -> float:
	if a != b: return 0.0
	var row: Array = Params.bonus_row(GRADE_ORDER.find(a))
	return row[1]+row[2]+row[3]
