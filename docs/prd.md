# 喵喵消消乐 · Meow Match — PRD

Read this before changing look, feel, art, or mechanics. Code follows it. If a request fights a rule here, ask.

Owner: Rex. Player: his grandma. A gift, not a store product.

Bundle `com.rexchao.catcart` (kept from the old game, so it installs over it). Home-screen name 喵喵消消乐. iPhone, portrait.

## Why the game changed (2026-12-25)

The first game, Cat Cart, was an endless runner: coyotes came at the cat and you swiped to jump them. Rex's grandma couldn't see the coyotes in time and couldn't react fast enough, so she couldn't play it. Rex asked for the game to be fully rethought for her, keeping only the cat. Everything else (the runner, the cart, coyotes, wet food, worlds) is gone. It is in git history before this change if it's ever wanted.

## Who it is for

An older Chinese woman. Assume:

- Weak eyesight. Small things, thin lines, and low contrast are invisible to her.
- Slow reactions. Anything timed is unfair.
- Fiddly gestures are hard. A tap is easy; a precise swipe is not.
- Chinese first. Reads Chinese; the phone's voice can read to her.
- Familiar with 开心消消乐-style games, which are hugely popular with older players in China. A match-three is a game she already knows how to play.

## The game

A calm match-three puzzle. Swap two neighboring pieces to line up three or more of the same kind; they clear and new ones fall in. Each level has a goal (collect so many of a piece, break the ice, open the boxes) and a number of moves.

A 3D cat sits on a red silk cushion above the board and keeps her company: she watches where you play, blinks slowly, cheers at big matches, hops when you win, and purrs (with hearts) when you tap her.

### Rules that make it hers. Do not break these.

1. **Nothing is timed.** No clocks, no countdowns, no "hurry." The board waits forever.
2. **Never stuck.** Running out of moves offers 5 more moves, free, as many times as she likes. There is no lives system, no energy, no paywall, no ads.
3. **Tap to swap.** Tap a piece, then tap its neighbor. Swiping works too, but nothing requires it. A wrong swap just slides back; it costs nothing.
4. **Help is always there.** A big 提示 (hint) button shows a move with a hand. If she waits a few seconds, the hint shows by itself (4 s on the first levels, 8 s after).
5. **Big and clear.** Six columns by seven rows, about 60-point cells on an iPhone 17 Pro. Pieces differ by both color and shape (red heart, blue fish, yellow star, green leaf, purple paw), drawn with thick dark outlines, so she can tell them apart even if colors blur. Text is at least about 20 points, usually 24–40.
6. **Unhurried motion.** Swaps, clears, and falls take 0.2–0.4 s each, slow enough to follow.
7. **Say it out loud.** The phone's voice reads the level goal at the start and praises good moves (好！真棒！太厉害了！). It can be turned off.
8. **Gentle difficulty.** Moves are generous. `scripts/sim_levels.swift` plays every level with a bot that picks random matches; keep its win rate near 90% or better on early levels and about 75%+ later, before the free extra moves.

### Pieces and specials

- Match 4 in a line → a striped piece that clears its row (horizontal match) or column (vertical).
- Match an L or T → a glowing bomb that clears the 3×3 around it.
- Match 5 in a line → the rainbow paw ball. Swap it with any piece to clear every piece of that kind.
- Swapping two specials together makes a bigger blast.
- Ice sits under pieces; match on top to crack it (one or two layers). Cardboard boxes (with a cat's ears peeking out) fall like pieces, can't be swapped, and open when a match happens next to them.

### Levels

The first twelve teach one idea at a time, each with a one-line tip under the board: matching, striped pieces, the paw ball, ice, boxes. After that levels are generated from the level number from four recipes (two colors, ice, boxes plus a color, three colors) and grow slowly; there is always a next level. Stars: three if she wins with 35% of moves left, two at 15%, one otherwise, and one if she used free moves. Leftover moves turn into striped pieces that go off as fireworks at the end.

Progress, stars, settings, and the chosen cat are saved on the phone.

## Look

Warm, festive, soft: the feel of a Chinese New Year card, not a neon casino. Lacquer red and gold for buttons and cards, cream panels, warm brown text.

Four seasons, ten levels each, cycling: spring cherry blossoms, summer lotus pond with willow, autumn moon with maples and geese, winter plum blossoms with red 福 lanterns. Each is an ink-wash landscape painted in code (`Backdrop.swift`) with drifting petals, fireflies, leaves, or snow.

All art is drawn in code at launch: the pieces (`PieceArt.swift`, system symbols filled like glossy candy), the board, the scenery, the icons. No image files except the app icon, which `scripts/make_icon.swift` renders from the real 3D cat.

## The cat

The lilac British Shorthair kitten from the old game: round face, golden eyes, orange collar with a bell, shell fur. Her model and the five others (Bean the tabby, Ginger, Tux 警长, Miso the Siamese, Fluffy the Maine Coon) are the committed `CatCart/Models/cat_*.scn`; the home screen's arrows switch between them, with Chinese names. `CatStage.swift` only moves her parts (head, ears, eyes, tail); her shape comes from the Blender pipeline in `AGENTS.md`.

## Sound

Made in code (`Sound.swift`), no audio files: plucked-string notes on the Chinese pentatonic scale for matches (a cascade climbs the scale), a quiet looping pentatonic melody, a bell for specials, a purr for petting. Plays through the silent switch on purpose, so she hears it. Music, sounds, voice, and vibration each have a switch in Settings.

## Languages

简体中文 (default), 繁體中文 (default if the phone is set to Traditional Chinese), and English, switchable in Settings. Every string goes through `tr(简, 繁, English)`.

## Out of scope

Timers, lives, energy, purchases, ads, accounts, leaderboards, notifications, and anything that needs the network.
