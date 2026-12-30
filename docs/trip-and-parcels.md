# Trip and parcel review · 28 December 2026

The headless trip fixture left a charger 50 m short of a pay boundary. Simulating 100 m reported the whole distance while recording none of it and paying nothing. The first nonzero vehicle displacement now disconnects power before accounting for distance. Walking still leaves the parked vehicle connected. A frame longer than the remaining charge gets extra clock time only while connected. Day rollover uses a quotient and remainder.

Godot keeps the index of a mounted pack after its file goes away. Two overlays for one folder also used the same temporary file. The browser fixture now reads different strings from both layers and drops and requests a third pack again. Both failures reproduced before the fix. Each folder and proof pair has its own backing file. After dropping a folder, ask for the same parcel again before using its files. The game must check readiness with `Later.whole` since a directory listing alone can outlive the bytes.

Godot 4.7.2 passed `tests/anka_trip.gd` (60 checks) and `tests/anka_browser.gd` headlessly. A browser export still needs a return trip after the change is pinned.
