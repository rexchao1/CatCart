import SwiftUI

// The SwiftUI layer over the game: the home screen and the cards that pop up.
// Everything is big: buttons at least 64 points tall, text at least 20 points,
// strong contrast. Colors: lacquer red, gold, cream, and warm brown.

enum Palette {
    static let red = Color(UIColor(hex: 0xC8202E))
    static let redLight = Color(UIColor(hex: 0xEE5A4A))
    static let gold = Color(UIColor(hex: 0xF2C14E))
    static let goldDeep = Color(UIColor(hex: 0xC98A3D))
    static let cream = Color(UIColor(hex: 0xFFF8EC))
    static let brown = Color(UIColor(hex: 0x6B3A1F))
    static let green = Color(UIColor(hex: 0x2EAF4F))
}

func rounded(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
    .system(size: size, weight: weight, design: .rounded)
}

struct RootView: View {
    @StateObject private var game = GameController()
    @ObservedObject private var store = Store.shared

    var body: some View {
        ZStack {
            GameHost(controller: game)
                .ignoresSafeArea()
            if game.screen == .home && game.overlay == .none {
                HomeView(game: game)
                    .transition(.opacity)
            }
            overlay
        }
        .animation(.easeInOut(duration: 0.3), value: game.screen)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
    }

    @ViewBuilder private var overlay: some View {
        switch game.overlay {
        case .none:
            EmptyView()
        case .pause:
            Dimmed { PauseCard(game: game) }
        case let .win(level, stars, score):
            WinCard(game: game, level: level, stars: stars, score: score)
                .transition(.opacity)
        case .outOfMoves:
            Dimmed { OutOfMovesCard(game: game) }
        case .settings:
            Dimmed { SettingsCard(game: game) }
        }
    }
}

// MARK: - Home

struct HomeView: View {
    @ObservedObject var game: GameController
    @ObservedObject private var store = Store.shared
    @State private var bob = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                StarCount(count: store.totalStars)
                Spacer()
                RoundIcon(system: "gearshape.fill") { game.openSettings() }
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)

            Image(uiImage: Label.image(tr("喵喵消消乐", "喵喵消消樂", "Meow Match"), size: store.lang == .en ? 52 : 58,
                                       color: .white, stroke: UIColor(hex: 0xA3151F), strokeWidth: 0.2, shadow: true))
                .scaleEffect(bob ? 1.02 : 0.98)
                .padding(.top, 6)
            Text(tr("陪猫咪玩一会儿吧", "陪貓咪玩一會兒吧", "Play a while with your cat"))
                .font(rounded(22, .bold))
                .foregroundStyle(Palette.brown)
                .padding(.horizontal, 16).padding(.vertical, 6)
                .background(Capsule().fill(Palette.cream.opacity(0.85)))

            Spacer()

            // The cat sits here (her SceneKit view is under this layer).
            HStack(spacing: 14) {
                ArrowButton(left: true) { game.pickCat(-1) }
                Text(store.cat.name)
                    .font(rounded(30))
                    .foregroundStyle(Palette.brown)
                    .frame(minWidth: 120)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Palette.cream).shadow(color: .black.opacity(0.15), radius: 4, y: 2))
                ArrowButton(left: false) { game.pickCat(1) }
            }
            .padding(.bottom, 18)

            Text(Level.make(store.level).season.name)
                .font(rounded(20, .bold))
                .foregroundStyle(Palette.brown.opacity(0.8))
                .padding(.bottom, 10)

            BigButton(title: tr("开始 · 第 \(store.level) 关", "開始 · 第 \(store.level) 關", "Play · Level \(store.level)"),
                      icon: "pawprint.fill") { game.play() }
                .padding(.horizontal, 28)
                .padding(.bottom, 24)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { bob = true }
        }
    }
}

struct StarCount: View {
    let count: Int
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "star.fill").foregroundStyle(Palette.gold)
                .shadow(color: Palette.goldDeep, radius: 0, x: 0, y: 2)
            Text("\(count)").foregroundStyle(Palette.brown)
        }
        .font(rounded(26))
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(Capsule().fill(Palette.cream).shadow(color: .black.opacity(0.15), radius: 4, y: 2))
    }
}

// MARK: - Cards

struct Dimmed<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            content
                .padding(.horizontal, 22)
                .transition(.scale(scale: 0.85).combined(with: .opacity))
        }
    }
}

