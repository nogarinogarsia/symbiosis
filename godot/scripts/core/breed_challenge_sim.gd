class_name BreedChallengeSim
extends RefCounted
## One normalized axis: right on desktop, up on mobile. Fixed 60 Hz simulation.
enum State { READY, PLAYING, PAUSED, SUCCESS, FAILED, CANCELLED }
const STEP := 1.0/60.0
const HOLD_ACCEL := 2.1
const RELEASE_ACCEL := 1.65
const MAX_BAR_SPEED := .68
const BAR_LENGTHS := [.24,.28,.32,.36,.40]
## 고양이(얼굴)는 2차 시스템: 입력(스로틀) → 가속도 → 속도 → 위치. 멈추지 않고 미끄러지듯 움직인다.
## [최고 속도, 가속도, 감쇠, 스로틀 바꾸는 간격 최소, 최대, 갑자기 반대로 꺾을 확률, 스로틀 변화 속도(초당), 고유 패턴 확률]
const PROFILES := [
	[.32,1.60,.6,.6,1.2,.22,3.2,.14],
	[.38,2.00,.55,.5,1.05,.28,4.0,.22],
	[.42,2.30,.5,.5,1.0,.30,4.4,.14],   # 레어: 대시만 쓰니 덜 자주
	[.51,2.90,.45,.4,.85,.36,5.4,.40],
	[.58,3.50,.4,.35,.7,.42,6.4,.46]]
## 등급별 기술: 희귀할수록 쓸 수 있는 기술이 많고, 한 번에 이어 쓰는 콤보도 길어진다
##   dash=그 방향으로 속도를 한 번에 줌, zigzag=좌우로 흔들기, feint=한쪽으로 밀다 확 꺾기, teleport=예고 후 순간이동
## 커먼·언커먼: 대시·순간이동 없음 (커먼은 기술 없음, 언커먼은 좌우 흔들기만) / 레어: 대시만 / 에픽·미시컬: 전부
const SKILLS := [[],["zigzag"],["dash"],["dash","zigzag","feint","teleport"],["dash","zigzag","feint","teleport"]]
const COMBO_MAX := [1,1,1,2,3]   # 레어는 대시를 한 번씩만
const DASH_SPEED := [.75,.85,.70,1.05,1.15]   # 레어 대시는 조금 느리게
const DASH_DRAG := 3.2
const TELEPORT_WARN := .4
const MAX_FACE_SPEED := .62
## 게이지: 안에 있으면 초당 FILL만큼 차고, 밖에 오래 있으면 초당 DRAIN만큼 빠진다
const FILL := .1296   # 성공률 약 +5%p: 차는 속도 ×1.08
const DRAIN := .0736   # 빠지는 속도 ×0.92
## 두 고양이 등급 차이가 EASY_GAP 이하(같은 등급·한 등급 차이)면 조금 쉽게: 더 빨리 차고 덜 빠진다
## 두 등급 이상 차이 나면 위 기본값 그대로
const EASY_GAP := 1
const EASY_FILL := .1372
const EASY_DRAIN := .0699
var state := State.READY
var bar := .5
var bar_velocity := 0.0
var face := .5
var face_velocity := 0.0
var progress := .35
var bar_length: float
var target_grade: int
var elapsed := 0.0
var ready_left := .8
var inside := true
var warning := 0.0
var rng: Rng
var _accumulator := 0.0
var _u := 0.0          # 현재 입력(-1..1): 가속도 방향·세기
var _u_goal := 0.0
var _next := 0.0       # 다음 입력 바꾸기까지
var _pattern := ""
var _pattern_left := 0.0
var _pattern_tick := 0.0
var _pattern_count := 0
var _last_pattern := -10.0
var _boost := 1.0
var _combo: Array = []     # 이어서 쓸 기술들
var _dash_left := 0.0
var teleport_to := -1.0     # 순간이동 예고 중이면 도착 위치 (화면에 표시)
var skill := ""             # 지금 쓰는 기술 (화면 효과용)
var _outside := 0.0
var fill_rate := FILL
var drain_rate := DRAIN

