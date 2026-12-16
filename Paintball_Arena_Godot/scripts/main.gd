extends Node3D
## Paintball Arena — главный сценарий: построение арены, управление
## матчем, режимами игры, очками и переходами между экранами.

const ARENA_HALF_SIZE := 17.0
const PROJECTILE_SPEED := 46.0
const BOT_RESPAWN_TIME := 2.5
const PLAYER_SPAWN := Vector3(0, 0.1, 12)

var match_config := {
	"mode": GameConfig.GameMode.TEAM_DEATHMATCH,
	"team": GameConfig.TEAM_BLUE,
	"bots": 4,
	"difficulty": GameConfig.Difficulty.NORMAL,
}

var is_ffa := false
var in_match := false
var ended := false
var mouse_captured := false
var round_time: float = GameConfig.ROUND_TIME

var player: PlayerController
var actors: Array[Dictionary] = []
var cover_bodies: Array[StaticBody3D] = []
var cover_points: Array[Vector3] = []
var sun: DirectionalLight3D

var ui: GameUI
var splatter_alpha := 0.0
var countdown := 0.0
var pickups: Array[Dictionary] = []
var spectator_camera: Camera3D = null

var player_stats := {
	"hits": 0,
	"eliminations": 0,
	"times_hit": 0,
	"shots": 0,
}

var team_alive := {GameConfig.TEAM_BLUE: 0, GameConfig.TEAM_ORANGE: 0}
var ffa_kills := {}


func _ready() -> void:
	randomize()
	_build_world()
	_apply_graphics_settings()
	Settings.settings_changed.connect(_apply_graphics_settings)
	ui = GameUI.new()
	add_child(ui)
	ui.start_requested.connect(_on_start_requested)
	ui.rematch_requested.connect(_on_rematch_requested)
	ui.menu_requested.connect(_on_menu_requested)
	ui.quit_requested.connect(func() -> void: get_tree().quit())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if in_match and not ended:
			_toggle_mouse()
		elif ended:
			_on_menu_requested()


# ================================================================ МИР

