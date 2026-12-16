class_name PaintProjectile
extends Node3D
## Цветной шар для пейнтбола: полёт с гравитацией, проверка столкновений
## лучом между кадрами, попадания по маске (Area3D) и по корпусу.

const GRAVITY := 14.0
const DEFAULT_LIFETIME := 5.0

var velocity := Vector3.ZERO
var color := Color.MAGENTA
var shooter: Node = null
var shooter_team: int = -1
var lifetime := DEFAULT_LIFETIME
var amount_scale := 1.0

var _arena: Node3D = null


static func spawn(arena: Node3D, start: Vector3, direction: Vector3, speed: float,
		paint_color: Color, from_shooter: Node, team: int) -> PaintProjectile:
	var projectile := PaintProjectile.new()
	projectile.velocity = direction.normalized() * speed
	projectile.color = paint_color
	projectile.shooter = from_shooter
	projectile.shooter_team = team
	arena.add_child(projectile)
	projectile.global_position = start
	return projectile


func setup_arena(arena: Node3D) -> void:
	_arena = arena


func _ready() -> void:
	var orb := MeshInstance3D.new()
	orb.name = "Orb"
	var sphere := SphereMesh.new()
	sphere.radius = 0.11
	sphere.height = 0.22
	orb.mesh = sphere
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color * 0.35
	material.roughness = 0.25
	orb.mesh.surface_set_material(0, material)
	add_child(orb)


func _physics_process(delta: float) -> void:
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return

	velocity.y -= GRAVITY * delta
	var old_position := global_position
	var new_position := old_position + velocity * delta

	var query := PhysicsRayQueryParameters3D.create(old_position, new_position)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	query.collision_mask = 0xFFFFFFFF
	query.exclude = _excluded_rids()

	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		global_position = new_position
		return

	var collider: Object = hit.collider
	if collider is Area3D and collider.has_meta("actor"):
		var target: Node = collider.get_meta("actor")
		_apply_hit(target, hit.position, hit.normal, true)
	elif collider is CharacterBody3D and collider.has_meta("actor"):
		var target_body: Node = collider.get_meta("actor")
		_apply_hit(target_body, hit.position, hit.normal, false)
	else:
		PaintEffects.spawn_splash(_arena if _arena != null else get_parent(),
			hit.position, hit.normal, color, amount_scale)
		PaintEffects.spawn_paint_mark(_arena if _arena != null else get_parent(),
			hit.position, hit.normal, color)
		Audio.play_at("hit_splat", hit.position, 25.0, -6.0)
	queue_free()


func _excluded_rids() -> Array[RID]:
	var excluded: Array[RID] = []
	if shooter != null and is_instance_valid(shooter) and shooter is PhysicsBody3D:
		excluded.append((shooter as PhysicsBody3D).get_rid())
	return excluded


func _apply_hit(target: Node, point: Vector3, normal: Vector3, mask_hit: bool) -> void:
	var safe_shooter: Node = null
	if shooter != null and is_instance_valid(shooter):
		safe_shooter = shooter
	if target.has_method("receive_paint_hit"):
		target.receive_paint_hit(mask_hit, safe_shooter, color)
	PaintEffects.spawn_splash(_arena if _arena != null else get_parent(),
		point, normal, color, amount_scale)
