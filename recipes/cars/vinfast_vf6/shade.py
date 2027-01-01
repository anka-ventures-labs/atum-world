"""Legacy VF 6 shade.sh entry point. New builds use ATUM_OCCLUSION=cpu."""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "tools"))
from vehicles.occlude_cpu import main


if __name__ == "__main__":
    main(*sys.argv[sys.argv.index("--") + 1:])
