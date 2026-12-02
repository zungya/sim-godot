## Language is chosen once before constructing the interface; edits take effect after restart.
class_name EditorLocale extends RefCounted

static var current := "en"

static func initialize(settings: LocalSettings) -> void:
	current = settings.value(&"interface", &"language")
	TranslationServer.set_locale(current)
