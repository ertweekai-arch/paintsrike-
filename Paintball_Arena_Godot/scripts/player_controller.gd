class_name PlayerController
extends CharacterBody3D
## Игрок от первого лица: движение, обзор, стрельба краской,
## боезапас и перезарядка.

signal ammo_changed(current: int, reserve: int)
signal reload_progress(value: float)
signal hit_received(mask_hit: bool, shooter: Node, paint_color: Color)
signal eliminated_by(shooter: Node)
signal footstep_played
signal shot_fired

const WALK_SPEED := 5.6
const SPRINT_SPEED := 8.4
const JUMP_VELOCITY := 6.2
const GRAVITY := 22.0
const FIRE_COOLDOWN := 0.26
const MAGAZINE_SIZE := 20
const START_RESERVE := 160
const RELOAD_TIME := 2.2
const LOOK_SENSITIVITY := 0.0022

var team_id: int = GameConfig.TEAM_BLUE
var player_color := Color.CYAN
var arena: Node3D = null
var alive := true
var infinite_reserve := false
var input_enabled := true

var camera: Camera3D
var _ammo := MAGAZINE_SIZE
var _reserve := START_RESERVE
var _fire_timer := 0.0
var _reload_timer := 0.0
var _reloading := false
var _footstep_timer := 0.0
var shots_fired := 0
var _marker: Node3D
var _recoil := 0.0
var _bob := 0.0


func _ready() -> void:
	set_meta("actor", self)
	collision_layer = 4
	collision_mask = 1
	_build_body()
	_build_camera()
	_build_hitbox()
	_emit_ammo()


func _build_body() -> void:
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.8
	collision.shape = capsule
	collision.position.y = 0.9
	add_child(collision)


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.position = Vector3(0, 1.58, 0)
	camera.current = true
	camera.fov = 78
	add_child(camera)
	_build_viewmodel()


func _build_viewmodel() -> void:
	var marker := Node3D.new()
	marker.name = "Marker"
	marker.position = Vector3(0.28, -0.22, -0.45)
	camera.add_child(marker)
	_marker = marker

	var body_mesh := MeshInstance3D.new()
	var body_cylinder := CylinderMesh.new()
	body_cylinder.top_radius = 0.035
	body_cylinder.bottom_radius = 0.045
	body_cylinder.height = 0.42
	body_mesh.mesh = body_cylinder
	body_mesh.rotation_degrees = Vector3(90, 0, 0)
	var body_material := StandardMaterial3D.new()
	body_material.albedo_color = Color(0.16, 0.18, 0.2)
	body_material.metallic = 0.4
	body_material.roughness = 0.5
	body_mesh.mesh.surface_set_material(0, body_material)
	marker.add_child(body_mesh)

	var barrel := MeshInstance3D.new()
	var barrel_cylinder := CylinderMesh.new()
	barrel_cylinder.top_radius = 0.018
	barrel_cylinder.bottom_radius = 0.02
	barrel_cylinder.height = 0.3
	barrel.mesh = barrel_cylinder
	barrel.rotation_degrees = Vector3(90, 0, 0)
	barrel.position = Vector3(0, 0, -0.32)
	var barrel_material := StandardMaterial3D.new()
	barrel_material.albedo_color = Color(0.28, 0.3, 0.34)
	barrel_material.metallic = 0.6
	barrel.mesh.surface_set_material(0, barrel_material)
	marker.add_child(barrel)

	var hopper := MeshInstance3D.new()
	var hopper_sphere := SphereMesh.new()
	hopper_sphere.radius = 0.06
	hopper_sphere.height = 0.12
	hopper.mesh = hopper_sphere
	hopper.position = Vector3(0, 0.09, 0.04)
	var hopper_material := StandardMaterial3D.new()
	hopper_material.albedo_color = player_color
	hopper_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hopper_material.albedo_color.a = 0.85
	marker.add_child(hopper)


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


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or not alive:
		return
	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * LOOK_SENSITIVITY * Settings.mouse_sensitivity)
		camera.rotate_x(-event.relative.y * LOOK_SENSITIVITY * Settings.mouse_sensitivity)
		camera.rotation.x = clampf(camera.rotation.x, deg_to_rad(-83), deg_to_rad(83))
	elif event.is_action_pressed("fire"):
		try_fire()


