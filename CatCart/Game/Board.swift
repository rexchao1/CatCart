import Foundation

// The puzzle itself, with no drawing in it: a grid of pieces, what a swap does,
// and everything that follows from it (matches, specials, falling, refilling).
// BoardScene asks this for the result of a move and then animates it.
//
// Rows count up from the bottom: row 0 is the bottom row.

enum Gem: Int, CaseIterable {
    case red, blue, yellow, green, purple
}

/// What a gem piece does when it is cleared.
enum Special: Equatable {
    case none
    /// Clears its whole row.
    case lineH
    /// Clears its whole column.
    case lineV
    /// Clears the 3×3 square around it.
    case bomb
}

enum Kind: Equatable {
    case gem(Gem, Special)
    /// The paw ball. Swap it with any piece to clear every piece of that color.
    case rainbow
    /// A cardboard box with this many hits left. It falls like a piece, cannot be
    /// swapped, and breaks when a match happens next to it.
    case box(Int)

    var gem: Gem? {
        if case let .gem(g, _) = self { return g }
        return nil
    }

    var special: Special {
        if case let .gem(_, s) = self { return s }
        return .none
    }

    var isSwappable: Bool {
        if case .box = self { return false }
        return true
    }

    /// A striped piece, a bomb, or the paw ball.
    var isPowered: Bool {
        switch self {
        case .rainbow: return true
        case let .gem(_, s): return s != .none
        case .box: return false
        }
    }
}

struct Piece: Equatable {
    let id: Int
    var kind: Kind
}

struct Pos: Hashable {
    var c: Int
    var r: Int

    func adjacent(_ o: Pos) -> Bool { abs(c - o.c) + abs(r - o.r) == 1 }
    var neighbors: [Pos] { [Pos(c: c + 1, r: r), Pos(c: c - 1, r: r), Pos(c: c, r: r + 1), Pos(c: c, r: r - 1)] }
}

enum GoalKind: Hashable {
    case gem(Gem)
    case ice
    case box
}

/// A blast the scene should draw: a beam across a row or column, a bomb ring,
/// or the paw ball zapping every piece of a color.
enum Blast {
    case row(Int, from: Pos)
    case column(Int, from: Pos)
    case square(center: Pos, radius: Int)
    case color(from: Pos, targets: [Pos])
    case everything(from: Pos)
}

/// One wave of a move: what was cleared, what got made, then what fell.
struct Wave {
    /// Pieces taken off the board, and where they were.
    var cleared: [(Pos, Piece)] = []
    /// Specials made by this wave's matches. The piece is new; it sits at the pos.
    var created: [(Pos, Piece)] = []
    var blasts: [Blast] = []
    /// Ice that cracked: where, and layers left (0 means gone).
    var ice: [(Pos, Int)] = []
    /// Boxes hit but not broken: their new state.
    var boxHits: [(Pos, Piece)] = []
    /// Pieces that slid down: id, from, to.
    var falls: [(Piece, Pos, Pos)] = []
    /// New pieces dropped in from above the board: piece, landing spot, and how
    /// many cells above the top it starts (so a column's new pieces stack up).
    var spawns: [(Piece, Pos, Int)] = []
    var points = 0
    /// 1 for the move's own match, 2 for the first cascade, and so on.
    var chain = 1
    /// The biggest single match in this wave, for the cat's reaction.
    var biggest = 0
    /// Matched positions (not blasts), for knocking boxes and for the cat to look at.
    var matched: Set<Pos> = []
}

struct MoveResult {
    var swapped: Bool
    var waves: [Wave]
    /// The board had no moves left and was shuffled: old pos -> new pos per piece.
    var shuffle: [(Piece, Pos, Pos)]?
}

struct RNG: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

final class Board {
    let cols: Int
    let rows: Int
    let colors: [Gem]
    private(set) var grid: [[Piece?]]
    /// Layers of ice under each cell.
    private(set) var ice: [[Int]]
    private var nextID = 1
    var rng: RNG

    init(level: Level) {
        cols = level.cols
        rows = level.rows
        colors = Array(Gem.allCases.prefix(level.colors))
        rng = RNG(seed: UInt64(level.number) &* 7919 &+ 17)
        grid = Array(repeating: Array(repeating: nil, count: level.rows), count: level.cols)
        ice = Array(repeating: Array(repeating: 0, count: level.rows), count: level.cols)
        for (p, layers) in level.ice where inBounds(p) { ice[p.c][p.r] = layers }
        for (p, hp) in level.boxes where inBounds(p) { grid[p.c][p.r] = make(.box(hp)) }
        fillFresh()
    }