struct Card<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 18) {
            Text(title)
                .font(rounded(34))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    LinearGradient(colors: [Palette.redLight, Palette.red], startPoint: .top, endPoint: .bottom)
                )
            content
                .padding(.horizontal, 22)
                .padding(.bottom, 24)
        }
        .background(Palette.cream)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(Palette.gold, lineWidth: 5))
        .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
    }
}

struct PauseCard: View {
    @ObservedObject var game: GameController
    var body: some View {
        Card(title: tr("休息一下", "休息一下", "Paused")) {
            VStack(spacing: 14) {
                BigButton(title: tr("继续玩", "繼續玩", "Keep playing"), icon: "play.fill") { game.resume() }
                SoftButton(title: tr("重新开始", "重新開始", "Start over"), icon: "arrow.counterclockwise") { game.replay() }
                SoftButton(title: tr("设置", "設置", "Settings"), icon: "gearshape.fill") { game.openSettings() }
                SoftButton(title: tr("回主页", "回主頁", "Home"), icon: "house.fill") { game.home() }
            }
        }
    }
}

struct OutOfMovesCard: View {
    @ObservedObject var game: GameController
    var body: some View {
        Card(title: tr("还差一点点！", "還差一點點！", "So close!")) {
            VStack(spacing: 16) {
                Text(tr("步数用完了。还剩：", "步數用完了。還剩：", "Out of moves. Still to go:"))
                    .font(rounded(24, .bold))
                    .foregroundStyle(Palette.brown)
                HStack(spacing: 18) {
                    ForEach(Array(game.openGoals.enumerated()), id: \.offset) { _, g in
                        HStack(spacing: 6) {
                            Image(uiImage: PieceArt.goalImage(g.0, size: 54))
                                .resizable().frame(width: 54, height: 54)
                            Text("\(g.1)").font(rounded(32)).foregroundStyle(Palette.brown)
                        }
                    }
                }
                BigButton(title: tr("再给 5 步（免费）", "再給 5 步（免費）", "5 more moves (free)"), icon: "plus.circle.fill") { game.moreMoves() }
                SoftButton(title: tr("重新开始", "重新開始", "Start over"), icon: "arrow.counterclockwise") { game.replay() }
                SoftButton(title: tr("回主页", "回主頁", "Home"), icon: "house.fill") { game.home() }
            }
        }
    }
}

struct WinCard: View {
    @ObservedObject var game: GameController
    let level: Int
    let stars: Int
    let score: Int
    @State private var shown = 0

    var body: some View {
        ZStack {
            VStack {
                Spacer()
                Card(title: tr("第 \(level) 关 过关啦！", "第 \(level) 關 過關啦！", "Level \(level) clear!")) {
                    VStack(spacing: 16) {
                        HStack(spacing: 10) {
                            ForEach(0..<3) { i in
                                Image(systemName: "star.fill")
                                    .font(.system(size: i == 1 ? 70 : 56))
                                    .foregroundStyle(i < shown ? Palette.gold : Color.gray.opacity(0.25))
                                    .shadow(color: i < shown ? Palette.goldDeep : .clear, radius: 0, x: 0, y: 3)
                                    .scaleEffect(i < shown ? 1 : 0.8)
                                    .offset(y: i == 1 ? -10 : 0)
                            }
                        }
                        Text(tr("得分 \(score)", "得分 \(score)", "Score \(score)"))
                            .font(rounded(28))
                            .foregroundStyle(Palette.brown)
                        BigButton(title: tr("下一关", "下一關", "Next level"), icon: "arrow.right.circle.fill") { game.next() }
                        SoftButton(title: tr("回主页", "回主頁", "Home"), icon: "house.fill") { game.home() }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 30)
            }
        }
        .onAppear {
            for i in 0..<stars {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35 + Double(i) * 0.35) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) { shown = i + 1 }
                    Sound.shared.note(10 + i * 2, volume: 0.9)
                    Sound.shared.tap(light: false)
                }
            }
            let words = [tr("不错！", "不錯！", "Nice!"), tr("真棒！", "真棒！", "Great!"), tr("太厉害了！三颗星！", "太厲害了！三顆星！", "Amazing! Three stars!")]
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4 + Double(stars) * 0.35) {
                Sound.shared.say(words[max(0, min(2, stars - 1))])
            }
        }
    }
}

