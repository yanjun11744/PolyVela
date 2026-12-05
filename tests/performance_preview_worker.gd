extends SceneTree
const Worker = preload("res://addons/polygon_workshop/editor/preview_worker.gd")
var received: Dictionary = {}
var worker: Node
var generation := 0
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var image := Image.load_from_file("res://tests/fixtures/subcomponent.png")
	worker = Worker.new()
	get_root().add_child(worker)
	worker.completed.connect(func(id: int, result: Dictionary) -> void: received[id] = result)
	var input := {"source_id": 1, "width": image.get_width(), "height": image.get_height(), "mipmaps": image.has_mipmaps(), "format": image.get_format(), "bytes": image.get_data(), "component_id": 2, "threshold": 0.08, "mode": "uniform", "padding": 2, "options": {"spacing": 15.0, "min_spacing": 5.0, "max_edge": 30.0, "max_error": 3.0, "tolerance": 1.5}}
	var rows := []
	for scenario in ["first_analysis", "cached_analysis", "cached_analysis", "cached_analysis", "spacing", "spacing", "spacing", "mode", "mode", "mode", "component", "component", "component"]:
		generation += 1
		var request := input.duplicate(true)
		request.generation = generation
		if scenario.ends_with("analysis"): request.kind = "analysis"
		if scenario == "spacing": request.options.spacing = 10.0 + float(generation % 3) * 5.0
		if scenario == "mode": request.mode = ["preserve", "uniform", "adaptive"][generation % 3]
		if scenario == "component": request.component_id = 2 + generation % 2
		var start := Time.get_ticks_usec()
		worker.submit(request)
		var submitted := Time.get_ticks_usec()
		var frames := 0
		while not received.has(generation) and Time.get_ticks_usec() - start < 30000000:
			frames += 1
			await process_frame
		var elapsed := Time.get_ticks_usec() - start
		var result: Dictionary = received.get(generation, {})
		rows.append({"scenario": scenario, "total_ms": elapsed / 1000.0, "submit_main_thread_ms": (submitted-start) / 1000.0, "frames": frames, "valid": result.get("valid", false), "cache": result.get("worker_cache", {})})
	var summary := {"note": "Headless elapsed and submit-call timing; not a GUI responsiveness or full main-thread blocking measurement.", "samples": rows, "completed_requests": worker.completed_count, "discarded_stale": worker.stale_count, "max_workers": worker.max_workers}
	var file := FileAccess.open("res://tests/output/phase5_performance.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(summary, "  "))
	print(JSON.stringify(summary))
	worker.shutdown()
	while is_instance_valid(worker): await process_frame
	quit(0 if rows.all(func(r): return r.valid) else 1)
