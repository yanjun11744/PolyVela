extends SceneTree
const Worker = preload("res://addons/polygon_workshop/editor/preview_worker.gd")
const Preview = preload("res://addons/polygon_workshop/editor/preview_controller.gd")
var received := []
var failures := 0
var checks := 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var image := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(10,10,65,60), Color.WHITE)
	var worker := Worker.new()
	get_root().add_child(worker)
	worker.completed.connect(func(id: int, result: Dictionary) -> void: received.append({"id": id, "result": result}))
	var options := {"spacing": 12.0, "max_edge": 30.0, "max_error": 3.0, "tolerance": 1.5}
	var req := {"generation": 1, "source_id": 1, "width": 96, "height": 96, "mipmaps": false, "format": image.get_format(), "bytes": image.get_data(), "component_id": 0, "threshold": 0.08, "mode": "uniform", "padding": 2, "options": options}
	worker.submit(req)
	var deadline := Time.get_ticks_msec() + 15000
	var frames := 0
	while received.is_empty() and Time.get_ticks_msec() < deadline:
		frames += 1
		await process_frame
	check(received.size() == 1 and received[0].result.valid, "background request completes")
	check(frames > 1, "main loop continues while worker runs")
	var direct = Preview.new()
	direct.set_snapshot({"valid": true, "image": image})
	direct.component_id = 0
	direct.invalidate()
	var synchronous: Dictionary = direct.generate("uniform", 2, options, direct.generation)
	if not received.is_empty(): check(received[0].result.polygon == synchronous.polygon, "worker result matches synchronous pipeline")
	received.clear()
	for id in [2, 3, 4]:
		var item := req.duplicate(true)
		item.generation = id
		worker.submit(item)
	deadline = Time.get_ticks_msec() + 15000
	while received.is_empty() and Time.get_ticks_msec() < deadline: await process_frame
	check(received.size() == 1 and received[0].id == 4, "latest request wins")
	check(worker.max_workers == 1, "worker concurrency is bounded")
	received.clear()
	req.generation = 5
	worker.submit(req)
	# Wait until the request is running, so cancellation also exercises an
	# in-flight result rather than only removal from the pending slot.
	await process_frame
	worker.cancel()
	deadline = Time.get_ticks_msec() + 15000
	while worker._thread != null and Time.get_ticks_msec() < deadline: await process_frame
	for i in range(3): await process_frame
	check(received.is_empty(), "cancel suppresses delivery")
	worker.shutdown()
	var weak: WeakRef = weakref(worker)
	worker = null
	deadline = Time.get_ticks_msec() + 15000
	while is_instance_valid(weak.get_ref()) and Time.get_ticks_msec() < deadline: await process_frame
	check(not is_instance_valid(weak.get_ref()), "shutdown releases after task ends")
	print("Preview worker checks: ",checks,"; failures: ",failures)
	quit(1 if failures else 0)
