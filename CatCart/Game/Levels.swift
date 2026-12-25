import Foundation

// Every level. The first twelve teach one idea at a time; after that they are
// made from the level number, so there is always a next one.
//
// Moves are generous on purpose (see docs/prd.md, "Never stuck"): a player who
// just taps any match should usually win, and running out only offers five
// more moves for free. scripts/sim_levels.swift plays them with a bot that
// picks random moves; keep its win rate high when you change these numbers.

enum Tip {
    case firstMatch, four, five, ice, boxes
}

struct Level {
    let number: Int
    var cols = 6
    var rows = 7
    var colors = 4
    var moves = 20
    var goals: [(GoalKind, Int)] = []
    var ice: [(Pos, Int)] = []
    var boxes: [(Pos, Int)] = []
    var tip: Tip?

    /// Which of the four seasons this level is painted in. Ten levels each.
    var season: Season { Season.allCases[((number - 1) / 10) % Season.allCases.count] }

    static func make(_ n: Int) -> Level {
        var L = Level(number: n)
        func rect(_ c0: Int, _ r0: Int, _ c1: Int, _ r1: Int, _ v: Int) -> [(Pos, Int)] {
            var out: [(Pos, Int)] = []
            for c in c0...c1 { for r in r0...r1 { out.append((Pos(c: c, r: r), v)) } }
            return out
        }
        switch n {
        case 1:
            L.goals = [(.gem(.red), 10)]; L.moves = 20; L.tip = .firstMatch
        case 2:
            L.goals = [(.gem(.blue), 12), (.gem(.yellow), 12)]; L.moves = 22
        case 3:
            L.goals = [(.gem(.green), 20)]; L.moves = 22; L.tip = .four
        case 4:
            L.goals = [(.gem(.red), 15), (.gem(.purple), 15)]; L.colors = 5; L.moves = 26; L.tip = .five
        case 5:
            L.ice = rect(1, 2, 4, 3, 1); L.goals = [(.ice, 8)]; L.moves = 24; L.tip = .ice
        case 6:
            L.colors = 5; L.goals = [(.gem(.blue), 18), (.gem(.green), 18)]; L.moves = 28
        case 7:
            L.boxes = [Pos(c: 1, r: 3), Pos(c: 2, r: 3), Pos(c: 3, r: 3), Pos(c: 4, r: 3)].map { ($0, 1) }
            L.goals = [(.box, 4)]; L.moves = 20; L.tip = .boxes
        case 8:
            L.colors = 5; L.ice = rect(0, 2, 5, 3, 1)
            L.goals = [(.ice, 12), (.gem(.yellow), 15)]; L.moves = 36
        case 9:
            L.colors = 5
            L.boxes = rect(0, 2, 5, 2, 1)
            L.goals = [(.box, 6), (.gem(.red), 15)]; L.moves = 28
        case 10:
            L.colors = 5; L.ice = rect(1, 1, 4, 4, 1)
            L.goals = [(.ice, 16)]; L.moves = 36
        case 11:
            L.colors = 5; L.goals = [(.gem(.purple), 25), (.gem(.green), 25)]; L.moves = 34
        case 12:
            L.colors = 5; L.ice = rect(1, 2, 4, 4, 2)
            L.goals = [(.ice, 12)]; L.moves = 38
        default:
            L = generated(n)
        }
        return L
    }

    /// Levels past the hand-made ones. Each picks one of a few recipes from the
    /// level number, so neighbors feel different, and grows slowly.
    private static func generated(_ n: Int) -> Level {
        var L = Level(number: n)
        var rng = RNG(seed: UInt64(n) &* 104729)
        func pick<T>(_ a: [T]) -> T { a[Int(rng.next() % UInt64(a.count))] }
        L.colors = 5
        let grow = min(1.0, Double(n - 12) / 60)          // 0 at level 13, 1 by level 72
        let gems = Gem.allCases.shuffled(using: &rng)
        switch n % 4 {
        case 0:
            // Two colors.
            let each = 18 + Int(grow * 12)
            L.goals = [(.gem(gems[0]), each), (.gem(gems[1]), each)]
            L.moves = 26 + Int(grow * 6)
        case 1:
            // Ice across the bottom, one or two layers.
            let rowsUp = 1 + Int(rng.next() % 2) + (grow > 0.5 ? 1 : 0)
            let layers = grow > 0.3 && rng.next() % 2 == 0 ? 2 : 1
            for c in 0..<L.cols { for r in 2..<(2 + rowsUp) { L.ice.append((Pos(c: c, r: r), layers)) } }
            L.goals = [(.ice, L.ice.count)]
            L.moves = 26 + rowsUp * 5 + (layers - 1) * 10
        case 2:
            // Boxes in a band, plus a color.
            let row = 2 + Int(rng.next() % 3)
            let hp = grow > 0.4 && rng.next() % 2 == 0 ? 2 : 1
            for c in 0..<L.cols where pick([true, true, false]) { L.boxes.append((Pos(c: c, r: row), hp)) }
            if L.boxes.count < 3 { L.boxes = (1...4).map { (Pos(c: $0, r: row), hp) } }
            let each = 15 + Int(grow * 10)
            L.goals = [(.box, L.boxes.count), (.gem(gems[0]), each)]
            L.moves = 24 + L.boxes.count * (hp + 1) / 2 + Int(grow * 4)
        default:
            // Three colors.
            let each = 14 + Int(grow * 8)
            L.goals = [(.gem(gems[0]), each), (.gem(gems[1]), each), (.gem(gems[2]), each)]
            L.moves = 28 + Int(grow * 6)
        }
        return L
    }
}

enum Season: Int, CaseIterable {
    case spring, summer, autumn, winter
}
