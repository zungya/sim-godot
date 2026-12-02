## Main-thread presentation boundary; never used by simulation, codecs or analysis workers.
class_name UiText extends RefCounted

static func t(id: String, context := "") -> String:
	assert(OS.get_thread_caller_id() == OS.get_main_thread_id())
	return TranslationServer.translate(id, context)

static func render(value: Variant) -> String:
	if not value is Dictionary: return core(str(value))
	if value.has("english"): return core(value.english)
	if value.has("join"): return value.separator.join(PackedStringArray(value.join.map(render)))
	var args: Array = value.args.map(func(arg: Variant) -> Variant: return render(arg) if arg is Dictionary else arg)
	return core(value.id) if args.is_empty() else t(value.id) % args

## Shared English diagnostics stay English in core. Only a recognized template is translated.
static func core(value: String) -> String:
	assert(OS.get_thread_caller_id() == OS.get_main_thread_id())
	if TranslationServer.get_locale().begins_with("en"): return value
	var translated := t(value)
	if translated != value: return translated
	_prepare_patterns()
	for pattern: Dictionary in _patterns:
		var matched: RegExMatch = pattern.regex.search(value)
		if matched == null: continue
		if pattern.prefix: return t(pattern.id) + matched.get_string(1)
		var args: Array = []
		for index in range(1, matched.get_group_count() + 1): args.append(matched.get_string(index))
		return pattern.marker.sub(t(pattern.id), "%s", true) % args
	return value

static var _patterns: Array = []
static var _patterns_ready := false

static func _quote(value: String) -> String:
	var result := ""
	for ch in value:
		result += ("\\" if ch in "\\.^$|?*+()[]{}" else "") + ch
	return result

static func _prepare_patterns() -> void:
	if _patterns_ready: return
	_patterns_ready = true
	var translation: Translation = load("res://editor/i18n/zh_CN.po")
	var marker := RegEx.create_from_string("%[-+0-9.]*[sdfi]")
	for id in translation.get_message_list():
		var matches := marker.search_all(id)
		var prefix := matches.is_empty() and id.ends_with(": ")
		if matches.is_empty() and not prefix: continue
		var expression := "^"
		var position := 0
		for found: RegExMatch in matches:
			expression += _quote(id.substr(position, found.get_start() - position)) + "([\\s\\S]*?)"
			position = found.get_end()
		expression += _quote(id.substr(position)) + ("([\\s\\S]+)" if prefix else "") + "$"
		_patterns.append({"id": id, "regex": RegEx.create_from_string(expression), "marker": marker, "prefix": prefix, "specificity": id.length() - matches.size() * 2})
	_patterns.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.specificity > b.specificity)
