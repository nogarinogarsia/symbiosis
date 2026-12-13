class_name GameAudio
extends Node
## User-provided Drive tracks. Only unlock after the first intentional input.
static var current: GameAudio
const DIR := "res://assets/audio/"
const MUSIC := ["bgm_christmas.wav"]   # 크리스마스 전시 버전 BGM
const EFFECTS := {"click":"click.mp3","close":"click2.mp3","select":"select.mp3","error":"select2.mp3","care":"meow.mp3","baby":"baby.mp3","feed":"meow.mp3","play":"meow.mp3","yarn":"meow.mp3","pet":"meow.mp3","clean":"click3.mp3","income":"coin.mp3","buy":"coin2.mp3","sell":"coin2.mp3","breed":"breed.mp3","meow2":"meow.mp3","door":"wood.mp3","birth":"baby.mp3","level":"level.mp3","discover":"magic.mp3","vote":"click3.mp3","harvest":"click2.mp3","store":"click3.mp3","sit":"click2.mp3","stand":"click2.mp3","follow":"meow.mp3","arrive":"select2.mp3","book":"select.mp3","save":"select2.mp3"}
var enabled := false
var hidden := false
var unlocked := false
var volumes := Preferences.DEFAULT_AUDIO.duplicate()
var music_running := false
var world: WorldView
var music: AudioStreamPlayer
var steps: AudioStreamPlayer
var players: Array[AudioStreamPlayer] = []
var cache := {}
var music_index := 0
var music_duck := 1.0
var duck_tween: Tween
var last_position := Vector3.ZERO
var has_position := false
var last_effect := {}
var wood_areas: Array[Vector2] = []
var scanned_wood := false

func _ready() -> void:
	current = self
	music = AudioStreamPlayer.new(); add_child(music)
	music.finished.connect(func(): music_index = (music_index+1)%MUSIC.size(); _start_music())
	steps = AudioStreamPlayer.new(); add_child(steps)
	for i in 12:
		var player := AudioStreamPlayer.new(); add_child(player); players.append(player)
	get_tree().node_added.connect(_wire_button)

func _wire_button(node: Node) -> void:
	if node is BaseButton and not node.get_meta("audio_wired",false):
		node.set_meta("audio_wired",true)
		node.pressed.connect(func(): play("click"))

func _input(event: InputEvent) -> void:
	if not unlocked and ((event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey) and event.pressed):
		unlocked = true
		set_enabled(true)

func _stream(file: String) -> AudioStream:
	if not cache.has(file): cache[file] = load(DIR+file)
	return cache[file]

func _start_music() -> void:
	music_running = enabled and not hidden and volumes["music"]>0
	if not music_running: return
	music.stream = _stream(MUSIC[music_index])
	music.volume_db = linear_to_db(volumes["music"]*.45*music_duck)
	music.play()

func set_volumes(value) -> void:
	volumes = Preferences.audio_preferences(value)
	if not music: return
	music.volume_db = linear_to_db(maxf(.00001,volumes["music"]*.45*music_duck))
	music.stream_paused = hidden or not enabled or volumes["music"]<=0
	steps.volume_db = linear_to_db(maxf(.00001,volumes["effects"]*_step_gain()))
	if volumes["effects"]<=0:
		steps.stop()
		for player in players: player.stop()
	else:
		for player in players:
			if player.playing: player.volume_db = linear_to_db(volumes["effects"]*player.get_meta("gain",.55))
	if enabled and not hidden and volumes["music"]>0 and not music.playing: _start_music()

func set_enabled(on: bool) -> bool:
	enabled = on
	unlocked = true
	if not on:
		music.stream_paused = true; music_running = false; steps.stop()
		for player in players: player.stop()
	else:
		music.stream_paused = hidden or volumes["music"]<=0
		if not music.playing: _start_music()
	return enabled

func visibility(is_hidden: bool) -> void:
	hidden = is_hidden
	if music: music.stream_paused = hidden or not enabled or volumes["music"]<=0
	if hidden:
		if steps: steps.stop()
		for player in players: player.stop()
	elif enabled and volumes["music"]>0 and not music.playing: _start_music()

func play(effect := "care") -> void:
	if not enabled or hidden or volumes["effects"]<=0: return
	var now := Time.get_ticks_msec()
	if now-int(last_effect.get(effect,-10000))<(65 if effect == "click" else 150): return
	last_effect[effect] = now
	var file: String = EFFECTS.get(effect,"click.mp3")
	for player in players:
		if player.playing: continue
		player.stream = _stream(file)
		var gain := .35 if effect in ["click","harvest","store","sit","stand"] else .55
		player.set_meta("gain",gain)
		player.volume_db = linear_to_db(volumes["effects"]*gain)
		player.play()
		return

func _process(_dt: float) -> void:
	if not world or not world.player: return
	var at := world.player.position
	# 집사가 실제로 움직이면 걸음 소리 (튜토리얼 연출 중 자동으로 걸을 때 포함). 교배 중(연출·미니게임)엔 없음
	var moving := has_position and Vector2(at.x-last_position.x,at.z-last_position.z).length()>.001 and not world.suspended and music_duck >= 1.0 and not world.activities.seated
	last_position = at; has_position = true
	if not moving or not enabled or hidden or volumes["effects"]<=0:
		steps.stop(); return
	if not scanned_wood:
		for object in world.prop_objects:
			if object.get_meta("prop",{}).get("asset","") == "stone_wood_steps": wood_areas.append(Vector2(object.position.x,object.position.z))
		scanned_wood = true
	var wooden := wood_areas.any(func(point): return point.distance_squared_to(Vector2(at.x,at.z))<3.0)
	var file := "se_walk_snow.mp3" if Params.MAP_THEME == "christmas" else "wood.mp3" if wooden or at.y-world.T(at.x,at.z)>.15 else "walk.mp3"
	if steps.get_meta("file","") != file:
		steps.stream = _stream(file).duplicate()
		steps.stream.loop = true
		steps.set_meta("file",file)
	if not steps.playing:
		steps.volume_db = linear_to_db(volumes["effects"]*_step_gain())
		steps.play()

## 눈 밟는 소리 파일은 원래 소리가 작아서(평균 크기 절반 정도) 더 크게 틂
func _step_gain() -> float:
	return .7 if str(steps.get_meta("file","")) == "se_walk_snow.mp3" else .24

func duck_for_breeding(active: bool) -> void:
	if active and steps: steps.stop()
	music_duck = .03 if active else 1.0   # 교배 연출 중엔 배경음악이 거의 안 들리게
	if not music: return
	if duck_tween and duck_tween.is_valid(): duck_tween.kill()
	duck_tween = create_tween()
	duck_tween.tween_property(music,"volume_db",linear_to_db(maxf(.00001,volumes["music"]*.45*music_duck)),.25 if active else .7)
