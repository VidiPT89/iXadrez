import SwiftUI
import FirebaseCore

@main
struct iXadrezApp: App {
    init() {
        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

private struct RootView: View {
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        ContentView()
            .preferredColorScheme(settings.colorScheme)
            .tint(Theme.cyan)
    }
}

/// The four places of the app, always one tap away.
enum AppTab: String, CaseIterable {
    case play, coach, learn, settings

    var symbol: String {
        switch self {
        case .play: return "house.fill"
        case .coach: return "chart.line.uptrend.xyaxis"
        case .learn: return "graduationcap.fill"
        case .settings: return "gearshape.fill"
        }
    }

    var titleKey: String { "tab" + rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// What fills the screen: the tabs, or one of the full-screen places opened from them.
private enum Route: Equatable {
    case tabs, game, tutorial, help, multiplayerLobby, coachReview, training
}

/// The game handed to the Coach: its moves, who the user played, and how to retry a position.
private struct CoachSource {
    let records: [MoveRecord]
    let playerColor: PieceColor?
    let retryMode: GameMode
    let level: BotDifficulty
}

struct ContentView: View {
    @ObservedObject var loc = Loc.shared
    @StateObject private var vm = GameViewModel()
    @StateObject private var mpVM = MultiplayerViewModel()
    @State private var route: Route = .tabs
    @State private var tab: AppTab = .play
    @State private var coachSource: CoachSource? = nil
    @State private var lessonIndex = 0
    @State private var showSplash = true

    var body: some View {
        ZStack {
            AppBackground()

            Group {
                switch route {
                case .tabs:
                    tabs
                case .game:
                    GameView(vm: vm, onBackToMenu: { go(.tabs) }, onOpenCoach: openCoachForCurrentGame)
                case .coachReview:
                    if let source = coachSource {
                        CoachView(
                            records: source.records,
                            playerColor: source.playerColor,
                            onTrain: { go(.training) },
                            onRetry: { prefix in
                                vm.newGame(from: prefix, mode: source.retryMode, level: source.level, playerColor: source.playerColor ?? .white)
                                go(.game)
                            },
                            onBack: { go(.tabs) }
                        )
                        .id(CoachStore.encode(source.records))
                    }
                case .training:
                    TrainingView(onBack: { go(.tabs) })
                case .tutorial:
                    TutorialView(startIndex: lessonIndex, onBackToMenu: { go(.tabs) })
                case .help:
                    HelpView(onBackToMenu: { go(.tabs) })
                case .multiplayerLobby:
                    MultiplayerLobbyView(mpVM: mpVM, gameVM: vm, onReady: { go(.game) }, onBack: { go(.tabs) })
                }
            }
            .transition(.opacity)

            if showSplash {
                SplashView(onDismiss: { withAnimation(.easeOut(duration: 0.35)) { showSplash = false } })
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .foregroundColor(Theme.ink)
    }

    private func go(_ next: Route) {
        withAnimation(.easeInOut(duration: 0.22)) { route = next }
    }

    private var tabs: some View {
        VStack(spacing: 0) {
            Group {
                switch tab {
                case .play:
                    HomeView(
                        onStart1v1: { clock in vm.newGame(mode: .oneVOne, clock: clock); go(.game) },
                        onStartBot: { level, color, clock in vm.newGame(mode: .bot, level: level, playerColor: color, clock: clock); go(.game) },
                        onContinue: { saved in vm.resume(saved); go(.game) },
                        onOpenTraining: { go(.training) },
                        onOpenMultiplayer: { go(.multiplayerLobby) },
                        onOpenCoach: { tab = .coach },
                        onOpenReview: { tab = .coach; openSavedReview($0) }
                    )
                case .coach:
                    CoachHomeView(onOpenReview: openSavedReview, onImport: openImportedGame)
                case .learn:
                    LearnView(onOpenTraining: { go(.training) },
                              onOpenLesson: { lessonIndex = $0; go(.tutorial) },
                              onOpenHelp: { go(.help) })
                case .settings:
                    SettingsView(onOpenHelp: { go(.help) })
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            tabBar
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { item in
                let active = tab == item
                Button {
                    tab = item
                    Haptics.select()
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(active ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.inkFaint))
                            .frame(height: 24)
                        Text(loc.t(item.titleKey))
                            .font(.system(size: 11, weight: active ? .bold : .medium, design: .rounded))
                            .foregroundColor(active ? Theme.ink : Theme.inkFaint)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
                    .padding(.bottom, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? [.isSelected] : [])
                .accessibilityIdentifier("tab-\(item.rawValue)")
            }
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(
            Theme.surface.opacity(0.94)
                .overlay(Rectangle().fill(Theme.stroke).frame(height: 1), alignment: .top)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func openCoachForCurrentGame() {
        let playerColor: PieceColor? = switch vm.mode {
        case .bot: vm.playerColor
        case .multiplayer: vm.networkColor
        case .oneVOne: nil
        }
        coachSource = CoachSource(records: vm.game.history, playerColor: playerColor,
                                  retryMode: vm.mode == .oneVOne ? .oneVOne : .bot, level: vm.botLevel)
        // Leaving the review lands on the Coach's page, where the game now sits at the top of the list.
        tab = .coach
        go(.coachReview)
    }

    private func openImportedGame(_ records: [MoveRecord], playerColor: PieceColor?) {
        coachSource = CoachSource(records: records, playerColor: playerColor, retryMode: playerColor == nil ? .oneVOne : .bot, level: vm.botLevel)
        go(.coachReview)
    }

    private func openSavedReview(_ review: SavedReview) {
        let playerColor = review.playerColor.flatMap(PieceColor.init(rawValue:))
        // With a side of their own the player faces the bot again; a shared game is replayed on one device.
        coachSource = CoachSource(records: CoachStore.decode(review.moves), playerColor: playerColor,
                                  retryMode: playerColor == nil ? .oneVOne : .bot, level: vm.botLevel)
        go(.coachReview)
    }
}
