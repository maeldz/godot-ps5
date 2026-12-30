# SPDX-License-Identifier: MIT
class_name Station
extends Node3D
## A spot on the island that shows off one thing the controller does. The world calls enter / exit
## as the robot walks in and out of `radius`, tick every frame while it is near, and use / leave
## for stations you step into (those take the controls and borrow the camera).

var world: Node            # world.gd
var title := ""
var radius := 3.0
var usable := false        # triangle steps in, circle steps out
var in_use := false


func robot() -> Robot:
	return world.robot


func is_near(p: Vector3) -> bool:
	var d := p - global_position
	return Vector2(d.x, d.z).length() < radius and absf(d.y) < 4.0


## Button hints while near: [[glyph, text], ...] (glyphs: hud.gd).
func prompt() -> Array:
	return [["triangle", title]] if usable else []


## Camera while in use (a transform in world space).
func view() -> Transform3D:
	return global_transform


func enter() -> void:
	pass


func exit() -> void:
	pass


func tick(_delta: float) -> void:
	pass


func use() -> void:
	in_use = true
	robot().frozen = true
	robot().visible = false # out of the camera's way
	world.cam.focus(view())
	Sfx.play("ui_open", -6.0)


func leave() -> void:
	in_use = false
	robot().frozen = false
	robot().visible = true
	world.cam.release()
	Sfx.play("ui_close", -6.0)


## Static collision for a mesh-sized box.
func solid(size: Vector3, at: Vector3, surface := "wood") -> StaticBody3D:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	b.position = at
	b.set_meta("surface", surface)
	add_child(b)
	return b