    func inBounds(_ p: Pos) -> Bool { p.c >= 0 && p.c < cols && p.r >= 0 && p.r < rows }
    subscript(_ p: Pos) -> Piece? {
        get { inBounds(p) ? grid[p.c][p.r] : nil }
        set { grid[p.c][p.r] = newValue }
    }

    var allPositions: [Pos] {
        var out: [Pos] = []
        for c in 0..<cols { for r in 0..<rows { out.append(Pos(c: c, r: r)) } }
        return out
    }

    private func make(_ kind: Kind) -> Piece {
        defer { nextID += 1 }
        return Piece(id: nextID, kind: kind)
    }

    private func randomGem() -> Gem { colors[Int(rng.next() % UInt64(colors.count))] }

    /// Fills every empty cell with gems that make no match yet, and makes sure a
    /// move exists.
    private func fillFresh() {
        for _ in 0..<50 {
            for p in allPositions where self[p] == nil || self[p]?.kind.gem != nil {
                var g = randomGem()
                var tries = 0
                while wouldMatch(g, at: p) && tries < 20 { g = randomGem(); tries += 1 }
                self[p] = make(.gem(g, .none))
            }
            if findMove() != nil { return }
        }
    }

    /// Would gem g at p line up three, looking only left and down (filled so far).
    private func wouldMatch(_ g: Gem, at p: Pos) -> Bool {
        func gemAt(_ c: Int, _ r: Int) -> Gem? { self[Pos(c: c, r: r)]?.kind.gem }
        if p.c >= 2, gemAt(p.c - 1, p.r) == g, gemAt(p.c - 2, p.r) == g { return true }
        if p.r >= 2, gemAt(p.c, p.r - 1) == g, gemAt(p.c, p.r - 2) == g { return true }
        return false
    }

    // MARK: - Moves

    /// Tries to swap a and b. If it makes nothing, the board is left as it was
    /// and `swapped` is false.
    func swap(_ a: Pos, _ b: Pos) -> MoveResult {
        guard inBounds(a), inBounds(b), a.adjacent(b),
              let pa = self[a], let pb = self[b],
              pa.kind.isSwappable, pb.kind.isSwappable else {
            return MoveResult(swapped: false, waves: [])
        }
        var waves: [Wave] = []

        // Two powered pieces, or the paw ball with anything: a combo, no match needed.
        let combo = pa.kind == .rainbow || pb.kind == .rainbow || (pa.kind.isPowered && pb.kind.isPowered)
        if combo {
            self[a] = pb
            self[b] = pa
            var wave = Wave()
            let targets = comboTargets(moved: pa, to: b, other: pb, at: a, wave: &wave)
            resolve(clear: targets, into: &wave, protect: [])
            waves.append(wave)
        } else {
            self[a] = pb
            self[b] = pa
            let groups = findGroups()
            if groups.isEmpty {
                self[a] = pa
                self[b] = pb
                return MoveResult(swapped: false, waves: [])
            }
            var wave = Wave()
            matchAndClear(groups: groups, favor: [b, a], into: &wave)
            waves.append(wave)
        }

        // Cascades.
        var chain = 1
        while true {
            let groups = findGroups()
            if groups.isEmpty { break }
            chain += 1
            var wave = Wave()
            wave.chain = chain
            matchAndClear(groups: groups, favor: [], into: &wave)
            waves.append(wave)
            if chain > 60 { break }
        }

        var result = MoveResult(swapped: true, waves: waves)
        if findMove() == nil { result.shuffle = shuffle() }
        return result
    }

