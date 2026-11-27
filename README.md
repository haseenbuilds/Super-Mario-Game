# Super Mario Engine — COAL Semester Project (EL2003)

A Super Mario style platformer written in **x86 Assembly (NASM)**, running in **16-bit real mode** as a `.COM` program in **DOSBox**.

---

## Group Members

| Member | Name | Roll No. | File |
|---|---|---|---|
| Member 1 | Haseen Ullah | 25F-0770 | `member1.asm` |
| Member 2 | Samreen Munawar | 25F-0772 | `member2.asm` |
| Member 3 | Aliha Iman | 25F-0567 | `member3.asm` |

---

## Division of Modules

### Member 1 — Haseen Ullah (25F-0770)
**Graphics, Data and Program Skeleton**
- **Module 1:** Data section (constants, variables, palette, strings, sprites, level map, enemy table) and the main loop
- **Module 2:** Video mode 13h, palette, `PutPixel`, `FillRect`, `DrawRectList`
- **Module 3:** Level map and tiles (`GetTile`, `SolidAt`, `DrawTile`, `DrawMap`, `ResetMap`)
- **Module 4:** Sprites (`DrawSprite` with clipping and mirroring)
- **Module 5:** Off-screen frame buffer (`ClearFrame`, `Present`)
- **Drawing the game world:** `DrawHero`, `DrawEntities`, `RenderGame`

### Member 2 — Samreen Munawar (25F-0772)
**Input, Timing, Physics, Collision and HUD**
- **Module 7:** Keyboard interrupt handler INT 09h (`kbisr`, `TestHit`, `SetState`)
- **Module 8:** Timer interrupt INT 08h at 30 Hz (`timerisr`, `HookInterrupts`, `UnhookInterrupts`)
- **Module 9:** Player movement and physics in 8.8 fixed point (acceleration, friction, running, jumping, gravity)
- **Module 10:** Collision detection (hitbox, tile collision, `RectOverlap`, coin/flag pickup, pit check, `Hurt`)
- **Module 13:** Score (`AddScore`, `ChainScore`), text, numbers and HUD (`DrawChar`, `DrawString`, `DrawNumber`, `DrawHUD`)

### Member 3 — Aliha Iman (25F-0567)
**Camera, Enemies, Blocks, Game States and Win/Lose**
- **Module 6:** Camera and scrolling (`UpdateCamera`)
- **Module 11:** Enemies and shells (Goomba, Koopa, shell kick/slide, stomping, enemy interaction)
- **Module 12:** Blocks, coins and power-ups (`HitBlock`, `SpawnMushroom`, `AddCoin`)
- **Module 14:** Game states and screens (title menu, playing, pause, life lost, game over, level complete)
- **Module 15:** Win, lose and restart (`StartDeath`, `StartWin`, `st_win`, `ResetLevel`, `NewGame`)

---

## Files

| File | Purpose |
|---|---|
| `mario.asm` | Main file — includes the three member files in order |
| `member1.asm` | Member 1 code (contains `[org 0x0100]`, must be included first) |
| `member2.asm` | Member 2 code |
| `member3.asm` | Member 3 code |

---

## How to Build and Run

1. Put `mario.asm`, `member1.asm`, `member2.asm`, `member3.asm` and `nasm.exe` in one folder.
2. Open DOSBox and run:
```
mount c c:\Super-Mario-Game
c:
nasm mario.asm -f bin -o mario.com
mario.com
```

---

## Controls

| Key | Action |
|---|---|
| Left / Right Arrow | Move |
| Left Shift (hold) | Run |
| Space | Jump (hold for a higher jump) |
| P | Pause / Resume |
| Esc | Back to title screen (exit from title) |
| Up / Down + Enter | Select menu option |

## Debug Keys

| Key | Effect |
|---|---|
| F1 | Set time to 5 seconds |
| F2 | Set coins to 99 |
| F3 | Become Super Mario |

---

## Features
- VGA mode 13h graphics with a custom 16-colour palette and double buffering
- Custom keyboard (INT 09h) and timer (INT 08h) interrupt handlers
- Smooth fixed-point physics: acceleration, friction, running, variable jump height
- Side-scrolling camera
- Goombas, Koopas, kickable shells, stomp chain scoring and 1-UPs
- Brick, coin and mushroom blocks; Small and Super Mario
- HUD with score, coins, world, time, lives and hearts
- Title menu, pause, life lost, game over and level complete screens
- Flag pole finish with height-based points and time bonus
