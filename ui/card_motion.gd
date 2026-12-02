extends RefCounted

static func glide(t: float) -> float:
	var x := clampf(t,0.0,1.0)
	return x*x*x*(x*(x*6.0-15.0)+10.0)

static func arc(start: Vector2, finish: Vector2, t: float, lift: float) -> Vector2:
	var s := glide(t)
	return start.lerp(finish,s)+Vector2(0,-sin(PI*s)*lift)

static func play_duration(speed: int) -> float:
	return float([0.60,0.46,0.32][clampi(speed,0,2)])

static func collect_duration(speed: int) -> float:
	return float([1.95,1.65,1.15][clampi(speed,0,2)])

const LAN_COLLECTION = 1.95
const LAN_HOLD = 2.15

const ACE_STEP: float = 0.22
const ACE_PAUSE: float = 0.95

static func ace_duration(count: int) -> float:
	return count*ACE_STEP+ACE_PAUSE