func _init(own_grade: int, other_grade: int, seed_value: String) -> void:
	bar_length = BAR_LENGTHS[clampi(own_grade,0,4)]
	target_grade = clampi(other_grade,0,4)
	if absi(clampi(own_grade,0,4)-target_grade) <= EASY_GAP:
		fill_rate = EASY_FILL
		drain_rate = EASY_DRAIN
	rng = Rng.new(seed_value)

func advance(delta: float, held: bool) -> void:
	if state not in [State.READY,State.PLAYING]: return
	_accumulator += clampf(delta,0,.1)
	while _accumulator+1e-9 >= STEP:
		_accumulator -= STEP
		_tick(held)
		if state not in [State.READY,State.PLAYING]:
			_accumulator = 0
			break

func pause() -> void:
	if state in [State.READY,State.PLAYING]:
		state = State.PAUSED
		_accumulator = 0

func resume() -> void:
	if state == State.PAUSED:
		ready_left = .8
		state = State.READY

func cancel() -> void:
	if state not in [State.SUCCESS,State.FAILED]: state = State.CANCELLED

func _tick(held: bool) -> void:
	if state == State.READY:
		ready_left -= STEP
		if ready_left <= 0: state = State.PLAYING
		return
	elapsed += STEP
	bar_velocity = clampf(bar_velocity+(HOLD_ACCEL if held else -RELEASE_ACCEL)*STEP,-MAX_BAR_SPEED,MAX_BAR_SPEED)
	bar += bar_velocity*STEP
	if bar < bar_length/2 or bar > 1-bar_length/2:
		bar = clampf(bar,bar_length/2,1-bar_length/2)
		bar_velocity = 0
	_move_face()
	inside = absf(face-bar)<=bar_length/2
	if inside:
		_outside = 0
		progress += fill_rate*STEP
	else:
		_outside += STEP
		if elapsed>.65 and _outside>.1: progress -= drain_rate*STEP
	progress = clampf(progress,0,1)
	if progress >= 1: state = State.SUCCESS
	elif progress <= 0 or elapsed >= 30: state = State.FAILED

func _choose_input() -> void:
	var p: Array = PROFILES[target_grade]
	_next = rng.range_f(p[3],p[4])
	# 기술·콤보 (시작 1.5초 뒤부터, 콤보 사이엔 쉬는 틈)
	var pool: Array = SKILLS[target_grade]
	if not pool.is_empty() and elapsed>1.5 and elapsed-_last_pattern>=2.2 and rng.chance(p[7]):
		_combo = []
		var length := 1 + rng.int_below(COMBO_MAX[target_grade])
		for i in length:
			var pick: String = rng.pick(pool)
			if not _combo.is_empty() and pick == _combo[-1] and pool.size()>1:
				pick = pool[(pool.find(pick)+1+rng.int_below(pool.size()-1))%pool.size()]
			_combo.append(pick)
		_start_pattern(_combo.pop_front())
		return
	var moving := signf(face_velocity) if absf(face_velocity)>.02 else 0.0
	var dir := 1.0 if rng.chance(.5) else -1.0
	# 가운데 쪽으로 조금 더 자주 가게 (벽에 붙어 있지 않게)
	if rng.chance(clampf(absf(face-.5)*1.6,0,.8)): dir = -signf(face-.5)
	if moving != 0 and rng.chance(p[5]): dir = -moving   # 갑자기 반대로 꺾기
	_u_goal = dir*rng.range_f(.45,1.0)

## 도망갈 방향: 대체로 초록 바에서 멀어지는 쪽, 벽이 가까우면 넓은 쪽
func _escape_dir() -> float:
	var away := signf(face-bar) if absf(face-bar)>.01 else (1.0 if rng.chance(.5) else -1.0)
	if (away>0 and face>.78) or (away<0 and face<.22): away = -away
	if rng.chance(.3): away = -signf(face-.5) if absf(face-.5)>.05 else -away
	return away

