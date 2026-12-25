# 喵喵消消乐 · Meow Match

iPhone portrait match-three puzzle, made for Rex's grandma (older, weak eyesight, slow reactions, reads Chinese). SwiftUI shell, SpriteKit board, SceneKit cat. The repo and bundle are still called Cat Cart, after the runner game this replaced.

Before you change look, feel, mechanics, or difficulty, read `docs/prd.md`. That file is the product. Its "Rules that make it hers" (nothing timed, never stuck, tap to swap, hints, big and clear, spoken praise) are locked; if a request fights them, ask.

## Code map

All game code is in `CatCart/Game/`:

- `Board.swift`: the puzzle rules, no drawing. A swap returns waves (clears, specials made, falls, spawns) for the scene to animate.
- `Levels.swift`: the hand-made first twelve levels and the generator after them.
- `BoardScene.swift`: the play screen in SpriteKit: scenery, HUD, board, input, animation, hints, the win fireworks.
- `CatStage.swift`: the 3D cat on her cushion and her reactions.
- `GameController.swift` and `Screens.swift`: screen flow and the SwiftUI home screen and cards.
- `PieceArt.swift`, `Backdrop.swift`, `Label.swift`: all art and text drawn in code.
- `Sound.swift`: synthesized sounds and music, and the spoken praise.
- `Store.swift`: saved progress and settings, `tr()` for the three languages, and `Dev` test switches.

## Difficulty

After changing `Board.swift` or `Levels.swift`, run the level bot and keep the win rates in `docs/prd.md` (rule 8):

    mkdir -p /tmp/sim && cp scripts/sim_levels.swift /tmp/sim/main.swift
    swiftc -O CatCart/Game/Board.swift CatCart/Game/Levels.swift /tmp/sim/main.swift -o /tmp/sim/sim && /tmp/sim/sim 1 60 80

## Testing in the simulator

Set these in the environment or with `xcrun simctl spawn <udid> defaults write com.rexchao.catcart <KEY> ...`: `CATCART_PLAY` (bool, skip the home screen), `CATCART_LEVEL` (int, start level), `CATCART_AUTOPLAY` (bool, the game plays its own hinted moves), `CATCART_MOVES` (int, override the move count, to reach the out-of-moves card). Delete them afterwards, or the phone keeps starting there.

## Kitten asset

The kitten's source is `art/models/kitten/cat.blend`, built by `scripts/blender/make_kitten_v4.py`. After changing her, run `scripts/build_kitten.sh`, then `swift scripts/check_game_art.swift`. Her fur is shell fur built into `cat_kitten.scn` by `scripts/build_kitten.swift`; `docs/plans/kitten-blender-study.md` explains it. `CatStage.swift` needs her parts named `head`, `earL`, `earR`, `eyeL`, `eyeR`, `tail`, `tailTip`.

The other cats come from the same script with `--breed` (settings in `BREEDS` at its top). Their sources are `art/models/cats/BREED.blend`; `scripts/build_kitten.sh BREED` builds `CatCart/Models/cat_BREED.scn`. Changing the script's shared shape means rebuilding all of them. Spare kitten studies live in `art/options`.

Xcode builds use the committed `.scn` files; Blender is not needed for a normal build. The app icon is rendered from her model by `swift scripts/make_icon.swift`.

## Building without a Mac

`.github/workflows/mac-build.yml` builds the app on a GitHub Mac for every push to a `claude/**` branch, plays it in the iPhone simulator, and commits screenshots (home, a level start, autoplay mid-level, the win card, the out-of-moves card, each season) to `ci-shots/`, and any compile errors to `ci-shots/build-errors.txt`. If a Blender source or export script is newer than its built `.scn`, it re-exports the cats first with the `bpy` Python module.
