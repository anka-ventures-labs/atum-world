# Remote stretch retry · 28 December 2026

The headless browser fixture delivered a valid JSON file for a stretch that could not be built. Before the fix the reader removed the route entry but left the download marked ready. A second request never reached the loader.

`tests/anka_browser.gd` now checks that both a rejected neighbour and an unsuccessful direct start release the stage and allow a fresh request for the same path. Both checks passed. The local road failure path remains separate.
