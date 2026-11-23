## Headless entry point. Does not execute or load user scripts.
extends SceneTree

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var options := {}
	var projects := false
	var index := 0
	while index < args.size():
		var key: String = args[index]
		if key == "--projects":
			if projects:
				_fail("重复参数 --projects")
				return
			projects = true
		elif key in ["--family", "--tier", "--split", "--seed-start", "--seed-end", "--count", "--output", "--variant"]:
			if key in options or index + 1 >= args.size():
				_fail("缺少值或重复参数：" + key)
				return
			index += 1
			options[key] = args[index]
		else:
			_fail("未知参数：" + key)
			return
		index += 1
	for key in ["--family", "--tier", "--split", "--output"]:
		if key not in options:
			_fail("缺少参数：" + key)
			return
	if options["--split"] not in RedblueGenerator.SPLITS:
		_fail(RedblueGenerator.SPLIT_ERROR)
		return
	for key in ["--seed-start", "--seed-end", "--count"]:
		if key in options and not options[key].is_valid_int():
			_fail(key + " 必须为整数")
			return
	if "--seed-end" in options and "--count" in options:
		_fail("seed-end 与 count 不能同时指定")
		return
	var split: String = options["--split"]
	var range_spec: Dictionary = RedblueGenerator.SPLITS[split]
	var first: int = options["--seed-start"].to_int() if "--seed-start" in options else range_spec.first
	var count: int = options["--count"].to_int() if "--count" in options else range_spec.count
	if "--seed-end" in options: count = options["--seed-end"].to_int() - first
	var result := RedblueGenerator.generate(options["--family"], options["--tier"], split, first, count, options["--output"], projects, options.get("--variant", "patrol"))
	if not result.ok:
		_fail(result.error)
		return
	print(StrictJson.stringify({"type": "generated", "manifest": options["--output"].path_join("manifest.json"), "count": count}))
	quit()

func _fail(message: String) -> void:
	printerr("redblue: " + message)
	quit(2)