func _build_world() -> void:
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.22, 0.42, 0.72)
	sky_material.sky_horizon_color = Color(0.71, 0.78, 0.86)
	sky_material.ground_bottom_color = Color(0.16, 0.20, 0.18)
	sky_material.ground_horizon_color = Color(0.68, 0.75, 0.83)
	environment.sky.sky_material = sky_material
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.62, 0.72, 0.88)
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.65, 0.75, 0.85)
	environment.fog_density = 0.004
	env.environment = environment
	env.name = "WorldEnvironment"
	add_child(env)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -28, 0)
	sun.light_energy = 1.25
	add_child(sun)

	_make_box("ArenaFloor", Vector3(0, -0.25, 0), Vector3(34, 0.5, 34),
		Color(0.22, 0.29, 0.25), true, "floor")
	_make_box("NorthWall", Vector3(0, 2, -17), Vector3(34, 4, 0.5),
		Color(0.24, 0.31, 0.36), true, "concrete")
	_make_box("SouthWall", Vector3(0, 2, 17), Vector3(34, 4, 0.5),
		Color(0.24, 0.31, 0.36), true, "concrete")
	_make_box("WestWall", Vector3(-17, 2, 0), Vector3(0.5, 4, 34),
		Color(0.24, 0.31, 0.36), true, "concrete")
	_make_box("EastWall", Vector3(17, 2, 0), Vector3(0.5, 4, 34),
		Color(0.24, 0.31, 0.36), true, "concrete")

	var cover_data := [
		[Vector3(-7, 0.85, -6), Vector3(3.2, 1.7, 1.2)],
		[Vector3(6, 0.8, -7), Vector3(2.4, 1.6, 1.3)],
		[Vector3(-2, 0.7, 2), Vector3(1.4, 1.4, 3.2)],
		[Vector3(7, 0.9, 4), Vector3(3.0, 1.8, 1.3)],
		[Vector3(-8, 0.8, 7), Vector3(2.6, 1.6, 1.4)],
		[Vector3(1, 0.7, -11), Vector3(3.8, 1.4, 1.0)],
		[Vector3(11, 0.75, -1), Vector3(1.4, 1.5, 3.0)],
		[Vector3(-11, 0.75, -1), Vector3(1.4, 1.5, 3.0)],
		[Vector3(0, 1.0, 10), Vector3(4.0, 2.0, 1.2)],
		[Vector3(-5, 0.75, -12), Vector3(2.0, 1.5, 1.4)],
		[Vector3(5, 0.75, 11), Vector3(2.0, 1.5, 1.4)],
	]
	var cover_colors := [
		Color(0.12, 0.42, 0.68), Color(0.75, 0.32, 0.16), Color(0.16, 0.56, 0.46),
		Color(0.62, 0.48, 0.12), Color(0.40, 0.27, 0.60), Color(0.12, 0.48, 0.62),
		Color(0.68, 0.26, 0.34), Color(0.22, 0.50, 0.38), Color(0.28, 0.38, 0.68),
		Color(0.30, 0.55, 0.40), Color(0.55, 0.40, 0.25),
	]
	for i in range(cover_data.size()):
		cover_bodies.append(_make_box("PaintCover", cover_data[i][0], cover_data[i][1],
			cover_colors[i % cover_colors.size()], true, "cover"))

	for i in range(8):
		var stripe := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.14, 0.015, 3.0)
		stripe.mesh = mesh
		stripe.position = Vector3(-13.0 + i * 3.7, 0.015, 0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = [Color.CYAN, Color.ORANGE, Color.MAGENTA, Color.LIME_GREEN][i % 4]
		mat.roughness = 0.8
		stripe.material_override = mat
		add_child(stripe)

	_build_cover_points()
	_build_pickups()
	_build_decor()


## Декор арены: мачты освещения по углам и бочки с краской как ориентиры.
func _build_decor() -> void:
	for corner: Vector3 in [
		Vector3(-14.5, 0, -14.5), Vector3(14.5, 0, -14.5),
		Vector3(-14.5, 0, 14.5), Vector3(14.5, 0, 14.5),
	]:
		var mast := StaticBody3D.new()
		mast.name = "LightMast"
		mast.position = corner
		mast.collision_layer = GameConfig.WORLD_LAYER
		var shape_node := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = 0.22
		shape.height = 6.0
		shape_node.shape = shape
		shape_node.position.y = 3.0
		mast.add_child(shape_node)
		var pole := MeshInstance3D.new()
		var pole_mesh := CylinderMesh.new()
		pole_mesh.top_radius = 0.14
		pole_mesh.bottom_radius = 0.2
		pole_mesh.height = 6.0
		pole.mesh = pole_mesh
		pole.position.y = 3.0
		var pole_material := StandardMaterial3D.new()
		pole_material.albedo_color = Color(0.35, 0.38, 0.4)
		pole_material.metallic = 0.5
		pole_material.roughness = 0.6
		pole.mesh.surface_set_material(0, pole_material)
		mast.add_child(pole)
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0, 6.1, 0)
		lamp.light_color = Color(1.0, 0.95, 0.8)
		lamp.light_energy = 0.6
		lamp.omni_range = 13.0
		mast.add_child(lamp)
		var lamp_box := MeshInstance3D.new()
		var lamp_mesh := BoxMesh.new()
		lamp_mesh.size = Vector3(0.5, 0.25, 0.5)
		lamp_box.mesh = lamp_mesh
		lamp_box.position = Vector3(0, 6.0, 0)
		var lamp_material := StandardMaterial3D.new()
		lamp_material.albedo_color = Color(1.0, 0.97, 0.85)
		lamp_material.emission_enabled = true
		lamp_material.emission = Color(0.9, 0.85, 0.65)
		lamp_box.mesh.surface_set_material(0, lamp_material)
		mast.add_child(lamp_box)
		add_child(mast)

	var barrel_data := [
		[Vector3(-9.2, 0.45, -4.2), Color(0.10, 0.48, 0.85)],
		[Vector3(4.8, 0.45, -5.6), Color(0.90, 0.32, 0.12)],
		[Vector3(-0.6, 0.45, 4.8), Color(0.16, 0.75, 0.35)],
		[Vector3(8.8, 0.45, 5.6), Color(0.85, 0.75, 0.15)],
		[Vector3(-6.6, 0.45, 8.6), Color(0.72, 0.20, 0.75)],
		[Vector3(2.4, 0.45, -12.4), Color(0.15, 0.78, 0.78)],
	]
	for item: Array in barrel_data:
		var barrel := StaticBody3D.new()
		barrel.name = "PaintBarrel"
		barrel.position = item[0]
		barrel.collision_layer = GameConfig.WORLD_LAYER
		var shape_node := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = 0.36
		shape.height = 0.9
		shape_node.shape = shape
		shape_node.position.y = 0.45
		barrel.add_child(shape_node)
		var visual := MeshInstance3D.new()
		var barrel_mesh := CylinderMesh.new()
		barrel_mesh.top_radius = 0.35
		barrel_mesh.bottom_radius = 0.35
		barrel_mesh.height = 0.9
		visual.mesh = barrel_mesh
		visual.position.y = 0.45
		var barrel_material := StandardMaterial3D.new()
		barrel_material.albedo_color = item[1]
		barrel_material.roughness = 0.55
		visual.mesh.surface_set_material(0, barrel_material)
		barrel.add_child(visual)
		add_child(barrel)


