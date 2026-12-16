import SwiftUI

struct MainMenuView: View {
    @ObservedObject var loc = Loc.shared
    @ObservedObject var training = TrainingStore.shared
    private enum Panel { case bot, local }
    @State private var panel: Panel? = nil
    @State private var saved: SavedGame? = nil
    @State private var pendingStart: (() -> Void)? = nil
    /// "w", "b" or "random"
    @AppStorage("xadrez-bot-side") private var botSide = "w"

    var onStart1v1: (ClockSetting) -> Void
    var onStartBot: (BotDifficulty, PieceColor) -> Void
    var onContinue: (SavedGame) -> Void
    var onOpenTraining: () -> Void
    var onOpenTutorial: () -> Void
    var onOpenHelp: () -> Void
    var onOpenMultiplayer: () -> Void
    var onOpenCoach: () -> Void

    private let columns = [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)]

    var body: some View {
        ZStack {
            ScrollView {
                VStack(spacing: 28) {
                    VStack(spacing: 8) {
                        Text(loc.t("menuTitle"))
                            .font(Theme.soraExtraBold(40))
                            .foregroundColor(Theme.goldSoft)
                        Text(loc.t("menuSubtitle"))
                            .font(Theme.sora(16))
                            .foregroundColor(Theme.inkDim)
                    }
                    .padding(.top, 12)

                    if let saved {
                        banner(id: "continue-game", icon: "▶️", title: loc.t("continueGame"), desc: describe(saved)) { onContinue(saved) }
                    }
                    let due = training.due().count
                    banner(id: "mode-training", icon: "🎯", title: loc.t("modeTraining"),
                           desc: due == 0 ? loc.t("trainNoneDue") : loc.count(due, one: "trainDueOne", many: "trainDue")) { onOpenTraining() }

                    LazyVGrid(columns: columns, spacing: 16) {
                        modeCard(id: "mode-1v1", icon: "🧑‍🤝‍🧑", title: loc.t("mode1v1"), desc: loc.t("mode1v1Desc")) {
                            withAnimation { panel = .local }
                        }
                        modeCard(id: "mode-bot", icon: "🤖", title: loc.t("modeBot"), desc: loc.t("modeBotDesc")) {
                            withAnimation { panel = .bot }
                        }
                        modeCard(id: "mode-coach", icon: "🧑‍🏫", title: loc.t("modeCoach"), desc: loc.t("modeCoachDesc")) {
                            onOpenCoach()
                        }
                        modeCard(id: "mode-multiplayer", icon: "🌐", title: loc.t("modeMultiplayer"), desc: loc.t("modeMultiplayerDesc")) {
                            onOpenMultiplayer()
                        }
                        modeCard(id: "mode-tutorial", icon: "🎓", title: loc.t("modeTutorial"), desc: loc.t("modeTutorialDesc")) {
                            onOpenTutorial()
                        }
                        modeCard(id: "mode-help", icon: "❓", title: loc.t("modeHelp"), desc: loc.t("modeHelpDesc")) {
                            onOpenHelp()
                        }
                    }
                }
                .padding(20)
            }

            if let panel {
                Color.black.opacity(0.72)
                    .ignoresSafeArea()
                    .onTapGesture { withAnimation { self.panel = nil } }
                    .accessibilityHidden(true)
                switch panel {
                case .bot: difficultyPanel
                case .local: clockPanel
                }
            }
        }
        .onAppear { saved = SavedGame.load() }
        .confirmationDialog(loc.t("replaceSaved"), isPresented: Binding(get: { pendingStart != nil }, set: { if !$0 { pendingStart = nil } }),
                            titleVisibility: .visible) {
            Button(loc.t("replaceSavedYes"), role: .destructive) { [pendingStart] in pendingStart?() }
            Button(loc.t("cancelBtn"), role: .cancel) {}
        }
    }

    /// Asks first when there is an unfinished game that would be replaced.
    private func start(_ action: @escaping () -> Void) {
        if saved == nil { action() } else { pendingStart = action }
    }

    private func describe(_ game: SavedGame) -> String {
        let count = loc.count((game.moves.split(separator: ",").count + 1) / 2, one: "coachMoveOne", many: "coachMovesN")
        return "\(game.isBot ? "\(loc.t("modeBot")) (\(loc.t(game.level.nameKey)))" : loc.t("mode1v1")) · \(count)"
    }

    private func banner(id: String, icon: String, title: String, desc: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Text(icon).font(Theme.sora(28))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Theme.sora(16, weight: .bold)).foregroundColor(Theme.goldSoft)
                    Text(desc).font(Theme.sora(12)).foregroundColor(Theme.inkDim).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Text("›").font(Theme.sora(20)).foregroundColor(Theme.inkDim).accessibilityHidden(true)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.panel).overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.gold.opacity(0.6), lineWidth: 1)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private var clockPanel: some View {
        VStack(spacing: 14) {
            Text(loc.t("chooseClock")).font(Theme.sora(15, weight: .bold)).foregroundColor(Theme.ink)
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(ClockSetting.allCases, id: \.self) { clock in
                    optionButton(id: "clock-\(clock.rawValue)", top: clock == .none ? "♟" : "⏱", label: clock == .none ? loc.t("clockNone") : clock.label) { start { onStart1v1(clock) } }
                }
            }
            Button(loc.t("cancelBtn")) { withAnimation { panel = nil } }.buttonStyle(GhostButtonStyle())
        }
        .padding(20)
        .frame(maxWidth: 480)
        .background(PanelBackground())
    }

    private func modeCard(id: String, icon: String, title: String, desc: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Text(icon).font(Theme.sora(34))
                Text(title).font(Theme.sora(16, weight: .bold)).foregroundColor(Theme.ink)
                Text(desc).font(Theme.sora(12)).foregroundColor(Theme.inkDim).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 130)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.panel).overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.panelBorder, lineWidth: 1)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private var difficultyPanel: some View {
        VStack(spacing: 14) {
            Text(loc.t("chooseSide")).font(Theme.sora(15, weight: .bold)).foregroundColor(Theme.ink)
            Picker(loc.t("chooseSide"), selection: $botSide) {
                Text(loc.t("whitePlayer")).tag("w")
                Text(loc.t("blackPlayer")).tag("b")
                Text(loc.t("sideRandom")).tag("random")
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("bot-side")
            Text(loc.t("chooseDifficulty")).font(Theme.sora(15, weight: .bold)).foregroundColor(Theme.ink)
            LazyVGrid(columns: columns, spacing: 12) {
                difficultyButton(.beginner, stars: "★☆☆☆☆")
                difficultyButton(.easy, stars: "★★☆☆☆")
                difficultyButton(.medium, stars: "★★★☆☆")
                difficultyButton(.hard, stars: "★★★★☆")
            }
            difficultyButton(.master, stars: "★★★★★")
            Button(loc.t("cancelBtn")) { withAnimation { panel = nil } }.buttonStyle(GhostButtonStyle())
        }
        .padding(20)
        .frame(maxWidth: 480)
        .background(PanelBackground())
    }

    private func difficultyButton(_ level: BotDifficulty, stars: String) -> some View {
        optionButton(id: "level-\(level.rawValue)", top: stars, label: loc.t(level.nameKey)) {
            start { onStartBot(level, PieceColor(rawValue: botSide) ?? (Bool.random() ? .white : .black)) }
        }
    }

    private func optionButton(id: String, top: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(top).foregroundColor(Theme.goldSoft).tracking(2).accessibilityHidden(true)
                Text(label).font(Theme.sora(14, weight: .semibold)).foregroundColor(Theme.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.bgSoft).overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.panelBorder, lineWidth: 1)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

extension BotDifficulty {
    var nameKey: String { "level" + rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}
