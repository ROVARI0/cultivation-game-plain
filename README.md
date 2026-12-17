# Sunlit Meadow

Extract the entire project4 folder. With LÖVE 11.5 installed, drag project4 onto love.exe or run `love .` inside project4. This is a complete source project. The LÖVE runtime is separate.

The default 1280 × 720 window is the preview framing. The opening clearing is fixed, with seeded groves continuing beyond it. The map uses flat grass everywhere. The original terrain art is included for future use.

- WASD or arrows lift the character and glide. Release to land.
- Levitation follows normal ground collision. Use Space to jump.
- Right mouse button performs Sky Punch
- F1 toggles controls and diagnostics
- F5 saves
- F6 returns to the opening clearing
- Escape exits

The meadow uses version 15 save slots and leaves older worlds intact. Position and seed are saved on exit.

For automated checks on Linux or macOS run `sh tests/run.sh` with love on PATH. Set LOVE_BIN to the full executable path if needed.
