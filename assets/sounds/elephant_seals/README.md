# Elephant seal calls

Open `sounds.json` and `sounds.bin` with [Bank](../../../addons/anka_world/audio/bank.gd).
Use `take("call")` for a single call or short series without an immediate repeat.
The four clips have 9.74 seconds of 22.05 kHz mono audio. Ship [the credits](CREDITS.md)
with them. No download happens at play time.

## Repacking

The recipe records the exact source URLs, their original SHA-256 digests, the
digests after decoding to PCM and every cut. Download the two original files to
a scratch folder as `903943.m4a` and `1746874.m4a` and check the original digests.
Use FFmpeg 7.1.5, NumPy, Python and Godot 4.7.2 from the root of Atum World.

```sh
bank=assets/sounds/elephant_seals
for id in 903943 1746874
do
  ffmpeg -nostdin -threads 1 -fflags +bitexact -i "$work/$id.m4a" \
    -bitexact -c:a pcm_s16le -map_metadata -1 "$work/$id.wav"
done
python3 tools/sound_bank.py "$bank/recipe.json" "$work" "$bank"
```

`sound_bank.py` verifies the WAV digests and calls `sound_pack.gd` for QOA.
The mixed level and the timing between calls are estimates. The recordings
do not identify the age or sex of individual callers.
