extends SceneTree
# No external assets. An arriving actor must share the standing visitor's feet, heading, presence and collision.
const Visitors := preload("res://addons/anka_world/people/visitors.gd")
const People := preload("res://addons/anka_world/people/people.gd")
const Ground := preload("res://addons/anka_world/walking/ground.gd")
const SHELF := "res://assets/people/lookout"

var failed := false


class Player extends Node3D:
	var walks := true
	var floor_at: Callable
	var group: String
	var base: String
	var snaps := 0

	func mingle(action: String, start: String) -> void:
		group = action
		base = start

	func snap() -> void:
		snaps += 1


class Company:
	signal ready
	var count := 0
	var forgotten := 0

	func forget() -> void:
		forgotten += 1

	func offers(id: String) -> bool:
		return id == "guest"

	func prepare(_look: Dictionary) -> void:
		await ready

	func person(_look: Dictionary) -> Player:
		count += 1
		return Player.new()


class NewCompany extends Company:
	func spawn(look: Dictionary) -> People.Controller:
		var figure := person(look)
		figure.walks = false
		return People.Controller.new(figure)


func check(ok: bool, what: String) -> void:
	if ok: return
	failed = true
	push_error(what)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var book := People.new("res://no-library-installed")
	book.looks["old"] = {"body": "gone", "feet": "shoe"}
	check(not book.offers("absent") and not book.offers("old"), "An old manifest offers a missing body")
	var ids := People._inventory({"body": "unit", "feet": "boots", "wear": ["watch"], "hair": "short"})
	check(ids.body == "body.unit" and ids.feet == "garment.boots.unit" and ids.pieces.watch == "piece.watch.unit" and ids.hair == "hair.short.unit" and ids.clips == "clips.f", "Look and assembly disagree")
	var floor := Ground.new()
	floor.floors = [{"min_x": -10, "max_x": 10, "min_z": -10, "max_z": 10, "y": 2.5}]
	var rows := [
		{"who": "f08", "at": [1, 2], "yaw": 0.3, "like": "old"},
		{"who": "m04", "at": [2, 2], "yaw": 1.0, "like": "guest", "group": "talk"}]
	var set_ := Visitors.new()
	var company := Company.new()
	var room := Node3D.new()
	room.position.y = 5
	root.add_child(room)
	room.add_child(set_)
	set_.set_down(rows, SHELF, floor, book)
	check(not set_.loading and floor.blocks.size() == 2, "No library should still give two visitors")
	set_.set_down(rows, SHELF, floor, company)
	var one := set_.people[1]
	var plain := one.mesh
	var eye := one.position + Vector3.UP
	set_.step(0.2, eye + Vector3.RIGHT * 90)
	check(not set_.loading and not company.count, "Distant crowd triggered loads")
	set_.step(0.2, eye)
	check(set_.loading and one.mesh != null and one.get_child_count() == 0, "A hole while loading")
	company.ready.emit()
	check(not set_.loading and one.get_child_count() == 1 and set_.people[0].get_child_count() == 0, "Wrong person dressed")
	if failed:
		room.free()
		quit(1)
		return
	var actor: Player = one.get_child(0)
	set_.step(0.1, eye)
	check(actor.visible and actor.process_mode == Node.PROCESS_MODE_INHERIT and one.mesh == null and floor.blocks.size() == 2, "Two bodies or two blocks")
	check(actor.group == "talk" and actor.base == "Listen" and not actor.walks, "Visitor walks away, or in the wrong group")
	check(actor.global_position == one.global_position and actor.global_basis.z.is_equal_approx(-one.global_basis.z), "Actor faces backwards")
	check(is_equal_approx(actor.floor_at.call(actor.global_position), 7.5) and is_equal_approx(actor.floor_at.call(Vector3(15, 0, 0)), 7.5), "Local floor was used as a world height, or no floor")
	set_.step(0.1, eye + Vector3.RIGHT * 31)
	check(actor.visible and actor.snaps == 1, "Flicker on the way out")
	set_.step(0.1, eye + Vector3.RIGHT * 40)
	check(not actor.visible and actor.process_mode == Node.PROCESS_MODE_DISABLED and one.mesh == plain, "Far actor still drawn or animated")
	set_.step(0.1, eye + Vector3.RIGHT * 31)
	check(not actor.visible, "Flicker on the way in")
	set_.step(0.1, eye)
	set_.send(one, false)
	set_.step(0.1, eye)
	check(not actor.visible and floor.blocks.size() == 1, "A person sent away remained")
	set_.send(one, true)
	set_.step(0.1, eye)
	check(actor.visible and floor.blocks.size() == 2, "A person did not return")
	set_.here = false
	check(not actor.visible and floor.blocks.is_empty(), "Group disappearance left a detailed person behind")
	set_.here = true
	set_.people[0].free()
	set_.step(0.1, eye)
	check(actor.visible and floor.blocks.size() == 1, "Deleting a neighbour displaced an actor")
	actor.free()
	set_.step(0.1, eye)
	check(one.mesh == plain, "Freeing the actor left an invisible block")
	set_.step(0.2, eye + Vector3.RIGHT * 125)
	check(set_._close.is_empty() and company.forgotten == 1, "Remote group kept resources")
	set_.set_down(rows, SHELF, floor, company)
	set_.step(0.2, eye)
	set_.set_down(rows, SHELF, floor)
	company.ready.emit()
	check(not set_.loading and company.count == 2 and set_.people[1].get_child_count() == 0, "A late actor turned up in a new group")
	check(company.forgotten == 2, "A cancelled wardrobe kept its resources")
	var start := company.forgotten
	set_.set_down(rows, SHELF, floor, company)
	set_.step(0.2, eye)
	company.ready.emit()
	set_.people[1].free()
	set_.step(0.2, eye)
	check(company.forgotten == start + 1 and floor.blocks.size() == 1, "Removing the last dressed visitor left resources behind")
	start = company.forgotten
	set_.set_down(rows, SHELF, floor, company)
	set_.step(0.2, eye)
	set_.people[1].free()
	company.ready.emit()
	set_.tidy()
	check(company.forgotten == start + 1 and set_._close.is_empty(), "Removing a visitor while loading left resources behind")
	start = company.forgotten
	set_.set_down(rows, SHELF, floor, company)
	set_.step(0.2, eye)
	company.ready.emit()
	set_.set_down(rows, SHELF, floor)
	check(company.forgotten == start + 1, "Replacing visitors kept the old wardrobe")
	var fresh := NewCompany.new()
	set_.set_down(rows, SHELF, floor, fresh)
	one = set_.people[1]
	set_.step(0.2, eye)
	fresh.ready.emit()
	set_.step(0.2, eye)
	var person := one.get_child(0) as People.Controller
	check(person != null, "A library with spawn still took the old path")
	if person:
		var figure: Player = person.figure
		check(person.global_transform.is_equal_approx(one.global_transform), "Visitor turned the new root")
		check(figure.group == "talk" and figure.base == "Listen" and figure.snaps == 1, "Figure did not join the conversation")
		check(is_equal_approx(figure.floor_at.call(figure.global_position), 7.5), "Figure lost its floor")
		set_.step(0.1, eye + Vector3.RIGHT * 40)
		check(not figure.is_visible_in_tree() and not figure.can_process(), "Hidden figure still active")
		set_.step(0.1, eye)
		check(figure.is_visible_in_tree() and figure.can_process() and figure.snaps == 2, "Figure did not resume")
	room.free()
	check(floor.blocks.is_empty(), "Block left after departure")
	if not failed: print("ANKA CAST OK: pending, close and far, one block, directions, floor, departure and cancellation")
	quit(1 if failed else 0)
