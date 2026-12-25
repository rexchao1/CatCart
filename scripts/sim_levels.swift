// Plays levels with a bot to check they are winnable by a casual player.
//
//   mkdir -p /tmp/sim && cp scripts/sim_levels.swift /tmp/sim/main.swift
//   swiftc -O CatCart/Game/Board.swift CatCart/Game/Levels.swift /tmp/sim/main.swift -o /tmp/sim/sim
//   /tmp/sim/sim [first] [last] [runs]
//
// (Copied to main.swift because Swift only allows top-level code in a file of that name.)
//
// The "random" bot picks any move that matches, like someone tapping the first
// match they see. It reports how often each level is won within its moves, and
// within its moves plus one free +5.

import Foundation

func validMoves(_ b: Board) -> [(Pos, Pos)] {
    var out: [(Pos, Pos)] = []
    for p in b.allPositions {
        for q in [Pos(c: p.c + 1, r: p.r), Pos(c: p.c, r: p.r + 1)] where b.inBounds(q) {
            out.append((p, q))
        }
    }
    return out
}

func play(_ level: Level, seed: UInt64, extra: Int) -> (won: Bool, used: Int) {
    let b = Board(level: level)
    b.rng = RNG(seed: seed)
    var left: [GoalKind: Int] = [:]
    for (k, n) in level.goals { left[k] = n }
    var used = 0
    var srng = RNG(seed: seed &* 31)
    while used < level.moves + extra {
        let all = validMoves(b).shuffled(using: &srng)
        var result: MoveResult?
        for (p, q) in all {
            let r = b.swap(p, q)
            if r.swapped { result = r; break }
        }
        guard let res = result else { break }
        used += 1
        for w in res.waves {
            for (_, piece) in w.cleared {
                switch piece.kind {
                case let .gem(g, _): if let v = left[.gem(g)] { left[.gem(g)] = max(0, v - 1) }
                case .box: if let v = left[.box] { left[.box] = max(0, v - 1) }
                default: break
                }
            }
            for (_, l) in w.ice where l == 0 { if let v = left[.ice] { left[.ice] = max(0, v - 1) } }
        }
        if left.values.allSatisfy({ $0 == 0 }) { return (true, used) }
    }
    return (false, used)
}

let args = CommandLine.arguments
let first = args.count > 1 ? Int(args[1])! : 1
let last = args.count > 2 ? Int(args[2])! : 30
let runs = args.count > 3 ? Int(args[3])! : 60
for n in first...last {
    let L = Level.make(n)
    var wins = 0, wins5 = 0, usedSum = 0
    for s in 0..<runs {
        let a = play(L, seed: UInt64(s * 977 + n), extra: 0)
        if a.won { wins += 1; usedSum += a.used }
        let b = play(L, seed: UInt64(s * 977 + n), extra: 5)
        if b.won { wins5 += 1 }
    }
    let avg = wins > 0 ? Double(usedSum) / Double(wins) : 0
    print(String(format: "level %3d  moves %2d  win %3.0f%%  win+5 %3.0f%%  avg used %4.1f  goals %@", n, L.moves,
                 100 * Double(wins) / Double(runs), 100 * Double(wins5) / Double(runs), avg,
                 L.goals.map { "\($0.0):\($0.1)" }.joined(separator: " ")))
}
