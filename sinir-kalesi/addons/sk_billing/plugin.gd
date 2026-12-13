@tool
extends EditorPlugin
## Puts the billing bridge AAR and the Play Billing library into Android exports.

var _export: EditorExportPlugin


func _enter_tree() -> void:
	_export = SKBillingExport.new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null


class SKBillingExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "SKBilling"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["res://addons/sk_billing/bin/SKBilling.aar"])

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["com.android.billingclient:billing:8.0.0"])