    /// What a combo swap clears. `moved` was at `at` and now sits at `to`.
    private func comboTargets(moved: Piece, to: Pos, other: Piece, at: Pos, wave: inout Wave) -> Set<Pos> {
        var out: Set<Pos> = [to, at]
        let k1 = moved.kind, k2 = other.kind
        // A paw ball used in a swap is spent here, so it doesn't fire again on its own.
        for p in [to, at] where self[p]?.kind == .rainbow {
            wave.cleared.append((p, self[p]!))
            self[p] = nil
        }
        // Paw ball and paw ball: the whole board.
        if k1 == .rainbow && k2 == .rainbow {
            wave.blasts.append(.everything(from: to))
            return Set(allPositions)
        }
        // Paw ball with a piece: every piece of that color. If that piece was a
        // special, every one of them becomes that special first.
        if k1 == .rainbow || k2 == .rainbow {
            let ballPos = k1 == .rainbow ? to : at
            let otherKind = k1 == .rainbow ? k2 : k1
            guard let g = otherKind.gem else { return out }
            let sp = otherKind.special
            var targets: [Pos] = []
            for p in allPositions where self[p]?.kind.gem == g {
                targets.append(p)
                if sp != .none, let piece = self[p] {
                    let s: Special = sp == .bomb ? .bomb : (Bool.random(using: &rng) ? .lineH : .lineV)
                    self[p] = Piece(id: piece.id, kind: .gem(g, s))
                }
            }
            wave.blasts.append(.color(from: ballPos, targets: targets))
            out.formUnion(targets)
            return out
        }
        // Two specials.
        let s1 = k1.special, s2 = k2.special
        let lines: Set<Special> = [.lineH, .lineV]
        // Neutralize both so they don't fire again on their own.
        if let g1 = k1.gem { self[to] = Piece(id: moved.id, kind: .gem(g1, .none)) }
        if let g2 = k2.gem { self[at] = Piece(id: other.id, kind: .gem(g2, .none)) }
        if lines.contains(s1) && lines.contains(s2) {
            wave.blasts.append(.row(to.r, from: to))
            wave.blasts.append(.column(to.c, from: to))
            out.formUnion(rowCells(to.r)); out.formUnion(colCells(to.c))
        } else if s1 == .bomb && s2 == .bomb {
            wave.blasts.append(.square(center: to, radius: 2))
            out.formUnion(square(to, 2))
        } else {
            // A bomb and a stripe: three rows and three columns.
            for d in -1...1 {
                if to.r + d >= 0 && to.r + d < rows {
                    wave.blasts.append(.row(to.r + d, from: to)); out.formUnion(rowCells(to.r + d))
                }
                if to.c + d >= 0 && to.c + d < cols {
                    wave.blasts.append(.column(to.c + d, from: to)); out.formUnion(colCells(to.c + d))
                }
            }
        }
        return out
    }

    private func rowCells(_ r: Int) -> [Pos] { (0..<cols).map { Pos(c: $0, r: r) } }
    private func colCells(_ c: Int) -> [Pos] { (0..<rows).map { Pos(c: c, r: $0) } }
    private func square(_ p: Pos, _ radius: Int) -> [Pos] {
        var out: [Pos] = []
        for dc in -radius...radius { for dr in -radius...radius {
            let q = Pos(c: p.c + dc, r: p.r + dr)
            if inBounds(q) { out.append(q) }
        } }
        return out
    }

    // MARK: - Matching

    /// A set of matched cells that touch, with the straight runs inside it.
    struct Group {
        var cells: Set<Pos>
        var runs: [(cells: [Pos], horizontal: Bool)]
        var gem: Gem
    }

    func findGroups() -> [Group] {
        var runs: [(cells: [Pos], horizontal: Bool, gem: Gem)] = []
        for r in 0..<rows {
            var c = 0
            while c < cols {
                guard let g = self[Pos(c: c, r: r)]?.kind.gem else { c += 1; continue }
                var e = c + 1
                while e < cols, self[Pos(c: e, r: r)]?.kind.gem == g { e += 1 }
                if e - c >= 3 { runs.append(((c..<e).map { Pos(c: $0, r: r) }, true, g)) }
                c = e
            }
        }
        for c in 0..<cols {
            var r = 0
            while r < rows {
                guard let g = self[Pos(c: c, r: r)]?.kind.gem else { r += 1; continue }
                var e = r + 1
                while e < rows, self[Pos(c: c, r: e)]?.kind.gem == g { e += 1 }
                if e - r >= 3 { runs.append(((r..<e).map { Pos(c: c, r: $0) }, false, g)) }
                r = e
            }
        }
        // Join runs of the same color that share a cell.
        var groups: [Group] = []
        for run in runs {
            let set = Set(run.cells)
            var merged = Group(cells: set, runs: [(run.cells, run.horizontal)], gem: run.gem)
            var keep: [Group] = []
            for g in groups {
                if g.gem == run.gem && !g.cells.isDisjoint(with: merged.cells) {
                    merged.cells.formUnion(g.cells)
                    merged.runs.append(contentsOf: g.runs)
                } else {
                    keep.append(g)
                }
            }
            keep.append(merged)
            groups = keep
        }
        return groups
    }

