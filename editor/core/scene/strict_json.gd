class_name StrictJson extends RefCounted

static var _raw_controls := RegEx.create_from_string("[\\x00-\\x1f]")

class StrictJsonResult extends RefCounted:
	var ok := false
	var value: Variant
	var message := ""
	var line := 1
	var lines: Dictionary = {}

static func parse(source: String) -> StrictJsonResult:
	return Reader.new(source).read()

## Keep Godot's numeric formatting/order; repair its non-standard string escapes.
static func stringify(value: Variant, indent := "") -> String:
	var raw := JSON.stringify(value, indent, false, true)
	# Scan in native code; ordinary output needs no GDScript character-by-character copy.
	if not raw.contains("\\v") and _raw_controls.search(raw) == null: return raw
	var result := PackedStringArray()
	var quoted := false
	var index := 0
	while index < raw.length():
		var token := raw.substr(index, 1)
		if quoted and token == "\\":
			var next := raw.substr(index + 1, 1)
			result.append("\\u000b" if next == "v" else token + next)
			index += 2
			continue
		if token == "\"": quoted = not quoted
		if quoted and raw.unicode_at(index) < 32:
			result.append("\\u%04x" % raw.unicode_at(index))
		else: result.append(token)
		index += 1
	return "".join(result)

class Reader extends RefCounted:
	var source: String
	var pos := 0
	var line := 1
	var result := StrictJsonResult.new()

	func _init(text: String) -> void:
		source = text

	func read() -> StrictJsonResult:
		result.value = _value("", 0)
		_space()
		if result.message.is_empty() and pos != source.length():
			_error("Unexpected content after the JSON value")
		result.ok = result.message.is_empty()
		if not result.ok:
			result.value = null
		return result

	func _peek() -> String:
		return source.substr(pos, 1)

	func _space() -> void:
		while pos < source.length() and _peek() in [" ", "\t", "\r", "\n"]:
			if _peek() == "\n": line += 1
			pos += 1

	func _error(message: String) -> void:
		if result.message.is_empty():
			result.message = message
			result.line = line

	func _value(path: String, depth: int) -> Variant:
		_space()
		if not result.lines.has(path): result.lines[path] = line
		var token := _peek()
		if token in ["{", "["]:
			if depth == 64:
				_error("JSON nesting must not exceed 64 levels")
				return null
			return _object(path, depth + 1) if token == "{" else _array(path, depth + 1)
		if token == "\"": return _string()
		if token == "-" or (not token.is_empty() and token >= "0" and token <= "9"):
			return _number()
		for literal in ["true", "false", "null"]:
			if source.substr(pos, literal.length()) == literal:
				pos += literal.length()
				return {"true": true, "false": false, "null": null}[literal]
		_error("Expected a JSON value")
		return null

	func _object(path: String, depth: int) -> Dictionary:
		var value := {}
		pos += 1
		_space()
		if _peek() == "}":
			pos += 1
			return value
		while result.message.is_empty():
			if _peek() != "\"":
				_error("Object keys must use double quotes")
				break
			var key_line := line
			var key := _string()
			if not result.message.is_empty(): break
			if value.has(key):
				_error("Duplicate object key: " + key)
				break
			_space()
			if _peek() != ":":
				_error("Expected a colon after the object key")
				break
			pos += 1
			var child := key if path.is_empty() else path + "." + key
			result.lines[child] = key_line
			value[key] = _value(child, depth)
			_space()
			if _peek() == "}":
				pos += 1
				break
			if _peek() != ",":
				_error("Expected a comma or closing brace")
				break
			pos += 1
			_space()
		return value

	func _array(path: String, depth: int) -> Array:
		var value: Array = []
		pos += 1
		_space()
		if _peek() == "]":
			pos += 1
			return value
		while result.message.is_empty():
			value.append(_value(path + "[%d]" % value.size(), depth))
			_space()
			if _peek() == "]":
				pos += 1
				break
			if _peek() != ",":
				_error("Expected a comma or closing bracket")
				break
			pos += 1
		return value

	func _hex4() -> int:
		var digits := source.substr(pos, 4)
		if digits.length() != 4:
			_error("Incomplete Unicode escape")
			return 0
		for digit in digits:
			if not digit in "0123456789abcdefABCDEF":
				_error("Invalid Unicode escape")
				return 0
		pos += 4
		return digits.hex_to_int()

	func _string() -> String:
		var start := pos
		pos += 1
		while pos < source.length():
			var token := _peek()
			if token == "\"":
				pos += 1
				return JSON.parse_string(source.substr(start, pos - start))
			if source.unicode_at(pos) < 32:
				_error("Strings must not contain unescaped control characters")
				return ""
			pos += 1
			if token != "\\": continue
			var escape := _peek()
			pos += 1
			if escape == "u":
				var code := _hex4()
				if code >= 0xd800 and code <= 0xdbff:
					if source.substr(pos, 2) != "\\u":
						_error("A Unicode high surrogate must be followed by a low surrogate")
						return ""
					pos += 2
					var low := _hex4()
					if low < 0xdc00 or low > 0xdfff: _error("Invalid Unicode low surrogate")
				elif code >= 0xdc00 and code <= 0xdfff:
					_error("A Unicode low surrogate requires a preceding high surrogate")
			elif not escape in ["\"", "\\", "/", "b", "f", "n", "r", "t"]:
				_error("Invalid string escape")
			if not result.message.is_empty(): return ""
		_error("Missing closing double quote in string")
		return ""

	func _number() -> Variant:
		var start := pos
		if _peek() == "-": pos += 1
		if not _digit():
			_error("Invalid JSON number")
			return null
		if _peek() == "0": pos += 1
		else:
			while _digit(): pos += 1
		if _peek() == ".":
			pos += 1
			if not _digit(): _error("Expected a digit after the decimal point")
			while _digit(): pos += 1
		if _peek() in ["e", "E"]:
			pos += 1
			if _peek() in ["+", "-"]: pos += 1
			if not _digit(): _error("Expected a digit in the exponent")
			while _digit(): pos += 1
		var digits := source.substr(start, pos - start)
		if not digits.contains(".") and not digits.to_lower().contains("e"):
			var magnitude := digits.trim_prefix("-")
			var limit := "9223372036854775808" if digits.begins_with("-") else "9223372036854775807"
			if magnitude.length() > limit.length() or (magnitude.length() == limit.length() and magnitude > limit):
				_error("Integer is outside the signed 64-bit range")
				return null
			return digits.to_int()
		var value := digits.to_float()
		if not is_finite(value): _error("JSON numbers must be finite")
		return value

	func _digit() -> bool:
		return pos < source.length() and _peek() >= "0" and _peek() <= "9"