struct SettingsCard: View {
    @ObservedObject var game: GameController
    @ObservedObject private var store = Store.shared

    var body: some View {
        Card(title: tr("设置", "設置", "Settings")) {
            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    ForEach(Lang.allCases, id: \.self) { l in
                        Button {
                            store.lang = l
                            Sound.shared.tap()
                        } label: {
                            Text(l.label)
                                .font(rounded(19, .bold))
                                .minimumScaleFactor(0.7)
                                .lineLimit(1)
                                .foregroundStyle(store.lang == l ? .white : Palette.brown)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(RoundedRectangle(cornerRadius: 16).fill(store.lang == l ? Palette.red : Color.white))
                                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.goldDeep, lineWidth: 2))
                        }
                    }
                }
                ToggleRow(title: tr("音乐", "音樂", "Music"), icon: "music.note", on: $store.music)
                ToggleRow(title: tr("音效", "音效", "Sounds"), icon: "speaker.wave.2.fill", on: $store.sfx)
                ToggleRow(title: tr("语音鼓励", "語音鼓勵", "Spoken cheers"), icon: "bubble.left.fill", on: $store.voice)
                ToggleRow(title: tr("震动", "震動", "Vibration"), icon: "iphone.radiowaves.left.and.right", on: $store.haptics)
                BigButton(title: tr("好了", "好了", "Done"), icon: "checkmark.circle.fill") { game.closeSettings() }
            }
        }
    }
}

struct ToggleRow: View {
    let title: String
    let icon: String
    @Binding var on: Bool
    var body: some View {
        Button {
            on.toggle()
            Sound.shared.tap()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 24, weight: .bold)).frame(width: 34)
                Text(title).font(rounded(24, .bold))
                Spacer()
                ZStack(alignment: on ? .trailing : .leading) {
                    Capsule().fill(on ? Palette.green : Color.gray.opacity(0.4)).frame(width: 76, height: 42)
                    Circle().fill(.white).frame(width: 36, height: 36).padding(3).shadow(radius: 1)
                }
                .animation(.spring(response: 0.25), value: on)
            }
            .foregroundStyle(Palette.brown)
            .padding(.horizontal, 16)
            .frame(minHeight: 60)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.white))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Buttons

struct BigButton: View {
    let title: String
    let icon: String
    let action: () -> Void
    var body: some View {
        Button {
            action()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 30, weight: .bold))
                Text(title).font(rounded(32)).minimumScaleFactor(0.6).lineLimit(1)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 76)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(LinearGradient(colors: [Palette.redLight, Palette.red], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Color(UIColor(hex: 0x7A0E1E)), radius: 0, x: 0, y: 6)
            )
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Palette.gold, lineWidth: 4))
        }
        .buttonStyle(PressStyle())
    }
}

struct SoftButton: View {
    let title: String
    let icon: String
    let action: () -> Void
    var body: some View {
        Button {
            Sound.shared.tap()
            action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 22, weight: .bold))
                Text(title).font(rounded(24, .bold))
            }
            .foregroundStyle(Palette.brown)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white)
                .shadow(color: Palette.goldDeep.opacity(0.6), radius: 0, x: 0, y: 4))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Palette.goldDeep, lineWidth: 2.5))
        }
        .buttonStyle(PressStyle())
    }
}

struct RoundIcon: View {
    let system: String
    let action: () -> Void
    var body: some View {
        Button {
            Sound.shared.tap()
            action()
        } label: {
            Image(systemName: system)
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(Palette.brown)
                .frame(width: 60, height: 60)
                .background(Circle().fill(Palette.cream).shadow(color: .black.opacity(0.2), radius: 4, y: 2))
                .overlay(Circle().stroke(Palette.goldDeep, lineWidth: 3))
        }
        .buttonStyle(PressStyle())
    }
}

struct ArrowButton: View {
    let left: Bool
    let action: () -> Void
    var body: some View {
        Button {
            Sound.shared.tap()
            action()
        } label: {
            Image(systemName: left ? "chevron.left" : "chevron.right")
                .font(.system(size: 28, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(Circle().fill(Palette.red).shadow(color: Color(UIColor(hex: 0x7A0E1E)), radius: 0, x: 0, y: 4))
                .overlay(Circle().stroke(Palette.gold, lineWidth: 3))
        }
        .buttonStyle(PressStyle())
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