    /// Clears matched groups, makes specials from the big ones, then settles.
    /// `favor` is where a special should appear if it can (the swapped cells).
    private func matchAndClear(groups: [Group], favor: [Pos], into wave: inout Wave) {
        var clear: Set<Pos> = []
        var makes: [(Pos, Kind)] = []
        for g in groups {
            clear.formUnion(g.cells)
            wave.matched.formUnion(g.cells)
            wave.biggest = max(wave.biggest, g.cells.count)
            let longest = g.runs.map { $0.cells.count }.max() ?? 0
            let hasH = g.runs.contains { $0.horizontal }
            let hasV = g.runs.contains { !$0.horizontal }
            var kind: Kind?
            if longest >= 5 {
                kind = .rainbow
            } else if hasH && hasV {
                kind = .gem(g.gem, .bomb)
            } else if longest == 4 {
                kind = .gem(g.gem, hasH ? .lineH : .lineV)
            }
            guard let kind else { continue }
            var spot = favor.first { g.cells.contains($0) }
            if spot == nil, hasH && hasV {
                // The corner where the runs cross.
                let h = g.runs.filter { $0.horizontal }.flatMap { $0.cells }
                let v = g.runs.filter { !$0.horizontal }.flatMap { $0.cells }
                spot = Set(h).intersection(v).first
            }
            if spot == nil {
                let run = g.runs.max { $0.cells.count < $1.cells.count }!.cells
                spot = run[run.count / 2]
            }
            makes.append((spot!, kind))
        }
        // Knock boxes next to any match.
        for p in wave.matched {
            for n in p.neighbors where inBounds(n) {
                if case .box = self[n]?.kind { clear.insert(n) }
            }
        }
        let protect = Set(makes.map { $0.0 })
        resolve(clear: clear, into: &wave, protect: protect)
        for (p, kind) in makes {
            let piece = make(kind)
            self[p] = piece
            wave.created.append((p, piece))
        }
        wave.points += makes.count * 60
        settle(into: &wave)
    }

    /// Clears a set of cells. Specials caught in it fire too, spreading the set.
    /// Cells in `protect` are cleared now and get a new special right after.
    private func resolve(clear start: Set<Pos>, into wave: inout Wave, protect: Set<Pos>) {
        var queue = Array(start)
        var done: Set<Pos> = []
        while let p = queue.popLast() {
            guard !done.contains(p), inBounds(p) else { continue }
            done.insert(p)
            guard let piece = self[p] else { continue }
            if case let .box(hp) = piece.kind {
                if hp > 1 {
                    let hit = Piece(id: piece.id, kind: .box(hp - 1))
                    self[p] = hit
                    wave.boxHits.append((p, hit))
                } else {
                    self[p] = nil
                    wave.cleared.append((p, piece))
                    wave.points += 50
                }
                continue
            }
            self[p] = nil
            wave.cleared.append((p, piece))
            wave.points += 10 * wave.chain
            if ice[p.c][p.r] > 0 {
                ice[p.c][p.r] -= 1
                wave.ice.append((p, ice[p.c][p.r]))
            }
            // Fire specials caught in the clear.
            switch piece.kind {
            case let .gem(_, s):
                switch s {
                case .lineH:
                    wave.blasts.append(.row(p.r, from: p)); queue.append(contentsOf: rowCells(p.r))
                case .lineV:
                    wave.blasts.append(.column(p.c, from: p)); queue.append(contentsOf: colCells(p.c))
                case .bomb:
                    wave.blasts.append(.square(center: p, radius: 1)); queue.append(contentsOf: square(p, 1))
                case .none: break
                }
            case .rainbow:
                // Caught by a blast instead of swapped: it takes the most common color.
                var counts: [Gem: Int] = [:]
                for q in allPositions { if let g = self[q]?.kind.gem { counts[g, default: 0] += 1 } }
                if let g = counts.max(by: { $0.value < $1.value })?.key {
                    let targets = allPositions.filter { self[$0]?.kind.gem == g }
                    wave.blasts.append(.color(from: p, targets: targets))
                    queue.append(contentsOf: targets)
                }
            case .box: break
            }
        }
        _ = protect
    }

