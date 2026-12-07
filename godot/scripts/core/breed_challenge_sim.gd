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
	[.32,1.60,.6,.6,1.2,.22,3.2,0.0],
	[.38,2.00,.55,.5,1.05,.28,4.0,0.0],
	[.42,2.30,.5,.5,1.0,.30,4.4,.34],
	[.51,2.90,.45,.4,.85,.36,5.4,.40],
	[.58,3.50,.4,.35,.7,.42,6.4,.46]]
## 등급별 고유 패턴: 레어=지그재그, 에픽=페인트(한쪽으로 밀다 확 꺾기), 미시컬=예고 후 돌진(+앞의 패턴도 섞음)
const PATTERNS := [[],[],["zigzag"],["zigzag","feint"],["zigzag","feint","dash"]]
const MAX_FACE_SPEED := .62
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
var _outside := 0.0

func _init(own_grade: int, other_grade: int, seed_value: String) -> void:
	bar_length = BAR_LENGTHS[clampi(own_grade,0,4)]
	target_grade = clampi(other_grade,0,4)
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
		progress += .12*STEP
	else:
		_outside += STEP
		if elapsed>.65 and _outside>.1: progress -= .08*STEP
	progress = clampf(progress,0,1)
	if progress >= 1: state = State.SUCCESS
	elif progress <= 0 or elapsed >= 30: state = State.FAILED

func _choose_input() -> void:
	var p: Array = PROFILES[target_grade]
	_next = rng.range_f(p[3],p[4])
	# 고유 패턴 (시작 1.5초 뒤부터, 패턴 사이엔 쉬는 틈)
	var kinds: Array = PATTERNS[target_grade]
	if not kinds.is_empty() and elapsed>1.5 and elapsed-_last_pattern>=2.2 and rng.chance(p[7]):
		_start_pattern(rng.pick(kinds))
		return
	var moving := signf(face_velocity) if absf(face_velocity)>.02 else 0.0
	var dir := 1.0 if rng.chance(.5) else -1.0
	# 가운데 쪽으로 조금 더 자주 가게 (벽에 붙어 있지 않게)
	if rng.chance(clampf(absf(face-.5)*1.6,0,.8)): dir = -signf(face-.5)
	if moving != 0 and rng.chance(p[5]): dir = -moving   # 갑자기 반대로 꺾기
	_u_goal = dir*rng.range_f(.45,1.0)

func _start_pattern(kind: String) -> void:
	_pattern = kind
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
		"dash":     # 노란 고리로 예고 → 멈칫하며 미끄러지다가 반대편으로 돌진
			warning = .22
			_pattern_count = 1
			_pattern_left = .55
			_u_goal = toward_center

func _update_pattern() -> void:
	if _pattern == "": return
	if _pattern == "dash" and warning>0: return
	_pattern_left -= STEP
	if _pattern == "dash": _boost = 1.8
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
	_pattern = ""
	_boost = 1.0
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
		if (face<.14 and _u_goal<0) or (face>.86 and _u_goal>0):
			_u_goal = -_u_goal*rng.range_f(.7,1.0) if absf(_u_goal)>.2 else -signf(face-.5)*.8
		_u = move_toward(_u,_u_goal,p[6]*_boost*STEP)
	var acceleration: float = _u*p[1]*_boost - p[2]*face_velocity
	var speed_cap := minf(MAX_FACE_SPEED,p[0]*(1.0+(_boost-1.0)*.6))
	face_velocity = clampf(face_velocity+acceleration*STEP,-speed_cap,speed_cap)
	face += face_velocity*STEP
	if face<.05 or face>.95:
		face = clampf(face,.05,.95)
		face_velocity *= -.35
		_u_goal = -signf(face-.5)*.8
