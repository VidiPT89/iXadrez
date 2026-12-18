import SwiftUI

/// The Play tab: pick up the unfinished game or start a new one, with today's training one tap away.
struct HomeView: View {
    @ObservedObject var loc = Loc.shared
    @ObservedObject var training = TrainingStore.shared
    @ObservedObject var coach = CoachStore.shared
    @AppStorage("xadrez-bot-wins") private var botWins = 0
    @AppStorage("xadrez-bot-losses") private var botLosses = 0
    @AppStorage("xadrez-bot-draws") private var botDraws = 0
    @Environment(\.horizontalSizeClass) private var sizeClass

    private enum Setup: String, Identifiable {
        case bot, local
        var id: String { rawValue }
    }
    @State private var setup: Setup? = nil
    @State private var saved: SavedGame? = nil
    @State private var savedPieces: [PieceInstance] = []

    var onStart1v1: (ClockSetting) -> Void
    var onStartBot: (BotDifficulty, PieceColor, ClockSetting) -> Void
    var onContinue: (SavedGame) -> Void
    var onOpenTraining: () -> Void
    var onOpenMultiplayer: () -> Void
    var onOpenCoach: () -> Void
    var onOpenReview: (SavedReview) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                if sizeClass == .regular {
                    // Room for two columns: playing on the left, learning and progress on the right.
                    HStack(alignment: .top, spacing: 18) {
                        VStack(spacing: 16) {
                            if let saved { continueCard(saved) }
                            botCard
                            modes
                        }
                        VStack(spacing: 16) {
                            trainingCard
                            stats
                            recent
                        }
                    }
                } else {
                    if let saved { continueCard(saved) }
                    botCard
                    modes
                    trainingCard
                    stats
                    recent
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 28)
            .readable(sizeClass == .regular ? 980 : 640)
        }
        .onAppear(perform: loadSaved)
        .sheet(item: $setup) { which in
            switch which {
            case .bot:
                BotSetupSheet(hasSaved: saved != nil) { level, color, clock in
                    setup = nil
                    onStartBot(level, color, clock)
                }
            case .local:
                LocalSetupSheet(hasSaved: saved != nil) { clock in
                    setup = nil
                    onStart1v1(clock)
                }
            }
        }
    }

    private var modes: some View {
        HStack(spacing: 14) {
            modeCard(id: "mode-1v1", symbol: "person.2.fill", title: loc.t("mode1v1"), desc: loc.t("mode1v1Desc")) { setup = .local }
            modeCard(id: "mode-multiplayer", symbol: "globe.europe.africa.fill", title: loc.t("modeMultiplayer"), desc: loc.t("modeMultiplayerDesc")) { onOpenMultiplayer() }
        }
    }

    private func loadSaved() {
        saved = SavedGame.load()
        guard let saved else { return savedPieces = [] }
        let game = ChessGame()
        for record in CoachStore.decode(saved.moves) {
            game.makeMove(from: record.from, to: record.to, promotion: record.promotion)
        }
        savedPieces = PieceInstance.fresh(from: game.board)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image("Logo")
                .resizable()
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(loc.t("menuTitle")).font(Theme.font(32, .heavy)).foregroundColor(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(loc.t("menuSubtitle")).font(Theme.font(15)).foregroundColor(Theme.inkDim)
            }
            Spacer(minLength: 0)
        }
        .padding(.bottom, 4)
    }

    private func describe(_ game: SavedGame) -> String {
        let count = loc.count((game.moves.split(separator: ",").count + 1) / 2, one: "coachMoveOne", many: "coachMovesN")
        return "\(game.isBot ? "\(loc.t("modeBot")) (\(loc.t(game.level.nameKey)))" : loc.t("mode1v1")) · \(count)"
    }

    private func continueCard(_ saved: SavedGame) -> some View {
        Button { onContinue(saved) } label: {
            HStack(spacing: 14) {
                ChessBoardView(pieces: savedPieces, flipped: saved.isBot && saved.playerColor == "b", decorative: true)
                    .frame(width: 76, height: 76)
                VStack(alignment: .leading, spacing: 4) {
                    Text(loc.t("continueGame")).font(Theme.font(18, .bold)).foregroundColor(Theme.ink)
                    Text(describe(saved)).font(Theme.font(13)).foregroundColor(Theme.inkDim).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "play.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(Theme.onAccent)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.accent))
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
            .card(padding: 14, highlighted: true)
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("continue-game")
    }

    private var botCard: some View {
        Button { setup = .bot } label: {
            ZStack(alignment: .bottomTrailing) {
                Image("piece_n")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Theme.accent)
                    .opacity(0.32)
                    .frame(width: 170, height: 170)
                    .offset(x: 18, y: 26)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text(loc.t("modeBot")).font(Theme.font(26, .heavy)).foregroundColor(Theme.ink)
                    Text(loc.t("homeBotDesc")).font(Theme.font(14)).foregroundColor(Theme.inkDim)
                        .multilineTextAlignment(.leading)
                        .padding(.trailing, 90)
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill").font(.system(size: 12, weight: .bold))
                        Text(loc.t("playNow")).font(Theme.font(15, .bold))
                    }
                    .foregroundColor(Theme.onAccent)
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(Capsule().fill(Theme.accent))
                    .padding(.top, 8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .background(
                LinearGradient(colors: [Theme.cyan.opacity(0.2), Theme.violet.opacity(0.24)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .background(Theme.surface)
            )
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Theme.accent, lineWidth: 1).opacity(0.55))
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("mode-bot")
    }

    private func modeCard(id: String, symbol: String, title: String, desc: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                IconTile(symbol: symbol)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(Theme.font(17, .bold)).foregroundColor(Theme.ink)
                    Text(desc).font(Theme.font(13)).foregroundColor(Theme.inkDim).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .card()
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier(id)
    }

    private var trainingCard: some View {
        let due = training.due().count
        return Button(action: onOpenTraining) {
            HStack(spacing: 14) {
                IconTile(symbol: "target")
                VStack(alignment: .leading, spacing: 3) {
                    Text(loc.t("modeTraining")).font(Theme.font(17, .bold)).foregroundColor(Theme.ink)
                    Text(due == 0 ? loc.t("trainNoneDue") : loc.count(due, one: "trainDueOne", many: "trainDue"))
                        .font(Theme.font(13)).foregroundColor(Theme.inkDim).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                if due > 0 {
                    Text("\(due)")
                        .font(Theme.font(15, .heavy))
                        .foregroundColor(Theme.onAccent)
                        .padding(.horizontal, 11).padding(.vertical, 5)
                        .background(Capsule().fill(Theme.accent))
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.inkFaint)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity)
            .card()
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("mode-training")
    }

    private var stats: some View {
        VStack(spacing: 10) {
            SectionLabel(loc.t("homeStats")).padding(.top, sizeClass == .regular ? 0 : 8)
            Button(action: onOpenCoach) {
                HStack(spacing: 0) {
                    stat(coach.recentAccuracy.map { "\($0)%" } ?? "–", loc.t("coachAccuracy"))
                    Rectangle().fill(Theme.stroke).frame(width: 1, height: 36)
                    stat("\(coach.reviews.count)", loc.t("statReviewed"))
                    Rectangle().fill(Theme.stroke).frame(width: 1, height: 36)
                    stat("\(training.mastered)", loc.t("statMastered"))
                }
                .card(padding: 14)
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("home-stats")
            if botWins + botDraws + botLosses > 0 { record }
        }
    }

    /// The latest reviews, one tap from the start.
    @ViewBuilder
    private var recent: some View {
        if !coach.reviews.isEmpty {
            VStack(spacing: 10) {
                SectionLabel(loc.t("homeRecent")).padding(.top, 8)
                ForEach(coach.reviews.prefix(3)) { review in
                    Button { onOpenReview(review) } label: {
                        HStack(spacing: 14) {
                            AccuracyRing(value: review.accuracy, size: 46, lineWidth: 5)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(review.date.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(loc.locale)))
                                    .font(Theme.font(14, .semibold)).foregroundColor(Theme.ink)
                                Text(loc.count(review.mistakes, one: "coachMistakeOne", many: "coachMistakesN"))
                                    .font(Theme.font(12)).foregroundColor(Theme.inkDim)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.inkFaint)
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity)
                        .card(padding: 12, radius: 18)
                    }
                    .buttonStyle(PressableStyle())
                }
            }
        }
    }

    /// Wins, draws and losses against the bot, as one bar split three ways.
    private var record: some View {
        let total = CGFloat(botWins + botDraws + botLosses)
        return VStack(alignment: .leading, spacing: 10) {
            Text(loc.t("statRecord")).font(Theme.font(14, .bold)).foregroundColor(Theme.ink)
            GeometryReader { geo in
                HStack(spacing: 2) {
                    Theme.good.frame(width: geo.size.width * CGFloat(botWins) / total)
                    Theme.inkFaint.frame(width: geo.size.width * CGFloat(botDraws) / total)
                    Theme.danger
                }
            }
            .frame(height: 8)
            .clipShape(Capsule())
            .accessibilityHidden(true)
            HStack(spacing: 14) {
                legend(Theme.good, "\(botWins) \(loc.t("statWins"))")
                legend(Theme.inkFaint, "\(botDraws) \(loc.t("statDraws"))")
                legend(Theme.danger, "\(botLosses) \(loc.t("statLosses"))")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 14)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home-record")
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).font(Theme.font(12)).foregroundColor(Theme.inkDim).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(Theme.font(24, .heavy)).foregroundStyle(Theme.accent)
            Text(label).font(Theme.font(12)).foregroundColor(Theme.inkDim).multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: New game sheets

/// Asks before throwing away an unfinished game, then starts.
private struct StartButton: View {
    @ObservedObject private var loc = Loc.shared
    let hasSaved: Bool
    var action: () -> Void
    @State private var confirm = false

    var body: some View {
        Button(loc.t("startGame")) {
            if hasSaved { confirm = true } else { action() }
        }
        .buttonStyle(PrimaryButtonStyle())
        .accessibilityIdentifier("start-game")
        .confirmationDialog(loc.t("replaceSaved"), isPresented: $confirm, titleVisibility: .visible) {
            Button(loc.t("replaceSavedYes"), role: .destructive) { action() }
            Button(loc.t("cancelBtn"), role: .cancel) {}
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }
}

private struct SheetTitle: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Theme.font(26, .heavy)).foregroundColor(Theme.ink).accessibilityAddTraits(.isHeader)
            Text(subtitle).font(Theme.font(14)).foregroundColor(Theme.inkDim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 14)
    }
}

/// A choice among a few, drawn as a tile that lights up when picked.
private struct OptionTile<Icon: View>: View {
    let id: String
    let label: String
    let selected: Bool
    var action: () -> Void
    @ViewBuilder var icon: () -> Icon

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                icon().frame(height: 34)
                Text(label).font(Theme.font(14, .semibold)).foregroundColor(Theme.ink).lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: 70)
            .card(padding: 12, radius: 18, highlighted: selected)
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier(id)
    }
}

struct BotSetupSheet: View {
    @ObservedObject private var loc = Loc.shared
    /// "w", "b" or "random"
    @AppStorage("xadrez-bot-side") private var side = "w"
    @AppStorage("xadrez-bot-level") private var levelRaw = BotDifficulty.medium.rawValue
    @AppStorage("xadrez-bot-clock") private var clockRaw = ClockSetting.none.rawValue
    let hasSaved: Bool
    var onStart: (BotDifficulty, PieceColor, ClockSetting) -> Void

    private var clock: ClockSetting { ClockSetting(rawValue: clockRaw) ?? .none }
    private var level: BotDifficulty { BotDifficulty(rawValue: levelRaw) ?? .medium }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 14) {
                    SheetTitle(title: loc.t("modeBot"), subtitle: loc.t("homeBotDesc"))
                    SectionLabel(loc.t("chooseSide")).padding(.top, 6)
                    HStack(spacing: 10) {
                        OptionTile(id: "side-w", label: loc.t("whitePlayer"), selected: side == "w", action: { side = "w" }) {
                            PieceIcon(type: .king, color: .white, size: 34)
                        }
                        OptionTile(id: "side-b", label: loc.t("blackPlayer"), selected: side == "b", action: { side = "b" }) {
                            PieceIcon(type: .king, color: .black, size: 34)
                        }
                        OptionTile(id: "side-random", label: loc.t("sideRandom"), selected: side == "random", action: { side = "random" }) {
                            Image(systemName: "dice.fill").font(.system(size: 26)).foregroundStyle(Theme.accent)
                        }
                    }
                    SectionLabel(loc.t("chooseDifficulty")).padding(.top, 6)
                    ForEach(BotDifficulty.allCases, id: \.self) { item in levelRow(item) }
                    SectionLabel(loc.t("chooseClock")).padding(.top, 6)
                    HStack(spacing: 8) {
                        ForEach(ClockSetting.allCases, id: \.self) { item in
                            let selected = item == clock
                            Button { clockRaw = item.rawValue } label: {
                                Text(item.label.replacingOccurrences(of: " min", with: "′").replacingOccurrences(of: " + 10 s", with: "+10"))
                                    .font(Theme.font(15, .bold)).foregroundColor(Theme.ink)
                                    .frame(maxWidth: .infinity, minHeight: 26)
                                    .card(padding: 10, radius: 14, highlighted: selected)
                            }
                            .buttonStyle(PressableStyle())
                            .accessibilityLabel(item == .none ? loc.t("clockNone") : item.label)
                            .accessibilityAddTraits(selected ? [.isSelected] : [])
                            .accessibilityIdentifier("bot-clock-\(item.rawValue)")
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
                .readable(520)
            }
            StartButton(hasSaved: hasSaved) {
                onStart(level, PieceColor(rawValue: side) ?? (Bool.random() ? .white : .black), clock)
            }
            .readable(520)
        }
        .background(Theme.bg.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func levelRow(_ item: BotDifficulty) -> some View {
        let selected = item == level
        return Button { levelRaw = item.rawValue } label: {
            HStack(spacing: 14) {
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(1...5, id: \.self) { bar in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(bar <= item.strength ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.surfaceHi))
                            .frame(width: 5, height: CGFloat(6 + bar * 4))
                    }
                }
                .frame(width: 38, height: 28, alignment: .bottom)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(loc.t(item.nameKey)).font(Theme.font(16, .bold)).foregroundColor(Theme.ink)
                    Text(loc.t(item.descKey)).font(Theme.font(13)).foregroundColor(Theme.inkDim).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 21))
                    .foregroundStyle(selected ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.inkFaint.opacity(0.5)))
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
            .card(padding: 14, radius: 18, highlighted: selected)
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier("level-\(item.rawValue)")
    }
}

struct LocalSetupSheet: View {
    @ObservedObject private var loc = Loc.shared
    @AppStorage("xadrez-local-clock") private var clockRaw = ClockSetting.none.rawValue
    let hasSaved: Bool
    var onStart: (ClockSetting) -> Void

    private var clock: ClockSetting { ClockSetting(rawValue: clockRaw) ?? .none }
    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 14) {
                    SheetTitle(title: loc.t("mode1v1"), subtitle: loc.t("mode1v1Desc"))
                    SectionLabel(loc.t("chooseClock")).padding(.top, 6)
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(ClockSetting.allCases, id: \.self) { item in
                            OptionTile(id: "clock-\(item.rawValue)", label: item == .none ? loc.t("clockNone") : item.label,
                                       selected: item == clock, action: { clockRaw = item.rawValue }) {
                                Image(systemName: item == .none ? "infinity" : "timer")
                                    .font(.system(size: 26, weight: .semibold)).foregroundStyle(Theme.accent)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
                .readable(520)
            }
            StartButton(hasSaved: hasSaved) { onStart(clock) }
                .readable(520)
        }
        .background(Theme.bg.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