## Точки укрытий для ИИ: по четыре позиции вокруг каждого укрытия.
func _build_cover_points() -> void:
	cover_points.clear()
	for body in cover_bodies:
		var shape_node: CollisionShape3D = body.get_child(0)
		var box := shape_node.shape as BoxShape3D
		if box == null:
			continue
		var half := box.size / 2.0 + Vector3(0.9, 0, 0.9)
		for offset: Vector3 in [
			Vector3(half.x, 0, 0), Vector3(-half.x, 0, 0),
			Vector3(0, 0, half.z), Vector3(0, 0, -half.z),
		]:
			var point: Vector3 = body.position + offset
			if absf(point.x) < ARENA_HALF_SIZE - 1.0 and absf(point.z) < ARENA_HALF_SIZE - 1.0:
				cover_points.append(Vector3(point.x, 0, point.z))


## Станции пополнения боезапаса на карте.
func _build_pickups() -> void:
	var pickup_positions := [
		Vector3(-11, 0.6, 0), Vector3(11, 0.6, 0), Vector3(0, 0.6, -3),
	]
	for i in range(pickup_positions.size()):
		var area := Area3D.new()
		area.name = "AmmoPickup_%d" % (i + 1)
		area.position = pickup_positions[i]
		area.collision_layer = 0
		area.collision_mask = 4
		area.monitoring = true
		var shape_node := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.2, 1.4, 1.2)
		shape_node.shape = shape
		area.add_child(shape_node)

		var visual := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.55, 0.55, 0.55)
		visual.mesh = box
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.1, 0.8, 0.85)
		material.emission_enabled = true
		material.emission = Color(0.05, 0.45, 0.5)
		visual.material_override = material
		area.add_child(visual)

		add_child(area)
		area.body_entered.connect(_on_pickup_body_entered.bind(area, visual))
		pickups.append({"area": area, "visual": visual, "active": true})


