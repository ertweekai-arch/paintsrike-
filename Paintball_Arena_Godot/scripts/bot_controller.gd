class_name BotController
extends CharacterBody3D
## Бот: патрулирование, поиск укрытий, стрельба по противникам,
## обход препятствий, отступление под огнём и командная игра.

signal hit_received(mask_hit: bool, shooter: Node, paint_color: Color)
signal eliminated_by(shooter: Node)

enum BotState { ADVANCE, ENGAGE, SEEK_COVER, RETREAT }

const GRAVITY := 22.0
const BASE_SPEED := 4.3
const EYE_HEIGHT := 1.55
const TARGET_HEIGHT := 1.35
const PROJECTILE_SPEED := 42.0
const SIGHT_RANGE := 30.0
const RETREAT_DISTANCE := 6.0
const WALL_AVOID_DISTANCE := 1.6

var team_id: int = GameConfig.TEAM_ORANGE
var actor_color := Color.ORANGE
var arena: Node3D = null
var alive := true
var difficulty: GameConfig.Difficulty = GameConfig.Difficulty.NORMAL
var cover_points: Array[Vector3] = []
var bots_root: Node3D = null

var params: Dictionary = {}
var state: BotState = BotState.ADVANCE
var state_timer := 0.0
var fire_timer := 0.0
var reaction_timer := 0.0
var current_target: Node3D = null
var last_known_enemy_position := Vector3.ZERO
var waypoint := Vector3.ZERO
var has_waypoint := false
var strafe_sign := 1.0
var wander_angle := 0.0
var visual_body: MeshInstance3D
var visual_head: MeshInstance3D
var ally_marker: MeshInstance3D
var anim_player: AnimationPlayer = null
var _bob_time := 0.0
var _falling := false
var _stuck_timer := 0.0
var _stuck_check_position := Vector3.ZERO


func _ready() -> void:
	set_meta("actor", self)
	collision_layer = 4
	collision_mask = 1
	params = GameConfig.DIFFICULTY_PARAMS[difficulty]
	_build_body()
	_build_ally_marker()
	_try_load_character_model()
	_build_hitbox()
	state_timer = randf_range(1.0, 3.0)
	_stuck_check_position = global_position
	fire_timer = randf_range(1.0, 3.0)
	strafe_sign = 1.0 if randf() > 0.5 else -1.0


func _build_body() -> void:
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.8
	collision.shape = capsule
	collision.position.y = 0.9
	add_child(collision)


## Пробует загрузить переданную анимированную модель персонажа;
## при отсутствии файла остаётся стилизованная капсула.
func _try_load_character_model() -> void:
	visual_body = MeshInstance3D.new()
	var capsule_mesh := CapsuleMesh.new()
	capsule_mesh.radius = 0.36
	capsule_mesh.height = 1.75
	visual_body.mesh = capsule_mesh
	visual_body.position.y = 0.9
	var material := StandardMaterial3D.new()
	material.albedo_color = actor_color
	material.roughness = 0.7
	visual_body.mesh.surface_set_material(0, material)
	add_child(visual_body)

	visual_head = MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.22
	head_mesh.height = 0.44
	visual_head.mesh = head_mesh
	visual_head.position = Vector3(0, 1.63, 0)
	var mask_material := StandardMaterial3D.new()
	mask_material.albedo_color = Color(0.18, 0.2, 0.23)
	visual_head.mesh.surface_set_material(0, mask_material)
	add_child(visual_head)

	var model_path := "res://assets/source_models/player/source/Paintball Player v3.fbx"
	if ResourceLoader.exists(model_path):
		var character_scene: PackedScene = load(model_path)
		if character_scene is PackedScene:
			var character: Node3D = character_scene.instantiate()
			character.name = "AnimatedCharacter"
			character.scale = Vector3.ONE
			add_child(character)
			visual_body.visible = false
			visual_head.visible = false
			var anim_players: Array[Node] = character.find_children("*", "AnimationPlayer", true, false)
			if anim_players.size() > 0:
				anim_player = anim_players[0] as AnimationPlayer
				var animation_names: PackedStringArray = anim_player.get_animation_list()
				if animation_names.size() > 0:
					anim_player.play(animation_names[0])


