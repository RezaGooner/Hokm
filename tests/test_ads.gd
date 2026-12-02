extends SceneTree
const Ads = preload("res://core/ads_controller.gd")
func _initialize() -> void:
	var failures := 0
	for pair in [["idle",0],["loading",0],["showing",0],["rewarded",1],["unavailable",1],["closed_early",-1]]:
		if Ads.outcome(pair[0]) != pair[1]:
			failures += 1
	for state in ["idle","loading","showing","closed","unavailable"]:
		if Ads.interstitial_done(state) != (state in ["closed","unavailable"]):
			failures += 1
	print("Hokm ads policy test failures: ",failures)
	quit(0 if failures == 0 else 1)