func _on_pickup_body_entered(body: Node3D, area: Area3D, visual: MeshInstance3D) -> void:
	if not in_match or ended or countdown > 0.0:
		return
	if body != player or not is_instance_valid(player) or not player.alive:
		return
	for pickup_data in pickups:
		if pickup_data.area == area and pickup_data.active:
			pickup_data.active = false
			player.add_reserve_ammo(60)
			Audio.play("reload", -4.0)
			ui.show_hit_message("+60 ШАРОВ", Color(0.4, 0.95, 1))
			visual.visible = false
			area.set_deferred("monitoring", false)
			var timer := get_tree().create_timer(15.0)
			timer.timeout.connect(func() -> void:
				if is_instance_valid(visual) and is_instance_valid(area):
					visual.visible = true
					area.set_deferred("monitoring", true)
					for p in pickups:
						if p.area == area:
							p.active = true
			)
			return


func _make_box(node_name: String, pos: Vector3, size: Vector3, color: Color, solid: bool,
		texture_type: String = "") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = GameConfig.WORLD_LAYER
	var shape_node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	shape_node.shape = shape
	body.add_child(shape_node)

	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	var material := StandardMaterial3D.new()
	match texture_type:
		"floor":
			material.albedo_texture = PaintEffects.make_floor_texture()
			material.uv1_triplanar = true
			material.uv1_scale = Vector3(0.35, 0.35, 0.35)
			material.roughness = 0.95
		"concrete":
			material.albedo_texture = PaintEffects.make_concrete_texture()
			material.uv1_triplanar = true
			material.uv1_scale = Vector3(0.3, 0.3, 0.3)
			material.roughness = 0.9
		"cover":
			material.albedo_texture = PaintEffects.make_cover_texture(color)
			material.uv1_triplanar = true
			material.uv1_scale = Vector3(0.8, 0.8, 0.8)
			material.roughness = 0.8
		_:
			material.albedo_color = color
			material.roughness = 0.88
	visual.material_override = material
	body.add_child(visual)
	add_child(body)
	return body


func _apply_graphics_settings() -> void:
	sun.shadow_enabled = Settings.shadows
	if Settings.shadows:
		sun.directional_shadow_max_distance = Settings.shadow_max_distance()
	var world_env := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env != null:
		world_env.environment.fog_density = [0.008, 0.005, 0.003][Settings.quality_level]


# ================================================================ МАТЧ

func _on_start_requested(config: Dictionary) -> void:
	match_config = config
	_start_match()


func _on_rematch_requested() -> void:
	_start_match()


func _on_menu_requested() -> void:
	_clear_actors()
	in_match = false
	ended = false
	countdown = 0.0
	ui.show_countdown("")
	ui.hide_hud()
	ui.hide_results()
	ui.show_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	mouse_captured = false


func _start_match() -> void:
	_clear_actors()
	ended = false
	in_match = true
	is_ffa = match_config["mode"] == GameConfig.GameMode.FREE_FOR_ALL
	round_time = GameConfig.ROUND_TIME
	player_stats = {"hits": 0, "eliminations": 0, "times_hit": 0, "shots": 0}
	ffa_kills.clear()
	team_alive = {GameConfig.TEAM_BLUE: 0, GameConfig.TEAM_ORANGE: 0}

	for mark in get_tree().get_nodes_in_group("paint_marks"):
		mark.queue_free()

	ui.hide_menu()
	ui.hide_results()
	ui.show_hud()
	ui.set_reload_visible(false)
	ui.show_hit_message("")
	ui.show_countdown("")

	for pickup_data in pickups:
		pickup_data.active = true
		(pickup_data.visual as MeshInstance3D).visible = true
		(pickup_data.area as Area3D).set_deferred("monitoring", true)

	var mode_name: String = GameConfig.MODE_NAMES[match_config["mode"]]
	ui.set_hud_mode_text("PAINTBALL ARENA  •  %s" % mode_name.to_upper())

	_spawn_player()
	_spawn_bots()
	_recount_alive()

	countdown = 3.0
	player.input_enabled = false
	for actor_data in actors:
		if not actor_data.is_player:
			(actor_data.node as BotController).set_physics_process(false)

	_capture_mouse()
	_update_hud_scores()


func _clear_actors() -> void:
	_remove_spectator()
	for actor_data in actors:
		var node: Node = actor_data.node
		if is_instance_valid(node):
			node.queue_free()
	actors.clear()
	player = null


