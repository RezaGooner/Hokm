extends Node
signal gate_finished(allowed: bool, result: String)
signal interstitial_finished(result: String)
var interstitial_pending: bool = false
var interstitial_started: bool = false
var interstitial_elapsed: float = 0.0
var bridge: Object
var pending: bool = false
var started: bool = false
var elapsed: float = 0.0
var reward_wait: float = 0.0
var banner_wanted: bool = false

func _ready() -> void:
	if Engine.has_singleton("HokmAds"):
		bridge = Engine.get_singleton("HokmAds")
		bridge.initializeAds()

func available() -> bool:
	return bridge != null and bridge.configured()

func set_banner(wanted: bool) -> void:
	if wanted == banner_wanted:
		return
	banner_wanted = wanted
	if available():
		bridge.setBanner(wanted)

func banner_height() -> int:
	return int(bridge.bannerHeight()) if banner_wanted and available() else 0

static func outcome(state: String) -> int:
	# 0 wait, 1 proceed, -1 early close: retry only by explicit user action.
	if state in ["rewarded","unavailable"]:
		return 1
	if state == "closed_early":
		return -1
	return 0

func begin_gate() -> void:
	if pending:
		return
	pending = true
	started = false
	elapsed = 0.0
	reward_wait = 0.0
	if not available():
		_finish(true,"unavailable")

func _process(delta: float) -> void:
	_tick_interstitial(delta)
	if not pending:
		return
	elapsed += delta
	if not started:
		var state: String = bridge.initState()
		if state == "ready":
			started = true
			reward_wait = 0.0
			bridge.requestReward()
		elif state == "unavailable" or elapsed > 15.0:
			_finish(true,"unavailable")
		return
	reward_wait += delta
	# Allow the Android UI thread to switch the status from a previous attempt.
	if reward_wait < 0.35:
		return
	var state: String = bridge.rewardState()
	var decision := outcome(state)
	if decision != 0:
		_finish(decision > 0,state)
	elif reward_wait > 145.0:
		_finish(true,"unavailable")

func _finish(allowed: bool, result: String) -> void:
	pending = false
	started = false
	gate_finished.emit(allowed,result)

func begin_interstitial() -> void:
	if interstitial_pending:
		return
	if not available():
		interstitial_finished.emit("unavailable")
		return
	interstitial_pending = true
	interstitial_started = false
	interstitial_elapsed = 0.0

static func interstitial_done(state: String) -> bool:
	return state in ["closed","unavailable"]

func _tick_interstitial(delta: float) -> void:
	if not interstitial_pending:
		return
	interstitial_elapsed += delta
	if not interstitial_started:
		var state: String = bridge.initState()
		if state == "ready" and not pending:
			interstitial_started = true
			interstitial_elapsed = 0.0
			bridge.showInterstitial()
		elif state == "unavailable" or interstitial_elapsed > 15.0:
			_finish_interstitial("unavailable")
		return
	var state: String = bridge.interstitialState()
	if interstitial_done(state):
		_finish_interstitial(state)
	elif interstitial_elapsed > 145.0:
		bridge.cancelInterstitialRequest()
		_finish_interstitial("unavailable")

func cancel_interstitial() -> void:
	if interstitial_pending:
		if available():
			bridge.cancelInterstitialRequest()
		_finish_interstitial("unavailable")

func _finish_interstitial(result: String) -> void:
	interstitial_pending = false
	interstitial_started = false
	interstitial_finished.emit(result)
