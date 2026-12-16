import SwiftUI
import StoreKit

struct GameView: View {
    @ObservedObject var vm: GameViewModel
    @ObservedObject var loc = Loc.shared
    @ObservedObject var mp = MultiplayerService.shared
    @State private var chatText: String = ""
    @State private var showResignConfirm = false
    @State private var showReportConfirm = false
    @State private var showNewGameConfirm = false
    @State private var askForReview = false
    @AppStorage("xadrez-bot-wins") private var botWins = 0
    @Environment(\.openURL) private var openURL
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase
    var onBackToMenu: () -> Void
    var onOpenCoach: () -> Void = {}

    /// Local games can be reviewed at any point; an online game only once it has ended.
    private var canReview: Bool {
        vm.game.history.count >= 2 && (vm.mode != .multiplayer || vm.statusText.over || vm.multiplayerResult != nil)
    }

    private func openCoach() {
        vm.showResult = false
        vm.multiplayerResult = nil
        if vm.mode == .multiplayer { mp.leaveRoom() }
        onOpenCoach()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                // The top tag belongs to whichever color sits at the top of the (possibly flipped) board.
                playerRow(color: vm.flipped ? .white : .black)

                ChessBoardView(
                    pieces: vm.pieces,
                    selected: vm.selected,
                    legalTargets: vm.legalTargets,
                    lastMove: vm.lastMove,
                    checkSquare: vm.isKingInCheckSquare(),
                    hint: vm.hint,
                    flipped: vm.flipped,
                    onTap: { vm.tapSquare($0) },
                    canDrag: { vm.canDrag($0) },
                    onDragStart: { vm.beginDrag(from: $0) },
                    onDrop: { vm.endDrag(from: $0, to: $1) }
                )
                .frame(width: boardSize, height: boardSize)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("chess-board")

                playerRow(color: vm.flipped ? .black : .white)

                statusCard

                if vm.mode == .bot {
                    HStack(spacing: 10) {
                        Button(loc.t("undoMove")) { vm.undoLastTurn() }
                            .buttonStyle(GhostButtonStyle())
                            .disabled(!vm.canUndo)
                            .accessibilityIdentifier("undo")
                        Button(loc.t("redoMove")) { vm.redoLastTurn() }
                            .buttonStyle(GhostButtonStyle())
                            .disabled(vm.thinking || !vm.canRedo)
                    }
                    Button(loc.t(vm.hint == nil ? "hintBtn" : "hintMore")) { vm.requestHint() }
                        .buttonStyle(GhostButtonStyle())
                        .disabled(vm.thinking || vm.hintLoading || vm.isOver || vm.hint?.to != nil)
                        .accessibilityIdentifier("hint")
                }

                historyCard

                if vm.mode == .multiplayer {
                    chatCard
                }

                if canReview {
                    Button(loc.t("coachReview")) { openCoach() }
                        .buttonStyle(GhostButtonStyle())
                        .disabled(vm.thinking)
                        .accessibilityIdentifier("coach-review")
                }

                if vm.mode == .multiplayer {
                    Button(loc.t("resignGame")) { showResignConfirm = true }
                        .buttonStyle(GhostButtonStyle())
                        .confirmationDialog(loc.t("resignConfirmTitle"), isPresented: $showResignConfirm, titleVisibility: .visible) {
                            Button(loc.t("resignGame"), role: .destructive) { mp.resign() }
                            Button(loc.t("cancelBtn"), role: .cancel) {}
                        } message: {
                            Text(loc.t("resignConfirmText"))
                        }
                }

                HStack(spacing: 10) {
                    Button(loc.t("flipBoard")) { vm.flipBoard() }.buttonStyle(GhostButtonStyle())
                    if vm.mode != .multiplayer {
                        Button(loc.t("newGame")) {
                            if vm.isOver || vm.game.history.count < 4 { restart() } else { showNewGameConfirm = true }
                        }
                        .buttonStyle(GhostButtonStyle())
                        .confirmationDialog(loc.t("newGameConfirm"), isPresented: $showNewGameConfirm, titleVisibility: .visible) {
                            Button(loc.t("newGame"), role: .destructive) { restart() }
                            Button(loc.t("cancelBtn"), role: .cancel) {}
                        }
                    }
                    Button(loc.t("backToMenu")) {
                        if vm.mode == .multiplayer { mp.leaveRoom() }
                        onBackToMenu()
                    }.buttonStyle(GhostButtonStyle())
                }
            }
            .padding(20)
        }
        .sheet(item: promotionSheetBinding) { _ in
            promotionSheet
        }
        .sheet(isPresented: $vm.showResult) {
            resultSheet
        }
        .sheet(item: multiplayerResultBinding) { result in
            multiplayerResultSheet(result)
        }
        .onAppear { vm.startClock() }
        .onDisappear {
            vm.stopClock()
            vm.saveGame()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { vm.startClock() } else { vm.stopClock(); vm.saveGame() }
        }
        .onChange(of: vm.showResult) { showing in
            if showing {
                guard vm.mode == .bot, vm.statusText.winner == vm.playerColor else { return }
                botWins += 1
                askForReview = botWins == 3 || botWins == 15
            } else if askForReview {
                askForReview = false
                requestReview()
            }
        }
    }

    private func restart() {
        vm.newGame(mode: vm.mode, level: vm.botLevel, playerColor: vm.playerColor, clock: vm.clock)
    }

    /// The player's name, what they captured and, in timed games, their clock.
    private func playerRow(color: PieceColor) -> some View {
        let captured = vm.game.captured(by: color)
        let lead = vm.game.materialLead(for: color)
        return VStack(spacing: 6) {
            HStack(spacing: 10) {
                playerTag(color: color)
                if vm.clock != .none { clockTag(color) }
            }
            HStack(spacing: -4) {
                ForEach(Array(captured.enumerated()), id: \.offset) { _, type in
                    Image(pieceImageName[type] ?? "piece_p")
                        .renderingMode(.template).resizable().scaledToFit()
                        .foregroundColor(color == .white ? Theme.inkDim.opacity(0.65) : Theme.ink)
                        .frame(width: 18, height: 18)
                }
                if lead > 0 {
                    Text("+\(lead)").font(Theme.sora(12, weight: .bold)).foregroundColor(Theme.goldSoft).padding(.leading, 10)
                }
            }
            .frame(height: 18)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(captured.isEmpty ? "" : loc.t("a11yCaptured") + ": " + captured.map { spokenPiece($0, color.opponent, loc.language) }.joined(separator: ", "))
            .accessibilityHidden(captured.isEmpty)
        }
    }

    private func clockTag(_ color: PieceColor) -> some View {
        let time = color == .white ? vm.whiteTime : vm.blackTime
        let total = Int(time.rounded(.up))
        let text = String(format: "%d:%02d", total / 60, total % 60)
        return Text(text)
            .font(.system(.body, design: .monospaced).weight(.bold))
            .foregroundColor(time < 30 ? Theme.danger : Theme.ink)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(Capsule().fill(Theme.bgSoft).overlay(Capsule().stroke(Theme.panelBorder, lineWidth: 1)))
            .accessibilityIdentifier("clock-\(color.rawValue)")
    }

    private var chatCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(loc.t("chatTitle")).font(Theme.sora(12, weight: .bold)).foregroundColor(Theme.inkDim).textCase(.uppercase)
                Spacer()
                Text(loc.t(mp.opponentOnline ? "mpOpponentOnline" : "mpOpponentOffline")
                        .replacingOccurrences(of: "{name}", with: mp.opponentName.isEmpty ? loc.t("mpOpponent") : mp.opponentName))
                    .font(Theme.sora(11))
                    .foregroundColor(mp.opponentOnline ? Color.green : Theme.inkDim)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(mp.chatMessages.filter { $0.mine || !mp.opponentMuted }) { msg in
                        Text(msg.text)
                            .font(Theme.sora(13))
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bgSoft).overlay(RoundedRectangle(cornerRadius: 10).stroke(msg.mine ? Theme.gold : Theme.panelBorder, lineWidth: 1)))
                            .frame(maxWidth: .infinity, alignment: msg.mine ? .trailing : .leading)
                    }
                }
            }
            .frame(maxHeight: 160)
            HStack(spacing: 8) {
                Button(loc.t(mp.opponentMuted ? "chatUnmute" : "chatMute")) { mp.opponentMuted.toggle() }
                    .font(Theme.sora(12))
                    .foregroundColor(Theme.inkDim)
                Spacer()
                Button(loc.t("chatReport")) { showReportConfirm = true }
                    .font(Theme.sora(12))
                    .foregroundColor(Theme.danger)
            }
            .confirmationDialog(loc.t("chatReportConfirm"), isPresented: $showReportConfirm, titleVisibility: .visible) {
                Button(loc.t("chatReport"), role: .destructive) { reportOpponent() }
                Button(loc.t("cancelBtn"), role: .cancel) {}
            }
            HStack(spacing: 8) {
                TextField(loc.t("chatPlaceholder"), text: $chatText)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Capsule().fill(Theme.bgSoft).overlay(Capsule().stroke(Theme.panelBorder, lineWidth: 1)))
                Button {
                    mp.sendChat(chatText)
                    chatText = ""
                } label: {
                    Image(systemName: "paperplane.fill").foregroundColor(Theme.bg)
                        .padding(10)
                        .background(Circle().fill(Theme.gold))
                }
                .disabled(chatText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.panel).overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.panelBorder, lineWidth: 1)))
    }

    /// Mutes the opponent and opens a pre-filled report email with the room and recent messages.
    private func reportOpponent() {
        mp.opponentMuted = true
        let theirs = mp.chatMessages.filter { !$0.mine }.map(\.text)
        let name = mp.opponentName.isEmpty ? loc.t("mpOpponent") : mp.opponentName
        if let url = ChatModeration.reportURL(roomCode: mp.roomCode, opponentName: name, recentMessages: theirs) {
            openURL(url)
        }
    }

    private var boardSize: CGFloat {
        // Full width on phones; on iPad grow with the screen while leaving room for the panels below.
        let screen = UIScreen.main.bounds
        return min(screen.width - 40, screen.height * 0.55, 720)
    }

    /// "Brancas"/"Pretas" locally; in multiplayer, the players' names, mine marked "(tu)".
    private func playerLabel(for color: PieceColor) -> String {
        guard vm.mode == .multiplayer, let myColor = vm.networkColor else {
            return loc.t(color == .white ? "whitePlayer" : "blackPlayer")
        }
        if color == myColor {
            return "\(mp.myName.isEmpty ? loc.t("mpDefaultName") : mp.myName) \(loc.t("mpYouSuffix"))"
        }
        return mp.opponentName.isEmpty ? loc.t("mpOpponent") : mp.opponentName
    }

    private func playerTag(color: PieceColor) -> some View {
        let active = vm.game.turn == color && !vm.statusText.over
        return Text(playerLabel(for: color))
            .font(Theme.sora(14, weight: .semibold))
            .padding(.horizontal, 16).padding(.vertical, 6)
            .background(Capsule().fill(Theme.panel).overlay(Capsule().stroke(active ? Theme.gold : Theme.panelBorder, lineWidth: 1)))
            .foregroundColor(active ? Theme.goldSoft : Theme.ink)
    }

    private var statusCard: some View {
        VStack(spacing: 4) {
            Text(vm.game.turn == .white ? loc.t("turnWhite") : loc.t("turnBlack"))
                .font(Theme.sora(17, weight: .bold))
                .foregroundColor(Theme.ink)
            let note: String = {
                if vm.thinking { return loc.t("thinking") }
                if vm.hintLoading { return loc.t("hintLoading") }
                if vm.statusText.key == "check" { return loc.t("inCheck") }
                if vm.mode == .multiplayer, !vm.statusText.over, let myColor = vm.networkColor, vm.game.turn != myColor {
                    return loc.t("mpWaitingOpponent")
                }
                return ""
            }()
            if !note.isEmpty {
                Text(note).font(Theme.sora(14)).foregroundColor(Theme.goldSoft)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.panel).overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.panelBorder, lineWidth: 1)))
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let opening = OpeningBook.opening(of: vm.game.history) {
                Text(opening.name(loc.language)).font(Theme.sora(14, weight: .semibold)).foregroundColor(Theme.goldSoft)
                    .accessibilityIdentifier("opening-name")
            }
            Text(loc.t("moveHistory")).font(Theme.sora(12, weight: .bold)).foregroundColor(Theme.inkDim).textCase(.uppercase)
            let history = vm.game.history
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(0..<((history.count + 1) / 2), id: \.self) { i in
                        let white = history[i * 2]
                        let black = i * 2 + 1 < history.count ? history[i * 2 + 1] : nil
                        Text("\(i + 1). \(sanText(white.san, loc.language))\(black != nil ? "   " + sanText(black!.san, loc.language) : "")")
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundColor(Theme.ink)
                    }
                }
            }
            .frame(maxHeight: 180)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.panel).overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.panelBorder, lineWidth: 1)))
    }

    // MARK: Promotion sheet

    private struct PromoIdentifiable: Identifiable { let id = 0 }
    private var promotionSheetBinding: Binding<PromoIdentifiable?> {
        Binding(
            get: { vm.promotionCandidates != nil ? PromoIdentifiable() : nil },
            set: { if $0 == nil { vm.promotionCandidates = nil } }
        )
    }

    private var promotionSheet: some View {
        VStack(spacing: 20) {
            Text(loc.t("promoTitle")).font(.headline).foregroundColor(Theme.ink)
            HStack(spacing: 16) {
                ForEach([PieceType.queen, .rook, .bishop, .knight], id: \.self) { type in
                    Button {
                        vm.choosePromotion(type)
                    } label: {
                        Image(pieceImageName[type] ?? "piece_q")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .foregroundStyle(vm.game.turn == .white ? whitePieceGradient : blackPieceGradient)
                            .shadow(color: .black.opacity(0.5), radius: 1.5, x: 0, y: 2)
                            .padding(12)
                            .frame(width: 64, height: 64)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.bgSoft).overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.panelBorder, lineWidth: 1)))
                    }
                }
            }
        }
        .padding(32)
        .presentationDetents([.height(180)])
    }

    // MARK: Multiplayer result sheet

    private struct ResultIdentifiable: Identifiable { let id: String }
    private var multiplayerResultBinding: Binding<ResultIdentifiable?> {
        Binding(
            get: { vm.multiplayerResult.map { ResultIdentifiable(id: $0) } },
            set: { if $0 == nil { vm.multiplayerResult = nil } }
        )
    }

    private func multiplayerResultSheet(_ wrapped: ResultIdentifiable) -> some View {
        let result = wrapped.id
        let resignedColor = result.hasPrefix("resign-") ? PieceColor(rawValue: String(result.suffix(1))) : nil
        let iWon = resignedColor != nil && resignedColor != vm.networkColor
        return VStack(spacing: 16) {
            Text(iWon ? "🏆" : "🏳️").font(Theme.sora(44))
            Text(iWon ? loc.t("resultOpponentResignedTitle") : loc.t("resultYouResignedTitle"))
                .font(Theme.sora(22, weight: .bold)).foregroundColor(Theme.goldSoft)
            Text(iWon ? loc.t("resultOpponentResignedText") : loc.t("resultYouResignedText"))
                .font(Theme.sora(15)).foregroundColor(Theme.inkDim).multilineTextAlignment(.center)
            if vm.game.history.count >= 2 {
                Button(loc.t("coachReview")) { openCoach() }.buttonStyle(GhostButtonStyle())
            }
            Button(loc.t("backToMenu")) {
                vm.multiplayerResult = nil
                mp.leaveRoom()
                onBackToMenu()
            }.buttonStyle(GhostButtonStyle())
        }
        .padding(32)
        .presentationDetents([.height(340)])
    }

    // MARK: Result sheet

    private var resultSheet: some View {
        let status = vm.statusText
        var icon = "🤝"
        var title = ""
        var text = ""
        if status.key == "checkmate" {
            icon = "🏆"
            title = loc.t("resultCheckmateTitle")
            text = status.winner == .white ? loc.t("resultCheckmateWhite") : loc.t("resultCheckmateBlack")
        } else if status.key == "stalemate" {
            title = loc.t("resultStalemateTitle"); text = loc.t("resultStalemateText")
        } else if status.key == "timeout" {
            icon = "⏱"
            title = loc.t("resultTimeTitle"); text = loc.t(status.winner == .white ? "resultCheckmateWhite" : "resultCheckmateBlack")
        } else if status.key == "timeoutDraw" {
            title = loc.t("resultDrawMatTitle"); text = loc.t("resultTimeDraw")
        } else if vm.game.result == .draw50 {
            title = loc.t("resultDraw50Title"); text = loc.t("resultDraw50Text")
        } else if vm.game.result == .drawRepetition {
            title = loc.t("resultDrawRepTitle"); text = loc.t("resultDrawRepText")
        } else {
            title = loc.t("resultDrawMatTitle"); text = loc.t("resultDrawMatText")
        }

        return VStack(spacing: 16) {
            Text(icon).font(Theme.sora(44))
            Text(title).font(Theme.sora(22, weight: .bold)).foregroundColor(Theme.goldSoft)
            Text(text).font(Theme.sora(15)).foregroundColor(Theme.inkDim).multilineTextAlignment(.center)
            if vm.game.history.count >= 2 {
                Button(loc.t("coachReview")) { openCoach() }
                    .buttonStyle(GhostButtonStyle())
                    .accessibilityIdentifier("result-coach-review")
            }
            HStack(spacing: 10) {
                // An online match can't be restarted in place — the room is over.
                if vm.mode != .multiplayer {
                    Button(loc.t("newGame")) { vm.showResult = false; restart() }.buttonStyle(GhostButtonStyle())
                }
                Button(loc.t("backToMenu")) {
                    vm.showResult = false
                    if vm.mode == .multiplayer { mp.leaveRoom() }
                    onBackToMenu()
                }.buttonStyle(GhostButtonStyle())
            }
        }
        .padding(32)
        .presentationDetents([.height(340)])
    }
}