func _spawn_player() -> void:
	player = PlayerController.new()
	player.name = "Player"
	player.arena = self
	player.team_id = match_config["team"] if not is_ffa else 0
	var color: Color
	if is_ffa:
		color = GameConfig.FFA_COLORS[0]
	else:
		color = GameConfig.team_color(match_config["team"])
	player.player_color = color
	player.infinite_reserve = match_config["mode"] == GameConfig.GameMode.TRAINING
	if match_config["mode"] == GameConfig.GameMode.TRAINING:
		player.team_id = GameConfig.TEAM_BLUE

	player.position = _pick_spawn_position(player.team_id)
	add_child(player)
	player.ammo_changed.connect(ui.update_ammo)
	player.reload_progress.connect(func(value: float) -> void:
		ui.set_reload_visible(value < 1.0)
		ui.set_reload_value(value)
	)
	player.hit_received.connect(_on_actor_hit.bind(player))
	player.footstep_played.connect(func() -> void: Audio.play("footstep", -10.0, 0.1))
	player._emit_ammo()

	actors.append({
		"node": player,
		"team_id": player.team_id,
		"alive": true,
		"is_player": true,
		"kills": 0,
		"name": "Игрок",
	})


func _spawn_bots() -> void:
	var bot_count: int = match_config["bots"]
	var difficulty: GameConfig.Difficulty = match_config["difficulty"]
	var mode: GameConfig.GameMode = match_config["mode"]
	var ally_count: int = bot_count / 2

	for i in range(bot_count):
		var bot := BotController.new()
		bot.name = "Bot_%d" % (i + 1)
		bot.arena = self
		bot.difficulty = GameConfig.Difficulty.EASY if mode == GameConfig.GameMode.TRAINING else difficulty
		bot.cover_points = cover_points
		bot.bots_root = self

		var bot_team: int
		var color: Color
		var bot_name: String
		if mode == GameConfig.GameMode.TEAM_DEATHMATCH:
			var player_team: int = match_config["team"]
			var enemy_team: int = GameConfig.TEAM_ORANGE if player_team == GameConfig.TEAM_BLUE else GameConfig.TEAM_BLUE
			if i < ally_count:
				bot_team = player_team
				bot_name = "Союзник %d" % (i + 1)
			else:
				bot_team = enemy_team
				bot_name = "Противник %d" % (i + 1 - ally_count)
			color = GameConfig.team_color(bot_team)
		elif mode == GameConfig.GameMode.TRAINING:
			bot_team = GameConfig.TEAM_ORANGE
			bot_name = "Мишень %d" % (i + 1)
			color = GameConfig.team_color(GameConfig.TEAM_ORANGE)
		else:
			bot_team = i + 1
			bot_name = "Бот %d" % (i + 1)
			color = GameConfig.FFA_COLORS[(i + 1) % GameConfig.FFA_COLORS.size()]
		bot.team_id = bot_team
		bot.actor_color = color
		bot.position = _pick_spawn_position(bot_team)
		add_child(bot)
		bot.hit_received.connect(_on_actor_hit.bind(bot))
		if mode == GameConfig.GameMode.TEAM_DEATHMATCH and bot_team == match_config["team"]:
			bot.set_ally_indicator(true)

		actors.append({
			"node": bot,
			"team_id": bot_team,
			"alive": true,
			"is_player": false,
			"kills": 0,
			"name": bot_name,
		})