## Маркер союзника: виден сквозь стены, помогает отличать своих.
func _build_ally_marker() -> void:
	ally_marker = MeshInstance3D.new()
	ally_marker.name = "AllyMarker"
	var prism := PrismMesh.new()
	prism.size = Vector3(0.28, 0.2, 0.2)
	ally_marker.mesh = prism
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.3, 1.0, 0.4)
	material.no_depth_test = true
	material.render_priority = 10
	ally_marker.mesh.surface_set_material(0, material)
	ally_marker.position = Vector3(0, 2.15, 0)
	ally_marker.visible = false
	add_child(ally_marker)


func set_ally_indicator(enabled: bool) -> void:
	if ally_marker != null:
		ally_marker.visible = enabled


func _build_hitbox() -> void:
	var hitbox := Area3D.new()
	hitbox.name = "MaskHitbox"
	hitbox.position = Vector3(0, 1.58, 0)
	hitbox.collision_layer = GameConfig.MASK_HITBOX_LAYER
	hitbox.collision_mask = 0
	hitbox.monitoring = false
	hitbox.monitorable = true
	hitbox.set_meta("actor", self)
	var shape_node := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.23
	shape_node.shape = sphere
	hitbox.add_child(shape_node)
	add_child(hitbox)


func _physics_process(delta: float) -> void:
	if not alive:
		return
	state_timer -= delta
	fire_timer -= delta
	reaction_timer = maxf(0.0, reaction_timer - delta)

	var visible_enemy := _find_visible_enemy()
	if visible_enemy != null:
		current_target = visible_enemy
		last_known_enemy_position = visible_enemy.global_position
		if reaction_timer <= 0.0 and state != BotState.ENGAGE:
			_enter_state(BotState.ENGAGE)

	_update_state(delta, visible_enemy != null)
	_move(delta)
	_update_stuck_tracker(delta)


func _update_state(delta: float, enemy_visible: bool) -> void:
	match state:
		BotState.ADVANCE:
			if not has_waypoint or state_timer <= 0.0:
				_pick_advance_or_cover_point(enemy_visible)
			if current_target != null and not enemy_visible and is_instance_valid(current_target):
				waypoint = last_known_enemy_position
				has_waypoint = true
			if enemy_visible and current_target != null:
				var distance := global_position.distance_to(current_target.global_position)
				if distance < RETREAT_DISTANCE and randf() < 0.02:
					_enter_state(BotState.RETREAT)
		BotState.ENGAGE:
			if not enemy_visible or current_target == null or not is_instance_valid(current_target):
				if state_timer <= 0.0:
					current_target = null
					_enter_state(BotState.SEEK_COVER)
			else:
				var distance := global_position.distance_to(current_target.global_position)
				if distance < RETREAT_DISTANCE and randf() < 0.015:
					_enter_state(BotState.RETREAT)
				elif state_timer <= 0.0 and randf() < 0.5:
					_enter_state(BotState.SEEK_COVER)
				_try_fire(distance)
		BotState.SEEK_COVER:
			if state_timer <= 0.0:
				_enter_state(BotState.ADVANCE if not enemy_visible else BotState.ENGAGE)
		BotState.RETREAT:
			if state_timer <= 0.0:
				_enter_state(BotState.SEEK_COVER)


func _enter_state(new_state: BotState) -> void:
	state = new_state
	match new_state:
		BotState.ENGAGE:
			state_timer = randf_range(2.0, 4.5)
			reaction_timer = params["reaction"] * randf_range(0.8, 1.3)
			fire_timer = maxf(fire_timer, params["reaction"])
			strafe_sign = 1.0 if randf() > 0.5 else -1.0
		BotState.SEEK_COVER:
			state_timer = randf_range(params["cover_time"].x, params["cover_time"].y)
			_pick_cover_point()
		BotState.RETREAT:
			state_timer = randf_range(1.5, 3.0)
			_pick_retreat_point()
		BotState.ADVANCE:
			state_timer = randf_range(2.0, 5.0)
			has_waypoint = false


func _pick_advance_or_cover_point(_enemy_visible: bool) -> void:
	if cover_points.size() > 0 and randf() < 0.6:
		_pick_cover_point()
	else:
		var arena_center := Vector3(randf_range(-12, 12), 0, randf_range(-12, 12))
		waypoint = arena_center
		has_waypoint = true


