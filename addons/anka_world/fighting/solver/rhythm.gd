extends RefCounted
## The small movement of somebody who stands on guard and waits: the weight goes from one foot to the other, the
## trunk turns a little against the hips, the hands drift, a heel comes off the ground.
##
## Thirteen numbers for each of 30 rows a second, in a loop of 7.6 s: hips x y z in metres, turn of the pelvis, lean,
## turn and tilt of the chest in radians, height and depth of the right and of the left hand in metres, lift of the
## right and of the left toes in radians.
##
## Estimated, not measured: sums of sines that fit the loop a whole number of times, with sizes chosen by eye for a
## boxer at rest (the hips sway under a centimetre, the chest turns under two degrees). A table taken from a recording
## can be put in its place with use().
const RATE := 30.0
const LOOP_S := 7.6
const CHANNELS := 13
## For each channel three waves: turns in one loop, size, and where in its turn it starts.
const WAVES := [
	[2.0, 0.0078, 0.00, 5.0, 0.0017, 1.30, 9.0, 0.0006, 2.10],
	[4.0, 0.0041, 0.60, 6.0, 0.0016, 2.40, 11.0, 0.0005, 0.30],
	[1.0, 0.0052, 1.10, 3.0, 0.0031, 0.20, 7.0, 0.0009, 3.00],
	[2.0, 0.031, 0.45, 3.0, 0.009, 2.00, 7.0, 0.003, 1.00],
	[4.0, 0.011, 1.90, 1.0, 0.006, 0.70, 9.0, 0.002, 2.60],
	[2.0, 0.027, 3.40, 5.0, 0.008, 0.90, 8.0, 0.003, 1.70],
	[2.0, 0.013, 0.25, 4.0, 0.004, 2.80, 9.0, 0.002, 0.50],
	[3.0, 0.0058, 0.80, 5.0, 0.0024, 2.20, 10.0, 0.0008, 1.40],
	[2.0, 0.0047, 2.60, 7.0, 0.0019, 0.40, 11.0, 0.0007, 2.90],
	[3.0, 0.0052, 2.30, 4.0, 0.0027, 0.10, 10.0, 0.0008, 3.30],
	[1.0, 0.0061, 0.90, 6.0, 0.0022, 1.80, 9.0, 0.0007, 0.20],
	[2.0, 0.014, 1.57, 6.0, 0.004, 0.60, 0.0, 0.0, 0.0],
	[2.0, 0.014, 4.71, 6.0, 0.004, 3.70, 0.0, 0.0, 0.0],
]

static var _keys := PackedFloat32Array()
static var _rows := 0
static var _rate := RATE


## The table, built once: rows of CHANNELS numbers.
static func keys() -> PackedFloat32Array:
	if _rows == 0:
		_rate = RATE
		_rows = roundi(RATE * LOOP_S)
		_keys.resize(_rows * CHANNELS)
		for row in _rows:
			var turn := TAU * float(row) / float(_rows)
			for c in CHANNELS:
				var wave: Array = WAVES[c]
				_keys[row * CHANNELS + c] = float(wave[1]) * sin(turn * float(wave[0]) + float(wave[2])) + float(wave[4]) * sin(turn * float(wave[3]) + float(wave[5])) + float(wave[7]) * sin(turn * float(wave[6]) + float(wave[8]))
	return _keys


## Puts another table in place of the estimated one, for everybody: rows of CHANNELS numbers that loop, and how many
## rows it has for a second. An empty table brings the estimated one back.
static func use(table: PackedFloat32Array, rate := RATE) -> bool:
	if table.is_empty():
		_rows = 0
		keys()
		return true
	if table.size() % CHANNELS != 0 or table.size() < CHANNELS * 2 or rate <= 0.0: return false
	_keys = table.duplicate()
	_rows = int(table.size() / float(CHANNELS))
	_rate = rate
	return true


## Fills `out`, which has CHANNELS places, for a time in seconds. Nothing is made.
static func sample(time: float, out: PackedFloat32Array) -> void:
	if _rows == 0: keys()
	var f := fposmod(time * _rate, float(_rows))
	var i := mini(floori(f), _rows - 1)
	var frac := f - float(i)
	var a := i * CHANNELS
	var b := ((i + 1) % _rows) * CHANNELS
	for c in CHANNELS:
		out[c] = lerpf(_keys[a + c], _keys[b + c], frac)
