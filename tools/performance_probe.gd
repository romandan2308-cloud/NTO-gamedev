extends SceneTree
var failed: bool = false

func _initialize() -> void: call_deferred("run")

func run() -> void:
	if "--soak" in OS.get_cmdline_user_args():
		await soak()
	else:
		await profile()
	await AudioTestCleanup.finish(self,1 if failed else 0)

func stress_scene() -> ShiftController:
	change_scene_to_file("res://game/shift/shift.tscn")
	await process_frame
	await process_frame
	var shift := current_scene as ShiftController
	shift.set_process(false)
	var catalog: GameDataCatalog = GameDataCatalog.load_checked().catalog
	var profiles: Array[StringName] = [&"normal",&"courier",&"neighbour",&"crispy"]
	for index: int in range(4):
		var id := StringName(str(index+1))
		shift.orders.create_order(id,catalog,&"medium",[&"plain_lavash",&"chicken"],&"normal" if index == 0 else &"crispy")
		shift.orders.configure_guest(id,0.0,120.0,profiles[index])
	shift.session.start_shift()
	shift.session.advance(300.0)
	for number: int in [1,2]:
		var board := StringName("board_%d" % number)
		var id := StringName(str(number))
		shift.orders.bind_board(id,board)
		shift.preparation.model.place_lavash(board,&"plain_lavash")
		for ingredient: IngredientDefinition in catalog.ingredients:
			if not shift.preparation.model.can_apply(ingredient.id): continue
			for cell: int in range(63):
				var uv := Vector2((float(cell%9)+0.5)/9.0,(floorf(cell/9.0)+0.5)/7.0)
				shift.preparation.model.apply_ingredient(StringName("perf:%d:%s:%d" % [number,ingredient.id,cell]),board,ingredient.id,uv,ingredient.base_amount.value/shift.preparation.model.source(ingredient.id).rate/63.0)
		for edge: StringName in OrderFulfillmentService.FOLD_EDGES:
			shift.fulfillment.fold_edge(id,edge)
			shift.session.advance(DishModel.GEOMETRY.fold_seconds)
		shift.fulfillment.pickup(id)
		shift.fulfillment.drop(StringName("grill_%d" % number))
	shift.session.advance(15.0)
	shift.phone.model.answer(shift.session.clock.elapsed_seconds)
	shift.phone.refresh()
	for index: int in range(8):
		shift.preparation.model.dirt.deposit(&"chicken",5.0,Vector3(-0.8+0.2*index,1.031,1.1))
	shift.preparation.sync_views()
	shift.guests.refresh()
	return shift

func profile() -> void:
	var shift: ShiftController = await stress_scene()
	for index: int in range(30):
		shift.session.advance(1.0/60.0)
		await process_frame
	var samples: Array[float] = []
	var peak_memory: int = 0
	for index: int in range(180):
		var start: int = Time.get_ticks_usec()
		shift.session.advance(1.0/60.0)
		await process_frame
		if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw
		samples.append((Time.get_ticks_usec()-start)/1000.0)
		peak_memory = maxi(peak_memory,int(Performance.get_monitor(Performance.MEMORY_STATIC)))
	samples.sort()
	var mean: float = 0.0
	for sample: float in samples: mean += sample/samples.size()
	var data := {"engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),"adapter":RenderingServer.get_video_adapter_name(),"resolution":root.size,"samples":samples.size(),"mean_ms":mean,"p50_ms":samples[samples.size()/2],"p95_ms":samples[int(samples.size()*0.95)],"fps_from_mean":1000.0/mean,"peak_static_bytes":peak_memory,"objects":Performance.get_monitor(Performance.OBJECT_COUNT),"nodes":Performance.get_monitor(Performance.OBJECT_NODE_COUNT),"draw_objects":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),"scenario":"4 guests, 2 grills, 2 full 10-layer dishes, 8 dirt cells, rain/music, phone, steam; synthetic pressure fixture"}
	write_json("profile_before" if "--before" in OS.get_cmdline_user_args() else "profile",data)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://docs/test_reports/t39/stress.png")
	print("VALID: профиль %.2f FPS · средний кадр %.2f мс · p95 %.2f мс" % [data.fps_from_mean,data.mean_ms,data.p95_ms])

func soak() -> void:
	var cycles: Array[Dictionary] = []
	for index: int in range(4):
		var shift: ShiftController = await stress_scene()
		for step: int in range(60):
			shift.session.advance(10.0)
			await process_frame
		if shift.session.phase != ShiftSession.Phase.REPORT or shift.summary.snapshot().unfinished.size() != 4:
			failed = true
		shift._on_back_pressed()
		await process_frame
		await process_frame
		var until: int = Time.get_ticks_msec()+250
		while Time.get_ticks_msec()<until: await create_timer(0.03,true,false,true).timeout
		var cycle := {"cycle":index,"warmup":index==0,"static_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),"objects":Performance.get_monitor(Performance.OBJECT_COUNT),"nodes":Performance.get_monitor(Performance.OBJECT_NODE_COUNT),"resources":Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),"master_effects":AudioServer.get_bus_effect_count(0)}
		cycles.append(cycle)
		if cycle.master_effects != 0: failed = true
		if index>1 and (cycle.nodes != cycles[1].nodes or cycle.objects>cycles[1].objects+10 or cycle.static_bytes>cycles[1].static_bytes+1048576): failed = true
	write_json("soak",{"engine":Engine.get_version_info().string,"status":"failed" if failed else "passed","cycles":cycles,"note":"one warm-up + 3 complete virtual shifts; accelerated 10-second simulation steps, not human playtime"})
	if failed: push_error("Накопление ресурсов или нарушение окончания смены")
	else: print("VALID: 3 полные ускоренные смены после прогрева, ресурсы не накапливаются")

func write_json(label: String, data: Dictionary) -> void:
	var file := FileAccess.open("user://performance_%s.json" % label if "--ci" in OS.get_cmdline_user_args() else "res://docs/test_reports/t39/%s.json" % label,FileAccess.WRITE)
	file.store_string(JSON.stringify(data,"\t")+"\n")
