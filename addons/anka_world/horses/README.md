# Horses and riding

Procedural horses, mules and oxen (`horse.gd`, `stride.gd`, `coats.gd`), numeric-input riding (`mount.gd`), rider seat contacts and live reins (`rider.gd`, `reins.gd`), hitched carts (`cart.gd`) and road companions (`troop.gd`). Metres, seconds, radians, Y up, forward `-Z`.

```gdscript
const Horse := preload("res://addons/anka_world/horses/horse.gd")
const Mount := preload("res://addons/anka_world/horses/mount.gd")
const Rider := preload("res://addons/anka_world/horses/rider.gd")
const Reins := preload("res://addons/anka_world/horses/reins.gd")

var mount := Mount.new()
add_child(mount)
mount.setup("courier", 7, ground) # optional walking/ground.gd or physics world
mount.put(Vector3.ZERO, 0.0)
mount.on_hoof = func(_foot: int, at: Vector3, hard: float): play_hoof(at, hard)

var rider := Rider.new(mount, person)
rider.mount(-1.0) # climb on from the left side; rider.dismount() gets off anywhere
var reins := Reins.new(mount.body, person)
add_child(reins)

func _physics_process(dt: float) -> void:
	mount.drive(dt, go, turn, spur) # plain numbers: go [-1,1], turn [-1,1], spur [0,1]
	rider.step(dt)                  # updates mount/dismount clock, person.global_transform, person.step(dt)
	reins.update()                  # stretches leather reins from rider hands to bit rings
```

Details on cost, limits and testing are updated as each piece lands.