func _pick_cover_point() -> void:
	if cover_points.is_empty():
		return
	var best_point := Vector3.ZERO
	var best_score := -INF
	for point in cover_points:
		var distance_self := global_position.distance_to(point)
		if distance_self > 18.0:
			continue
		var threat_distance := 20.0
		if current_target != null and is_instance_valid(current_target):
			threat_distance = point.distance_to(current_target.global_position)
		if threat_distance < 5.0:
			continue
		var score := threat_distance - distance_self * 0.8 + randf_range(0, 3.0)
		if score > best_score:
			best_score = score
			best_point = point
	if best_score > -INF:
		waypoint = best_point
		has_waypoint = true


func _pick_retreat_point() -> void:
	if cover_points.is_empty():
		waypoint = global_position + Vector3(randf_range(-8, 8), 0, randf_range(-8, 8))
		has_waypoint = true
		return
	var threat := Vector3.ZERO
	if current_target != null and is_instance_valid(current_target):
		threat = current_target.global_position
	var best_point := Vector3.ZERO
	var best_distance := -1.0
	for point in cover_points:
		var distance := point.distance_to(threat)
		if distance > best_distance and global_position.distance_to(point) < 16.0:
			best_distance = distance
			best_point = point
	waypoint = best_point
	has_waypoint = true


func _move(delta: float) -> void:
	var desired := Vector3.ZERO
	var speed: float = BASE_SPEED * params["speed"]

	match state:
		BotState.ENGAGE:
			if current_target != null and is_instance_valid(current_target):
				_look_at_target(current_target.global_position)
				var to_target := current_target.global_position - global_position
				var flat := Vector3(to_target.x, 0, to_target.z)
				if flat.length() > 14.0 * params["aggression"] + 6.0:
					desired = flat.normalized()
				else:
					desired = Vector3(-flat.z, 0, flat.x).normalized() * strafe_sign
					speed *= 0.7
					if randf() < 0.01:
						strafe_sign = -strafe_sign
		BotState.ADVANCE, BotState.SEEK_COVER, BotState.RETREAT:
			if has_waypoint:
				var to_waypoint := waypoint - global_position
				to_waypoint.y = 0
				if to_waypoint.length() < 1.2:
					has_waypoint = false
				else:
					desired = to_waypoint.normalized()
					_look_at_target(global_position + desired)

	desired = _avoid_walls(desired)
	velocity.x = desired.x * speed
	velocity.z = desired.z * speed
	velocity.y -= GRAVITY * delta
	var before := global_position
	move_and_slide()
	var moved := Vector3(global_position.x - before.x, 0, global_position.z - before.z).length()
	if moved < speed * delta * 0.3 and desired.length() > 0.1:
		has_waypoint = false
	_animate(delta, moved / delta if delta > 0.0 else 0.0)


## Обход препятствий: три коротких луча-«уса» впереди бота.
func _avoid_walls(desired: Vector3) -> Vector3:
	if desired.length() < 0.05:
		return desired
	var origin := global_position + Vector3(0, 1.0, 0)
	if _ray_blocked(origin, desired):
		var left := desired.rotated(Vector3.UP, deg_to_rad(45))
		var right := desired.rotated(Vector3.UP, deg_to_rad(-45))
		if not _ray_blocked(origin, left):
			return left
		if not _ray_blocked(origin, right):
			return right
		var left_far := desired.rotated(Vector3.UP, deg_to_rad(90))
		if not _ray_blocked(origin, left_far):
			return left_far
		return -desired
	return desired


func _ray_blocked(origin: Vector3, direction: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction.normalized() * WALL_AVOID_DISTANCE)
	query.collision_mask = 1
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty()


func _look_at_target(target_position: Vector3) -> void:
	var flat_target := Vector3(target_position.x, global_position.y, target_position.z)
	if flat_target.distance_to(global_position) > 0.1:
		look_at(flat_target, Vector3.UP)


func _find_visible_enemy() -> Node3D:
	var enemies := _get_enemies()
	var best_enemy: Node3D = null
	var best_distance := SIGHT_RANGE
	var eye := global_position + Vector3(0, EYE_HEIGHT, 0)
	for enemy in enemies:
		if not is_instance_valid(enemy):
			continue
		var distance := global_position.distance_to(enemy.global_position)
		if distance > best_distance:
			continue
		var aim_point: Vector3 = enemy.global_position + Vector3(0, TARGET_HEIGHT, 0)
		if _has_line_of_sight(eye, aim_point):
			best_enemy = enemy
			best_distance = distance
	return best_enemy


