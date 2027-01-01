# Session log

## 1 January 2027 · Walking around fixed objects

The streets module can steer a crowd around fixed furniture using the existing eight-metre grid. Positions and gait phases interpolate between checked steps. The cheap distance rejection in the check for other walkers applies to all crowds.

Godot 4.7.2 on an M2 ran the new test on an invented footway and an aisle. The old walker came 13 cm inside a post. After the change the closest clearance was 49 cm and the pair stayed at least 52 cm apart. Neither walked in the road. A walker turned back when the aisle closed. The streets test runner includes this case. The full engine suite remains unrun.