func _pick_spawn_position(team_id: int) -> Vector3:
	var used := PackedVector3Array()
	for actor_data in actors:
		var node: Node3D = actor_data.node
		if is_instance_valid(node):
			used.append(node.position)

	for attempt in range(24):
		var candidate: Vector3
		if is_ffa or match_config["mode"] == GameConfig.GameMode.TRAINING:
			var angle := randf() * TAU
			candidate = Vector3(cos(angle), 0, sin(angle)) * randf_range(9.0, 14.0)
		elif team_id == GameConfig.TEAM_BLUE:
			candidate = Vector3(randf_range(-12, 12), 0, randf_range(8, 14))
		else:
			candidate = Vector3(randf_range(-12, 12), 0, randf_range(-14, -8))
		candidate.y = 0.1
		var free := true
		for used_position in used:
			if used_position.distance_to(candidate) < 2.5:
				free = false
				break
		if free:
			return candidate
	return Vector3(randf_range(-12, 12), 0.1, randf_range(-14, 14))


func get_living_actors() -> Array:
	var result: Array = []
	for actor_data in actors:
		if actor_data.alive and is_instance_valid(actor_data.node):
			result.append(actor_data.node)
	return result


func _find_actor_data(node: Node) -> Dictionary:
	for actor_data in actors:
		if actor_data.node == node:
			return actor_data
	return {}


# ================================================================ ПОПАДАНИЯ

func _on_actor_hit(mask_hit: bool, shooter: Node, paint_color: Color, victim: Node) -> void:
	if ended or not in_match:
		return
	var victim_data := _find_actor_data(victim)
	if victim_data.is_empty() or not victim_data.alive:
		return

	if shooter != null and shooter != victim and not is_ffa:
		var shooter_team: Variant = shooter.get("team_id")
		if shooter_team is int and shooter_team == victim_data.team_id:
			return

	var mode: GameConfig.GameMode = match_config["mode"]
	var victim_is_player: bool = victim_data.is_player

	if mode == GameConfig.GameMode.TRAINING:
		if victim_is_player:
			player_stats["times_hit"] += 1
			_flash_player_splat(paint_color, 0.75)
			Audio.play("hit_player", -2.0)
			ui.show_hit_message("ПОПАДАНИЕ! (%d)" % player_stats["times_hit"], paint_color)
		else:
			_eliminate_actor(victim_data, shooter, mask_hit, true)
		return

	if victim_is_player:
		player_stats["times_hit"] += 1
		_flash_player_splat(paint_color, 0.95)
	else:
		if shooter == player:
			player_stats["hits"] += 1

	_eliminate_actor(victim_data, shooter, mask_hit, false)


func _eliminate_actor(victim_data: Dictionary, shooter: Node, mask_hit: bool, respawn: bool) -> void:
	victim_data.alive = false
	var victim: Node = victim_data.node
	victim.eliminate(shooter)

	var victim_position: Vector3 = victim.global_position + Vector3(0, 1.0, 0)
	var victim_color: Color = Color(0.7, 0.7, 0.7)
	if victim is PlayerController:
		victim_color = (victim as PlayerController).player_color
	elif victim is BotController:
		victim_color = (victim as BotController).actor_color
	PaintEffects.spawn_elimination_burst(self, victim_position, victim_color, Settings.particle_scale())
	Audio.play_at("eliminate", victim_position, 30.0, -2.0)

	var shooter_name := "кто-то"
	var shooter_data := _find_actor_data(shooter)
	if not shooter_data.is_empty():
		shooter_name = shooter_data.name
		shooter_data.kills += 1
		if shooter == player:
			player_stats["eliminations"] += 1

	if victim_data.is_player:
		_enable_spectator()

	if shooter == player:
		if mask_hit:
			ui.add_kill_feed_entry("Вы попали в МАСКУ: %s" % victim_data.name, Color(1, 0.85, 0.3))
			ui.show_hit_message("ПОПАДАНИЕ В МАСКУ!", Color(1, 0.85, 0.3))
		else:
			ui.add_kill_feed_entry("Вы устранили: %s" % victim_data.name, Color(0.7, 1, 0.7))
	elif victim_data.is_player:
		var message := "ПОПАДАНИЕ В МАСКУ — ВЫ ВЫБЫЛИ" if mask_hit else "ВЫ ПОРАЖЕНЫ"
		ui.add_kill_feed_entry("%s устранил вас" % shooter_name, Color(1, 0.5, 0.4))
		ui.show_hit_message(message, Color(1, 0.4, 0.3))

	if respawn:
		var timer := get_tree().create_timer(BOT_RESPAWN_TIME)
		timer.timeout.connect(func() -> void: _respawn_bot(victim_data))
	else:
		_recount_alive()
		_check_end_conditions()


