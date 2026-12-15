class_name HangulImeFix
extends Node
## Windows 설치판(EXE)에서 한글을 입력하면 앞 글자가 사라지는 문제 보정.
## 엔진은 앞 글자가 확정되는 순간 바로 다음 글자 조합이 시작되면 확정된 글자 입력을 버린다
## ("가나" → "나"). 조합 중인 글자가 어떻게 바뀌는지 지켜보다가, 확정됐어야 할 글자가
## 그 프레임에 입력칸에 들어오지 않았으면 대신 넣어 준다. 글자가 정상적으로 들어오면 아무것도 하지 않음.

const L := "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"
const V := "ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ"
const T := ["", "ㄱ", "ㄲ", "ㄳ", "ㄴ", "ㄵ", "ㄶ", "ㄷ", "ㄹ", "ㄺ", "ㄻ", "ㄼ", "ㄽ", "ㄾ", "ㄿ", "ㅀ", "ㅁ", "ㅂ", "ㅄ", "ㅅ", "ㅆ", "ㅇ", "ㅈ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ"]
const SPLIT := {"ㅘ":"ㅗㅏ","ㅙ":"ㅗㅐ","ㅚ":"ㅗㅣ","ㅝ":"ㅜㅓ","ㅞ":"ㅜㅔ","ㅟ":"ㅜㅣ","ㅢ":"ㅡㅣ",
	"ㄳ":"ㄱㅅ","ㄵ":"ㄴㅈ","ㄶ":"ㄴㅎ","ㄺ":"ㄹㄱ","ㄻ":"ㄹㅁ","ㄼ":"ㄹㅂ","ㄽ":"ㄹㅅ","ㄾ":"ㄹㅌ","ㄿ":"ㄹㅍ","ㅀ":"ㄹㅎ","ㅄ":"ㅂㅅ"}

var edit: LineEdit
var comp := ""            # 지금 조합 중인 글자
var pending: Array = []   # 이번 프레임에 확정됐어야 할 글자들
var waiting_empty := ""   # 조합이 끝난(빈) 직후 — 바로 새 조합이 시작되면 확정으로 봄
var text_before := ""
var checking := false


static func attach(line: LineEdit) -> LineEdit:
	if OS.has_feature("web"): return line   # 웹은 브라우저가 입력을 처리함
	var fix := HangulImeFix.new()
	fix.edit = line
	line.add_child(fix)
	return line


func _notification(what: int) -> void:
	if what != NOTIFICATION_OS_IME_UPDATE or edit == null or not edit.has_focus(): return
	on_composition(DisplayServer.ime_get_text())


func on_composition(cur: String) -> void:
	var prev := comp
	comp = cur
	if prev == cur: return
	if not checking:
		checking = true
		text_before = edit.text
		_check.call_deferred()
	if prev == "":
		# 조합이 끝나자마자 새 조합이 시작 = 앞 글자 확정
		if waiting_empty != "" and cur != "":
			_expect(waiting_empty, cur)
			waiting_empty = ""
		return
	if not _hangul(prev) or not _hangul(cur): return
	if cur == "":
		waiting_empty = prev
		return
	var a := _jamo(prev)
	var b := _jamo(cur)
	if a.begins_with(b) or b.begins_with(a): return   # 같은 글자를 짓거나 지우는 중
	_expect(prev, cur)


func _expect(prev: String, cur: String) -> void:
	pending.append(_without_moved(prev, cur))


func _check() -> void:
	checking = false
	# 조합 글자가 지워진 게 아니라 끝난 것 (낱자 하나는 지우기일 수 있어 제외)
	if waiting_empty != "" and comp == "" and _syllable(waiting_empty):
		pending.append(waiting_empty)
	waiting_empty = ""
	var add := "".join(PackedStringArray(pending))
	pending.clear()
	if add == "" or not is_instance_valid(edit): return
	if edit.text != text_before: return   # 정상적으로 들어왔음
	edit.insert_text_at_caret(add)
	edit.text_changed.emit(edit.text)


## 앞 글자 받침이 다음 글자 첫소리로 넘어간 경우 그 받침을 뺀 글자 (간 + ㅏ → 가 / 나)
func _without_moved(prev: String, cur: String) -> String:
	if not _syllable(prev) or not _syllable(cur): return prev
	var p := prev.unicode_at(0) - 0xAC00
	var t := p % 28
	if t == 0: return prev
	var first := L[(cur.unicode_at(0) - 0xAC00) / 588]
	var fin: String = T[t]
	var keep := ""
	if fin == first: keep = ""
	elif SPLIT.has(fin) and SPLIT[fin][1] == first: keep = SPLIT[fin][0]
	else: return prev
	return String.chr(0xAC00 + p - t + T.find(keep))


func _jamo(s: String) -> String:
	var out := ""
	for i in s.length():
		var c := s.unicode_at(i)
		if c >= 0xAC00 and c <= 0xD7A3:
			var n := c - 0xAC00
			out += L[n / 588] + _split(V[(n % 588) / 28]) + _split(T[n % 28])
		else:
			out += _split(String.chr(c))
	return out


func _split(j: String) -> String:
	return SPLIT.get(j, j)


func _syllable(s: String) -> bool:
	return s.length() == 1 and s.unicode_at(0) >= 0xAC00 and s.unicode_at(0) <= 0xD7A3


func _hangul(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if not ((c >= 0xAC00 and c <= 0xD7A3) or (c >= 0x3131 and c <= 0x318E)): return false
	return true
