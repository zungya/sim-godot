extends VerifySuite

func _init() -> void:
	var ordinary := {"中文😀": ["quoted \"text\" and \\path", 1, 1e15, true]}
	check(StrictJson.stringify(ordinary) == JSON.stringify(ordinary, "", false, true), "Ordinary JSON keeps native bytes without control repair")
	var controls := JsonControlFixture.text(true)
	var encoded := StrictJson.stringify({controls: [controls, "\\v", "\\\\v"]})
	var decoded := StrictJson.parse(encoded)
	check(decoded.ok and decoded.value.keys() == [controls] and decoded.value[controls] == [controls, "\\v", "\\\\v"], "Every control, literal backslash-v, Unicode and dictionary keys use standard reversible escapes")
	check(encoded.contains("\\u0001") and encoded.contains("\\u000b") and encoded.contains("\\u001f") and encoded.contains("\\b") and encoded.contains("\\f") and encoded.contains("\\n") and encoded.contains("\\r") and encoded.contains("\\t"), "Control escaping uses short standard escapes and lowercase unicode escapes")
	var chinese := RegEx.create_from_string("[一-鿿]")
	for source in ["null", "true", "false", "0", "-0", "42", "-42", "1.25", "2e3", "-1E-2", "[]", "{}", "[1, true, null]", "\"中文😀\"", "\"\\uD83D\\uDE00\"", "\"\\\"\\\\\\/\\b\\f\\n\\r\\t\""]:
		check(StrictJson.parse(source).ok, "Accept standard JSON: " + source)
	for source in ["", "// comment\n1", "/* comment */1", "[1,]", "{\"a\":1,}", "{\"a\":1,\"a\":2}", "{\"a\":1,\"\\u0061\":2}", "NaN", "Infinity", "-Infinity", "01", "-01", "+1", "1.", ".1", "1e", "1e+", "1e999", "'text'", "\"raw\nline\"", "\"\u0001\"", "\"\\x20\"", "\"\\uXYZ0\"", "\"\\uD800\"", "\"\\uDC00\"", "\"\\uD800\\u0041\"", "[", "{", "\"unfinished", "true false", "{} trailing", "9223372036854775808", "-9223372036854775809"]:
		var result := StrictJson.parse(source)
		check(not result.ok and not result.message.is_empty() and chinese.search(result.message) == null, "Reject invalid JSON with fixed English diagnostic: " + source)
	check(StrictJson.parse("[".repeat(64) + "0" + "]".repeat(64)).ok, "64 levels are accepted")
	check(not StrictJson.parse("[".repeat(65) + "0" + "]".repeat(65)).ok, "65 levels are rejected")
	for source in ["0", "4294967295", "9223372036854775807", "-9223372036854775808"]:
		var result := StrictJson.parse(source)
		check(result.ok and typeof(result.value) == TYPE_INT and result.value == source.to_int(), "Integers preserve int64 value: " + source)
	for source in ["1.0", "1e0"]:
		check(typeof(StrictJson.parse(source).value) == TYPE_FLOAT, "Decimal and exponent numbers are float")
	var nested := StrictJson.parse("{\n\t\"properties\": {\n\t\t\"metadata\": {\n\t\t\t\"wall_preset\": {\n\t\t\t\t\"opacity\":\n\t\t\t\t0.5\n\t\t\t}\n\t\t},\n\t\t\"cells\": [\n\t\t\t[1,\n\t\t\t2]\n\t\t]\n\t}\n}")
	check(nested.ok and nested.lines["properties"] == 2, "Parent property line recorded")
	check(nested.lines["properties.metadata.wall_preset.opacity"] == 5, "Nested field uses its key line")
	check(nested.lines["properties.cells[0]"] == 10 and nested.lines["properties.cells[0][1]"] == 11, "Array element paths have independent lines")
	var error := StrictJson.parse("{\n\t\"a\": 1,\n\t\"a\": 2\n}")
	check(not error.ok and error.line == 3, "Duplicate key points to duplicate line")
	finish("Strict JSON")
