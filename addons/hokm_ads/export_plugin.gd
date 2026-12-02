@tool
extends EditorPlugin
var exporter: EditorExportPlugin
func _enter_tree() -> void:
	exporter = AndroidAdsExport.new()
	add_export_plugin(exporter)
func _exit_tree() -> void:
	remove_export_plugin(exporter)
	exporter = null

class AndroidAdsExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "HokmAds"
	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid
	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		if FileAccess.file_exists("res://addons/hokm_ads/HokmAds.aar"):
			return PackedStringArray(["res://addons/hokm_ads/HokmAds.aar"])
		return PackedStringArray()
	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		if FileAccess.file_exists("res://addons/hokm_ads/HokmAds.aar"):
			return PackedStringArray(["ir.tapsell.plus:tapsell-plus-sdk-android:2.3.3","androidx.annotation:annotation:1.9.1"])
		return PackedStringArray()