func _start_pattern(kind: String) -> void:
	_pattern = kind
	skill = kind
	_last_pattern = elapsed
	var toward_center := -signf(face-.5) if absf(face-.5)>.05 else (1.0 if rng.chance(.5) else -1.0)
	match kind:
		"zigzag":   # 짧게 좌우로 여러 번 흔들기
			_pattern_count = 3 + rng.int_below(3)
			_pattern_tick = rng.range_f(.28,.38)
			_pattern_left = _pattern_tick
			_u_goal = toward_center
		"feint":    # 한쪽으로 세게 밀다가 확 반대로
			_pattern_count = 1
			_pattern_left = rng.range_f(.35,.5)
			_u_goal = -toward_center if absf(face-.5)<.2 else toward_center
		"dash":     # 아주 짧은 예고 뒤 그 방향으로 속도를 한 번에
			warning = .12
			_pattern_count = 1
			_pattern_left = .32
			_u_goal = _escape_dir()
		"teleport": # 도착할 자리를 먼저 보여 주고 순간이동
			warning = TELEPORT_WARN
			var dir := _escape_dir()
			var dest := face + dir*rng.range_f(.25,.42)
			if dest<.08 or dest>.92: dest = face - dir*rng.range_f(.25,.42)
			teleport_to = clampf(dest,.08,.92)
			_pattern_left = .05

func _update_pattern() -> void:
	if _pattern == "": return
	if warning>0: return
	if _pattern == "dash" and _pattern_count>0:
		_pattern_count = 0
		face_velocity = signf(_u_goal)*DASH_SPEED[target_grade]
		_dash_left = _pattern_left
		_u = 0.0
	if _pattern == "teleport" and teleport_to >= 0:
		face = teleport_to
		teleport_to = -1.0
		face_velocity *= .3
	_pattern_left -= STEP
	if _pattern_left > 0: return
	match _pattern:
		"zigzag":
			_pattern_count -= 1
			if _pattern_count > 0:
				_u_goal = -signf(_u_goal)
				_u = _u_goal*.4
				_pattern_left = _pattern_tick
				return
		"feint":
			if _pattern_count > 0:
				_pattern_count = 0
				_u_goal = -signf(_u_goal)
				_pattern_left = .45
				_boost = 1.4
				return
	_boost = 1.0
	if not _combo.is_empty():
		_start_pattern(_combo.pop_front())   # 콤보: 다음 기술로 바로 이어짐
		return
	_pattern = ""
	skill = ""
	_next = rng.range_f(.3,.6)

func _move_face() -> void:
	var p: Array = PROFILES[target_grade]
	if warning>0:
		warning = maxf(0,warning-STEP)
		_u = move_toward(_u,0.0,p[6]*2*STEP)   # 예고 중엔 힘을 빼고 미끄러짐
	else:
		_update_pattern()
		if _pattern == "":
			_boost = 1.0
			_next -= STEP
			if _next <= 0: _choose_input()
		# 벽 가까이에서 벽 쪽으로 밀고 있으면 반대로 (튕겨 나오듯)
		if _dash_left<=0 and ((face<.14 and _u_goal<0) or (face>.86 and _u_goal>0)):
			_u_goal = -_u_goal*rng.range_f(.7,1.0) if absf(_u_goal)>.2 else -signf(face-.5)*.8
		if _dash_left<=0: _u = move_toward(_u,_u_goal,p[6]*_boost*STEP)
	var acceleration: float = _u*p[1]*_boost - p[2]*face_velocity
	var speed_cap := minf(MAX_FACE_SPEED,p[0]*(1.0+(_boost-1.0)*.6))
	if _dash_left>0:
		_dash_left -= STEP
		acceleration = -DASH_DRAG*face_velocity   # 대시: 한 번에 빨라졌다가 빠르게 감속
		speed_cap = DASH_SPEED[target_grade]
	face_velocity = clampf(face_velocity+acceleration*STEP,-speed_cap,speed_cap)
	face += face_velocity*STEP
	if face<.05 or face>.95:
		face = clampf(face,.05,.95)
		face_velocity *= -.35
		_u_goal = -signf(face-.5)*.8