    /// Lets pieces fall into the gaps and drops new ones in from the top.
    private func settle(into wave: inout Wave) {
        for c in 0..<cols {
            var write = 0
            for r in 0..<rows {
                guard let piece = grid[c][r] else { continue }
                if r != write {
                    grid[c][write] = piece
                    grid[c][r] = nil
                    wave.falls.append((piece, Pos(c: c, r: r), Pos(c: c, r: write)))
                }
                write += 1
            }
            var stack = 0
            for r in write..<rows {
                let piece = make(.gem(randomGem(), .none))
                grid[c][r] = piece
                wave.spawns.append((piece, Pos(c: c, r: r), stack))
                stack += 1
            }
        }
    }

    // MARK: - Hints and shuffling

    /// A swap that does something, preferring the one that clears the most.
    func findMove() -> (Pos, Pos)? {
        var best: (Pos, Pos)?
        var bestScore = 0
        for p in allPositions {
            for q in [Pos(c: p.c + 1, r: p.r), Pos(c: p.c, r: p.r + 1)] where inBounds(q) {
                guard let a = self[p], let b = self[q], a.kind.isSwappable, b.kind.isSwappable else { continue }
                var score = 0
                if a.kind == .rainbow || b.kind == .rainbow || (a.kind.isPowered && b.kind.isPowered) {
                    score = 20
                } else {
                    self[p] = b; self[q] = a
                    score = lineLength(at: p) + lineLength(at: q)
                    self[p] = a; self[q] = b
                }
                if score > bestScore { bestScore = score; best = (p, q) }
            }
        }
        return best
    }

    /// How many cells a match through p would clear (0 if none).
    private func lineLength(at p: Pos) -> Int {
        guard let g = self[p]?.kind.gem else { return 0 }
        func run(_ dc: Int, _ dr: Int) -> Int {
            var n = 0
            var q = Pos(c: p.c + dc, r: p.r + dr)
            while self[q]?.kind.gem == g { n += 1; q = Pos(c: q.c + dc, r: q.r + dr) }
            return n
        }
        let h = run(1, 0) + run(-1, 0) + 1
        let v = run(0, 1) + run(0, -1) + 1
        return (h >= 3 ? h : 0) + (v >= 3 ? v : 0)
    }

    /// Mixes the pieces until there is a move and no ready-made match.
    func shuffle() -> [(Piece, Pos, Pos)] {
        let spots = allPositions.filter { self[$0]?.kind.isSwappable == true }
        let pieces = spots.compactMap { self[$0] }
        var order = Array(0..<pieces.count)
        for _ in 0..<200 {
            order.shuffle(using: &rng)
            for (i, p) in spots.enumerated() { self[p] = pieces[order[i]] }
            if findGroups().isEmpty && findMove() != nil { break }
        }
        var moves: [(Piece, Pos, Pos)] = []
        for (i, p) in spots.enumerated() {
            moves.append((pieces[order[i]], spots[order[i]], p))
        }
        return moves
    }

    /// Ends-of-level fireworks: turns a random plain gem into a striped one.
    func makeRandomStripe() -> (pos: Pos, old: Piece, new: Piece)? {
        let plain = allPositions.filter { if case .gem(_, .none) = self[$0]?.kind { return true }; return false }
        guard let p = plain.randomElement(using: &rng), let old = self[p], let g = old.kind.gem else { return nil }
        let piece = make(.gem(g, Bool.random(using: &rng) ? .lineH : .lineV))
        self[p] = piece
        return (p, old, piece)
    }

    /// Fires one special where it sits (the end-of-level fireworks), with cascades.
    func fire(at p: Pos) -> [Wave] {
        var wave = Wave()
        resolve(clear: [p], into: &wave, protect: [])
        settle(into: &wave)
        var waves = [wave]
        var chain = 1
        while true {
            let groups = findGroups()
            if groups.isEmpty { break }
            chain += 1
            var w = Wave()
            w.chain = chain
            matchAndClear(groups: groups, favor: [], into: &w)
            waves.append(w)
            if chain > 60 { break }
        }
        return waves
    }

    /// Any powered pieces still on the board.
    var poweredPositions: [Pos] { allPositions.filter { self[$0]?.kind.isPowered == true } }

    var iceLeft: Int { ice.joined().filter { $0 > 0 }.count }
}
