## Worker lifecycle through real controls; child mode exercises an actual application quit.
extends VerifySuite
const F := preload("res://tests/helpers/analysis_dynamic_fixture.gd")
func _init() -> void: call_deferred("_run")
func _run() -> void:
	var f := UIFixture.new(self)
	await f.start(false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261130
	var data := F.generate(40, 30, 8, 3, 3, rng, 1, [1, 2], true)
	check(f.workspace.project_controller.create_map(data.doc, f.image_path), "Create worker lifecycle map")
	var c := f.context
	var w := f.workspace
	w.analysis_controller.set_option("goal", data.goal)
	w.analysis_controller.set_option("time_limit", 10000)
	w.analysis_controller.set_rule(-1, F.rules()[1])
	check(w.project_controller.save(), "Save lifecycle inputs before close or quit")
	await f.click(w.menu_bar.analyse_tab)
	await f.click(w.analysis_panel.run_button)
	check(c.active.analysis.running, "Lifecycle test owns a live worker")
	if "--quit-child" in OS.get_cmdline_user_args():
		print("QUIT_WITH_LIVE_ANALYSIS")
		f.key(KEY_Q, 0, true)
		await frames(10)
		check(false, "Application quit must terminate the child")
		return
	var worker := w.analysis_controller.worker
	var state := c.active.analysis
	var start := Time.get_ticks_usec()
	# Project.close uses the same action as the actual navigation button.
	c.actions.trigger(&"project.close")
	await frames(4)
	check(c.documents.is_empty() and not state.running and worker.pending_count() == 0 and Time.get_ticks_usec() - start < 1000000, "Closing the project cancels and joins all workers within one second")
	var output: Array = []
	var arguments := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "-s", "res://tests/verify_analysis_thread_ui.gd", "--", "--quit-child"])
	if not f.native: arguments.insert(0, "--headless")
	var code := OS.execute(OS.get_executable_path(), arguments, output, true)
	var text := "\n".join(output)
	check(code == 0 and text.contains("QUIT_WITH_LIVE_ANALYSIS") and not text.contains("WARNING:") and not text.contains("ERROR:"), "Actual quit reclaims threads without warnings or crash: " + text)
	check(f.application.project_manager.open_project(f.folder), "Reopen saved project for thread failure presentation")
	w.analysis_controller.set_option("goal", data.goal)
	worker.start_thread = func(_thread: Thread, _action: Callable) -> Error: return ERR_CANT_CREATE
	await f.click(w.menu_bar.analyse_tab)
	await f.click(w.analysis_panel.run_button)
	await f.analysis_done(c.active.analysis)
	check(not c.active.analysis.running and c.active.analysis.notice.contains("Cannot start analysis thread") and not w.analysis_panel.run_button.disabled and worker.pending_count() == 0, "Start failure reaches the panel, unlocks inputs and leaves no running job")
	await f.finish("Analysis thread UI")