## Камера-наблюдение сверху после выбывания игрока.
func _enable_spectator() -> void:
	if spectator_camera != null:
		return
	spectator_camera = Camera3D.new()
	add_child(spectator_camera)
	spectator_camera.position = Vector3(0, 26, 10)
	spectator_camera.look_at(Vector3(0, 0, 0))
	spectator_camera.current = true


func _remove_spectator() -> void:
	if spectator_camera != null and is_instance_valid(spectator_camera):
		spectator_camera.queue_free()
	spectator_camera = null


func _respawn_bot(bot_data: Dictionary) -> void:
	if not in_match or ended:
		return
	var bot: BotController = bot_data.node
	if not is_instance_valid(bot):
		return
	bot.alive = true
	bot.set_physics_process(true)
	bot.current_target = null
	bot.has_waypoint = false
	bot.visible = true
	bot.rotation.x = 0.0
	bot.reset_fall_state()
	bot.position = _pick_spawn_position(bot_data.team_id)
	bot_data.alive = true


func _flash_player_splat(paint_color: Color, strength: float) -> void:
	splatter_alpha = strength
	ui.flash_splat(paint_color, strength)


func _recount_alive() -> void:
	team_alive = {GameConfig.TEAM_BLUE: 0, GameConfig.TEAM_ORANGE: 0}
	for actor_data in actors:
		if actor_data.alive and not is_ffa:
			var team: int = actor_data.team_id
			if team_alive.has(team):
				team_alive[team] += 1


func _check_end_conditions() -> void:
	if ended:
		return
	var mode: GameConfig.GameMode = match_config["mode"]
	if mode == GameConfig.GameMode.TEAM_DEATHMATCH:
		var player_team: int = match_config["team"]
		var enemy_team: int = GameConfig.TEAM_ORANGE if player_team == GameConfig.TEAM_BLUE else GameConfig.TEAM_BLUE
		if team_alive[enemy_team] == 0:
			_finish_round("ПОБЕДА!", true)
		elif team_alive[player_team] == 0:
			_finish_round("ПОРАЖЕНИЕ", false)
	elif mode == GameConfig.GameMode.FREE_FOR_ALL:
		var player_alive: bool = player != null and is_instance_valid(player) and player.alive
		var living := get_living_actors()
		if not player_alive:
			_finish_round("ПОРАЖЕНИЕ", false)
		elif living.size() <= 1:
			_finish_round("ПОБЕДА!", true)


# ================================================================ ЦИКЛ

func _physics_process(delta: float) -> void:
	if not in_match or ended:
		return
	if countdown > 0.0:
		_update_countdown(delta)
		return
	round_time -= delta
	splatter_alpha = maxf(0.0, splatter_alpha - delta * 0.5)
	if splatter_alpha <= 0.0:
		ui.flash_splat(Color.WHITE, 0.0)
	ui.fade_splat(delta)

	var seconds_left := int(maxf(round_time, 0.0))
	ui.update_timer("Время: %02d:%02d" % [seconds_left / 60, seconds_left % 60])
	_update_hud_scores()

	if round_time <= 0.0:
		_on_time_expired()


func _update_countdown(delta: float) -> void:
	var previous := ceili(countdown)
	countdown -= delta
	var current := ceili(maxf(countdown, 0.0))
	if current != previous and current > 0:
		Audio.play("ui_click", -6.0)
	ui.show_countdown("МАТЧ НАЧНЁТСЯ ЧЕРЕЗ %d" % current if countdown > 0.0 else "В БОЙ!")
	if countdown <= 0.0:
		player.input_enabled = true
		for actor_data in actors:
			if not actor_data.is_player:
				(actor_data.node as BotController).set_physics_process(true)
		Audio.play("round_start", -4.0)
		var timer := get_tree().create_timer(0.8)
		timer.timeout.connect(func() -> void:
			if is_instance_valid(ui) and not ended:
				ui.show_countdown("")
		)


