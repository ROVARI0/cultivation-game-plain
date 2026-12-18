# Project 4 — Sunlit Meadow v4

Extract the ZIP and open the project4 folder containing main.lua with LÖVE 11.5. From its parent directory run `love project4`. The engine is installed separately.

Use WASD or the arrow keys to move, Space to float or land, and right-click for Sky Punch. F5 saves. F6 returns to the starting clearing.

The meadow uses a single ground sheet at assets/terrains/land/meadow.png. Its 16 by 16 grid holds 256 adjoining 112 by 56 diamonds. Tile indices follow map coordinates so the pattern continues across chunk boundaries. Small green and gold flecks are part of the ground texture.

Standalone grass clumps and single flowers, including the spiral bloom, have been removed. The three-flower clusters are passable. The rock piles and stump block their base tile. The character sprites, tree artwork, shadows, and camera carry over from v3.
