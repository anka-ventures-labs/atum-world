# __NAME__ · instructions for every session

This story game is built on Atum World. Read these before planning:

1. [atum/AGENTS.md](atum/AGENTS.md): standing rules.
2. [atum/GAME_PLAYBOOK.md](atum/GAME_PLAYBOOK.md): from one page of idea to a playable story game.
3. [atum/PLAYBOOK.md](atum/PLAYBOOK.md): shared systems and how places are built.
4. [README.md](README.md): how this story game is structured.

`atum/` and `game/addons/anka_world/` are pinned by `atum.lock.json`. Never edit them here; check with `python3 engine.py`.

## Checks before calling anything done

```sh
python3 engine.py
python3 atum/tools/story/check.py game/data/manifest.json --strict
GODOT=... python3 atum/tools/play/check.py tests/checks.json
```