func _physics_process(delta: float) -> void:
	_fire_timer = maxf(0.0, _fire_timer - delta)
	if _reloading:
		_reload_timer -= delta
		reload_progress.emit(1.0 - _reload_timer / RELOAD_TIME)
		if _reload_timer <= 0.0:
			_finish_reload()

	if not alive or not input_enabled:
		velocity.x = 0
		velocity.z = 0
		if alive:
			_apply_gravity(delta)
			move_and_slide()
		return

	_move(delta)
	if Input.is_action_pressed("fire"):
		try_fire()
	if Input.is_action_just_pressed("reload"):
		start_reload()
	_animate_viewmodel(delta)


func _animate_viewmodel(delta: float) -> void:
	_recoil = maxf(0.0, _recoil - delta * 7.0)
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	_bob += delta * horizontal_speed * 1.8
	if _marker != null:
		_marker.position = Vector3(0.28, -0.22 + sin(_bob) * 0.009, -0.45 + _recoil * 0.07)
		_marker.rotation.x = _recoil * 0.14


func _move(delta: float) -> void:
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (global_transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	var speed := SPRINT_SPEED if Input.is_action_pressed("sprint") else WALK_SPEED
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	_apply_gravity(delta)

	var was_on_floor := is_on_floor()
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	move_and_slide()

	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	if was_on_floor and horizontal_speed > 1.0:
		_footstep_timer -= delta * horizontal_speed
		if _footstep_timer <= 0.0:
			_footstep_timer = 3.4
			footstep_played.emit()


func _apply_gravity(delta: float) -> void:
	velocity.y -= GRAVITY * delta


func try_fire() -> void:
	if not alive or not input_enabled:
		return
	if _reloading or _fire_timer > 0.0:
		return
	if _ammo <= 0:
		Audio.play("empty", -4.0)
		start_reload()
		return
	_ammo -= 1
	_fire_timer = FIRE_COOLDOWN
	shots_fired += 1
	_recoil = 1.0
	_emit_ammo()
	shot_fired.emit()

	var muzzle := camera.global_position + (-camera.global_transform.basis.z) * 0.7
	var direction := -camera.global_transform.basis.z
	PaintEffects.spawn_muzzle_flash(arena if arena != null else self, muzzle, direction)
	Audio.play("shoot", -2.0, 0.08)
	if arena != null:
		var projectile := PaintProjectile.spawn(arena, muzzle, direction, 46.0, player_color, self, team_id)
		projectile.setup_arena(arena)


func start_reload() -> void:
	if _reloading or _ammo >= MAGAZINE_SIZE or (not infinite_reserve and _reserve <= 0):
		return
	_reloading = true
	_reload_timer = RELOAD_TIME
	Audio.play("reload", -2.0)
	reload_progress.emit(0.0)


## Пополнение запаса с станции боезапаса.
func add_reserve_ammo(amount: int) -> void:
	if infinite_reserve:
		return
	_reserve += amount
	_emit_ammo()


func _finish_reload() -> void:
	_reloading = false
	var needed := MAGAZINE_SIZE - _ammo
	if infinite_reserve:
		_ammo = MAGAZINE_SIZE
	else:
		var taken := mini(needed, _reserve)
		_ammo += taken
		_reserve -= taken
	_emit_ammo()
	reload_progress.emit(1.0)


func _emit_ammo() -> void:
	ammo_changed.emit(_ammo, _reserve if not infinite_reserve else -1)


func is_reloading() -> bool:
	return _reloading


func receive_paint_hit(mask_hit: bool, shooter: Node, paint_color: Color) -> void:
	if not alive:
		return
	hit_received.emit(mask_hit, shooter, paint_color)


func eliminate(shooter: Node) -> void:
	if not alive:
		return
	alive = false
	input_enabled = false
	eliminated_by.emit(shooter)