func _get_enemies() -> Array:
	var result: Array = []
	if arena == null or not arena.has_method("get_living_actors"):
		return result
	var is_ffa: bool = arena.get("is_ffa") == true
	for actor: Node in arena.get_living_actors():
		if actor == self or not is_instance_valid(actor):
			continue
		var actor_team: Variant = actor.get("team_id")
		if is_ffa or (actor_team is int and actor_team != team_id):
			result.append(actor)
	return result


func _has_line_of_sight(eye: Vector3, aim_point: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(eye, aim_point)
	query.collision_mask = 1
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty()


func _try_fire(distance: float) -> void:
	if fire_timer > 0.0 or reaction_timer > 0.0:
		return
	if current_target == null or not is_instance_valid(current_target):
		return
	var target_body: Node3D = current_target
	var aim_point: Vector3 = target_body.global_position + Vector3(0, TARGET_HEIGHT, 0)
	if target_body is CharacterBody3D:
		var lead := (distance / PROJECTILE_SPEED) * 0.7
		aim_point += (target_body as CharacterBody3D).velocity * lead
	var origin := global_position + Vector3(0, EYE_HEIGHT, 0)
	var direction := (aim_point - origin).normalized()
	var error: float = params["aim_error"]
	direction = direction.rotated(Vector3.UP, randf_range(-error, error))
	direction = direction.rotated(global_transform.basis.x, randf_range(-error, error) * 0.5)

	var projectile := PaintProjectile.spawn(arena, origin + direction * 0.5, direction, PROJECTILE_SPEED, actor_color, self, team_id)
	projectile.setup_arena(arena)
	Audio.play_at("shoot", origin, 28.0, -8.0)
	fire_timer = randf_range(params["fire_interval"].x, params["fire_interval"].y)


## Если бот долго почти не смещается — сбрасывает решение и меняет направление.
func _update_stuck_tracker(delta: float) -> void:
	_stuck_timer += delta
	if _stuck_timer < 1.4:
		return
	var displacement := global_position.distance_to(_stuck_check_position)
	_stuck_timer = 0.0
	_stuck_check_position = global_position
	if displacement < 0.45:
		has_waypoint = false
		strafe_sign = -strafe_sign
		if state != BotState.ENGAGE:
			_enter_state(BotState.ADVANCE)


func _animate(delta: float, horizontal_speed: float) -> void:
	if anim_player != null:
		return
	_bob_time += delta * horizontal_speed * 2.0
	if visual_body != null:
		visual_body.position.y = 0.9 + absf(sin(_bob_time)) * 0.05
	if visual_head != null:
		visual_head.position.y = 1.63 + absf(sin(_bob_time)) * 0.05


func receive_paint_hit(mask_hit: bool, shooter: Node, paint_color: Color) -> void:
	if not alive:
		return
	hit_received.emit(mask_hit, shooter, paint_color)
	if state != BotState.RETREAT and randf() < 0.7:
		_enter_state(BotState.RETREAT)


func eliminate(shooter: Node) -> void:
	if not alive:
		return
	alive = false
	set_physics_process(false)
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	var hitbox := get_node_or_null("MaskHitbox") as Area3D
	if hitbox != null:
		hitbox.set_deferred("monitorable", false)
	if ally_marker != null:
		ally_marker.visible = false
	_play_elimination_fall()
	eliminated_by.emit(shooter)


## Сброс состояния падения перед респавном.
func reset_fall_state() -> void:
	_falling = false
	scale = Vector3.ONE
	collision_layer = 4
	collision_mask = 1
	var hitbox := get_node_or_null("MaskHitbox") as Area3D
	if hitbox != null:
		hitbox.monitorable = true


## Падение выбывшего бота: опрокидывание и исчезновение.
func _play_elimination_fall() -> void:
	if _falling:
		return
	_falling = true
	var tween := create_tween()
	tween.set_parallel(false)
	tween.tween_property(self, "rotation:x", deg_to_rad(-86.0), 0.45) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_interval(1.6)
	tween.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.4) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		if is_instance_valid(self):
			visible = false
	)