func _update_hud_scores() -> void:
	var mode: GameConfig.GameMode = match_config["mode"]
	if mode == GameConfig.GameMode.TEAM_DEATHMATCH:
		ui.update_score("Синие: %d   •   Оранжевые: %d" % [
			team_alive[GameConfig.TEAM_BLUE], team_alive[GameConfig.TEAM_ORANGE]])
	elif mode == GameConfig.GameMode.FREE_FOR_ALL:
		var living := get_living_actors().size()
		ui.update_score("Живых: %d   •   Ваши устранения: %d" % [living, player_stats["eliminations"]])
	else:
		ui.update_score("Попаданий: %d   •   Получено: %d" % [
			player_stats["hits"] + player_stats["eliminations"], player_stats["times_hit"]])


func _on_time_expired() -> void:
	var mode: GameConfig.GameMode = match_config["mode"]
	if mode == GameConfig.GameMode.TEAM_DEATHMATCH:
		var player_team: int = match_config["team"]
		var enemy_team: int = GameConfig.TEAM_ORANGE if player_team == GameConfig.TEAM_BLUE else GameConfig.TEAM_BLUE
		if team_alive[player_team] > team_alive[enemy_team]:
			_finish_round("ПОБЕДА ПО ОЧКАМ!", true)
		elif team_alive[player_team] < team_alive[enemy_team]:
			_finish_round("ПОРАЖЕНИЕ", false)
		else:
			_finish_round("НИЧЬЯ", true)
	elif mode == GameConfig.GameMode.FREE_FOR_ALL:
		var best_kills := -1
		var best_is_player := false
		for actor_data in actors:
			if actor_data.kills > best_kills:
				best_kills = actor_data.kills
				best_is_player = actor_data.is_player
		var player_won: bool = best_is_player and best_kills > 0
		_finish_round("ПОБЕДА!" if player_won else "ПОРАЖЕНИЕ", player_won)
	else:
		_finish_round("ТРЕНИРОВКА ЗАВЕРШЕНА", true)


func _finish_round(message: String, victory: bool) -> void:
	ended = true
	in_match = false
	countdown = 0.0
	ui.show_countdown("")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	mouse_captured = false

	var stats_text := "Устранено противников: %d\nПопаданий: %d   •   Выстрелов: %d\nПолучено попаданий: %d\nТочность: %s" % [
		player_stats["eliminations"],
		player_stats["hits"],
		player_stats["shots"],
		player_stats["times_hit"],
		_accuracy_text(),
	]
	var title_color := Color(0.55, 0.95, 0.6) if victory else Color(0.95, 0.5, 0.4)
	ui.show_results(message, stats_text, title_color)


func _accuracy_text() -> String:
	if player_stats["shots"] == 0:
		return "—"
	return "%d%%" % int(100.0 * player_stats["hits"] / player_stats["shots"])


# ================================================================ ВВОД

func _toggle_mouse() -> void:
	mouse_captured = not mouse_captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mouse_captured else Input.MOUSE_MODE_VISIBLE


func _capture_mouse() -> void:
	mouse_captured = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Подсчёт выстрелов игрока для статистики точности.
func _process(delta: float) -> void:
	if in_match and not ended and player != null and is_instance_valid(player):
		if player.shots_fired > player_stats["shots"]:
			player_stats["shots"] = player.shots_fired
	_anim_time += delta
	for pickup_data in pickups:
		var visual: MeshInstance3D = pickup_data.visual
		if visual.visible and is_instance_valid(visual):
			visual.rotate_y(delta * 1.6)
			visual.position.y = sin(_anim_time * 2.0) * 0.08


var _anim_time := 0.0
