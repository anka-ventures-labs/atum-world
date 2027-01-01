# Session log

## 1 January 2027 · Walking around fixed objects

The streets module can steer a crowd around fixed furniture using the existing eight-metre grid. Positions and gait phases interpolate between checked steps. The cheap distance rejection in the check for other walkers applies to all crowds.

Godot 4.7.2 on an M2 ran the new test on an invented footway and an aisle. The old walker came 13 cm inside a post. After the change the closest clearance was 49 cm and the pair stayed at least 52 cm apart. Neither walked in the road. A walker turned back when the aisle closed. The streets test runner includes this case. The full engine suite remains unrun.

## 1 January 2027 · Parked cars after a jump

When the eye jumped more than 24 m while a long lane was half worked out, `streets/parked.gd` took the last lane off its new list instead of the one it had finished. That lane was never worked out, and the list of cars then asked for a row that was not there. It now takes off the lane it finished. *Novino* checks this on its own town in `tests/test_pavement.gd`. `tests/anka_street_life.gd` has a case for it that has not been run in this tree.
