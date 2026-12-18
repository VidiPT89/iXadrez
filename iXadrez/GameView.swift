import SwiftUI
import StoreKit

/// The game itself: the board takes the screen, with each player's strip above and below it,
/// the moves in a line and the actions within reach of the thumb. Nothing scrolls.
struct GameView: View {
    @ObservedObject var vm: GameViewModel
    @ObservedObject var loc = Loc.shared
    @ObservedObject var mp = MultiplayerService.shared
    @State private var chatText: String = ""
    @State private var showChat = false
    /// Messages from the opponent already seen, for the badge on the chat button.
    @State private var seenIncoming = 0
    @State private var showResignConfirm = false
    @State private var showReportConfirm = false
    @State private var showNewGameConfirm = false
    @State private var askForReview = false
    /// How many moves of the game the board shows while looking back; nil is the live position.
    @State private var viewPly: Int? = nil
    @State private var pastPieces: [PieceInstance] = []
    /// The online result whose sheet was swiped away; the game stays over.
    @State private var dismissedResult: String? = nil
    @AppStorage("xadrez-bot-wins") private var botWins = 0
    @AppStorage("xadrez-bot-losses") private var botLosses = 0
    @AppStorage("xadrez-bot-draws") private var botDraws = 0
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
        dismissedResult = vm.multiplayerResult
        if vm.mode == .multiplayer { mp.leaveRoom() }
        onOpenCoach()
    }

    private func leave() {
        if vm.mode == .multiplayer { mp.leaveRoom() }
        onBackToMenu()
    }

    var body: some View {
        GeometryReader { geo in
            if geo.size.width > geo.size.height {
                landscape(geo.size)
            } else {
                portrait(geo.size)
            }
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
        .sheet(isPresented: $showChat) {
            chatSheet
        }
        .onAppear { vm.startClock() }
        .onChange(of: vm.multiplayerResult) { result in if result != nil { showChat = false } }
        // Any change to the game (a move, a take-back, a new game) brings the board back to the present.
        .onChange(of: vm.game.history.count) { _ in viewPly = nil }
        .onDisappear {
            vm.stopClock()
            vm.saveGame()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active { vm.startClock() } else { vm.stopClock(); vm.saveGame() }
        }
        .onChange(of: vm.showResult) { showing in
            if showing {
                showChat = false
                guard vm.mode == .bot, vm.claimResult() else { return }
                guard let winner = vm.statusText.winner else { return botDraws += 1 }
                guard winner == vm.playerColor else { return botLosses += 1 }
                botWins += 1
                askForReview = botWins == 3 || botWins == 15
            } else if askForReview {
                askForReview = false
                requestReview()
            }
        }
    }

    // MARK: Layouts

    private func portrait(_ size: CGSize) -> some View {
        // Everything but the board has a fixed height; the board takes what is left, up to the full width.
        let side = max(160, min(size.width - 16, size.height - 300, 1000))
        return VStack(spacing: 0) {
            topBar
            Spacer(minLength: 2)
            VStack(spacing: 8) {
                playerStrip(color: vm.flipped ? .white : .black)
                board(side)
                playerStrip(color: vm.flipped ? .black : .white)
            }
            .frame(width: side)
            Spacer(minLength: 2)
            moveStrip
                .frame(maxWidth: max(side, 560))
            actionBar
                .frame(maxWidth: 560)
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
        }
        .frame(maxWidth: .infinity)
    }

    private func landscape(_ size: CGSize) -> some View {
        let side = max(160, min(size.height - 16, size.width * 0.58, 860))
        return HStack(spacing: 16) {
            board(side)
            VStack(spacing: 8) {
                topBar
                playerStrip(color: vm.flipped ? .white : .black)
                moveColumn
                playerStrip(color: vm.flipped ? .black : .white)
                actionBar
            }
            .frame(maxWidth: 440)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The position after the first `plies` moves, for looking back without touching the game.
    private func look(at plies: Int?) {
        vm.clearSelection()
        guard let plies, plies < vm.game.history.count else { return viewPly = nil }
        let game = ChessGame()
        for record in vm.game.history.prefix(plies) {
            game.makeMove(from: record.from, to: record.to, promotion: record.promotion)
        }
        pastPieces = PieceInstance.fresh(from: game.board)
        viewPly = plies
    }

    @ViewBuilder
    private func board(_ side: CGFloat) -> some View {
        if let viewPly, viewPly < vm.game.history.count {
            ChessBoardView(
                pieces: pastPieces,
                lastMove: viewPly > 0 ? (vm.game.history[viewPly - 1].from, vm.game.history[viewPly - 1].to) : nil,
                flipped: vm.flipped
            )
            .frame(width: side, height: side)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("chess-board")
            .overlay(alignment: .bottom) {
                Button { self.viewPly = nil } label: {
                    Label(loc.t("backToLive"), systemImage: "arrow.uturn.forward")
                        .font(Theme.font(14, .bold)).foregroundColor(Theme.onAccent)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Capsule().fill(Theme.accent))
                        .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("back-to-live")
                .padding(.bottom, 14)
            }
        } else {
            liveBoard(side)
        }
    }

    private func liveBoard(_ side: CGFloat) -> some View {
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
        .frame(width: side, height: side)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chess-board")
    }

    private func restart() {
        vm.newGame(mode: vm.mode, level: vm.botLevel, playerColor: vm.playerColor, clock: vm.clock)
    }

    // MARK: Top bar

    /// What is happening right now, in one line.
    private var statusTitle: String {
        if let result = vm.multiplayerResult, result.hasPrefix("resign-") {
            return loc.t(result.hasSuffix(vm.networkColor?.rawValue ?? "-") ? "resultYouResignedTitle" : "resultOpponentResignedTitle")
        }
        if let viewPly, viewPly < vm.game.history.count { return loc.t("viewingPast") }
        if vm.statusText.over { return resultInfo.title }
        if vm.thinking { return loc.t("thinking") }
        if vm.hintLoading { return loc.t("hintLoading") }
        if vm.statusText.key == "check" { return loc.t("inCheck") }
        if vm.mode == .multiplayer, let myColor = vm.networkColor, vm.game.turn != myColor { return loc.t("mpWaitingOpponent") }
        return loc.t(vm.game.turn == .white ? "turnWhite" : "turnBlack")
    }

    private var modeTitle: String {
        switch vm.mode {
        case .bot: return "\(loc.t("modeBot")) · \(loc.t(vm.botLevel.nameKey))"
        case .oneVOne: return loc.t("mode1v1")
        case .multiplayer: return loc.t("modeMultiplayer")
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            CircleIconButton(symbol: "chevron.left", label: loc.t("backToMenu"), action: leave)
                .accessibilityIdentifier("game-back")
            VStack(alignment: .leading, spacing: 1) {
                Text(statusTitle)
                    .font(Theme.font(17, .bold)).foregroundColor(Theme.ink)
                    .lineLimit(1).minimumScaleFactor(0.65)
                    .accessibilityIdentifier("game-status")
                if let opening = OpeningBook.opening(of: vm.game.history) {
                    Text(opening.name(loc.language))
                        .font(Theme.font(12, .medium)).foregroundStyle(Theme.accent)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityIdentifier("opening-name")
                } else {
                    Text(modeTitle).font(Theme.font(12)).foregroundColor(Theme.inkDim).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            Spacer(minLength: 0)
            CircleIconButton(symbol: "arrow.up.arrow.down", label: loc.t("flipBoard")) { vm.flipBoard() }
                .accessibilityIdentifier("flip-board")
            if vm.mode != .multiplayer {
                CircleIconButton(symbol: "arrow.counterclockwise", label: loc.t("newGame")) {
                    if vm.isOver || vm.game.history.count < 4 { restart() } else { showNewGameConfirm = true }
                }
                .accessibilityIdentifier("new-game")
                .confirmationDialog(loc.t("newGameConfirm"), isPresented: $showNewGameConfirm, titleVisibility: .visible) {
                    Button(loc.t("newGame"), role: .destructive) { restart() }
                    Button(loc.t("cancelBtn"), role: .cancel) {}
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    // MARK: Players

    /// "Brancas"/"Pretas" on one device; against the bot, "Tu" and the bot's level; online, the names.
    private func playerLabel(for color: PieceColor) -> String {
        switch vm.mode {
        case .oneVOne:
            return loc.t(color == .white ? "whitePlayer" : "blackPlayer")
        case .bot:
            return color == vm.playerColor ? loc.t("coachYou") : "\(loc.t("botName")) · \(loc.t(vm.botLevel.nameKey))"
        case .multiplayer:
            guard let myColor = vm.networkColor else { return loc.t(color == .white ? "whitePlayer" : "blackPlayer") }
            if color == myColor {
                return "\(mp.myName.isEmpty ? loc.t("mpDefaultName") : mp.myName) \(loc.t("mpYouSuffix"))"
            }
            return mp.opponentName.isEmpty ? loc.t("mpOpponent") : mp.opponentName
        }
    }

    /// Who the player is, what they captured, whether it is their move and, in timed games, their clock.
    private func playerStrip(color: PieceColor) -> some View {
        let active = vm.game.turn == color && !vm.statusText.over && vm.multiplayerResult == nil
        let captured = vm.game.captured(by: color)
        let lead = vm.game.materialLead(for: color)
        let isBot = vm.mode == .bot && color != vm.playerColor
        let isOnlineOpponent = vm.mode == .multiplayer && vm.networkColor != nil && color != vm.networkColor
        return HStack(spacing: 10) {
            ZStack {
                // Each side sits on a disc of the opposite tone, like a piece on its square.
                Circle().fill(isBot ? Theme.surfaceHi : (color == .white ? Theme.plateDark : Theme.plateLight))
                if isBot {
                    Image(systemName: "cpu").font(.system(size: 17, weight: .semibold)).foregroundColor(Theme.ink)
                } else {
                    PieceIcon(type: .king, color: color, size: 24)
                }
            }
            .frame(width: 40, height: 40)
            .overlay(Circle().stroke(active ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.stroke), lineWidth: active ? 2.5 : 1))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(playerLabel(for: color))
                        .font(Theme.font(15, active ? .bold : .medium))
                        .foregroundColor(active ? Theme.ink : Theme.inkDim)
                        .lineLimit(1)
                    if isOnlineOpponent {
                        Circle().fill(mp.opponentOnline ? Theme.good : Theme.inkFaint).frame(width: 8, height: 8)
                            .accessibilityLabel(loc.t(mp.opponentOnline ? "mpOpponentOnline" : "mpOpponentOffline")
                                .replacingOccurrences(of: "{name}", with: playerLabel(for: color)))
                    }
                }
                if !captured.isEmpty {
                    HStack(spacing: -3) {
                        ForEach(Array(captured.enumerated()), id: \.offset) { _, type in
                            PieceIcon(type: type, color: color.opponent, size: 15)
                        }
                        if lead > 0 {
                            Text("+\(lead)").font(Theme.font(12, .bold)).foregroundColor(Theme.inkDim).padding(.leading, 9)
                        }
                    }
                    .frame(height: 15)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(loc.t("a11yCaptured") + ": " + captured.map { spokenPiece($0, color.opponent, loc.language) }.joined(separator: ", "))
                }
            }
            Spacer(minLength: 4)
            if isBot && vm.thinking {
                ProgressView().tint(Theme.cyan).accessibilityHidden(true)
            }
            if active && vm.statusText.key == "check" {
                Text(loc.t("inCheck"))
                    .font(Theme.font(12, .bold)).foregroundColor(.white)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Capsule().fill(Color(hex: 0xD93548)))
                    .accessibilityHidden(true)
            }
            if vm.clock != .none { clockTag(color, active: active) }
        }
        .frame(height: 44)
        .padding(.horizontal, 4)
    }

    private func clockTag(_ color: PieceColor, active: Bool) -> some View {
        let time = color == .white ? vm.whiteTime : vm.blackTime
        let total = Int(time.rounded(.up))
        let low = time < 30
        return Text(String(format: "%d:%02d", total / 60, total % 60))
            .font(.system(size: 18, weight: .bold, design: .monospaced))
            .foregroundColor(low ? .white : (active ? Theme.onAccent : Theme.inkDim))
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(low ? AnyShapeStyle(Color(hex: 0xD93548)) : (active ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.surfaceHi)))
            )
            .accessibilityIdentifier("clock-\(color.rawValue)")
    }

    // MARK: Moves

    private func moveText(_ index: Int) -> some View {
        let history = vm.game.history
        // The highlighted move is the one on the board: the latest, or the one being looked back at.
        let last = index == (viewPly.map { min($0, history.count) } ?? history.count) - 1
        return Button {
            look(at: index + 1)
        } label: {
            Text(sanText(history[index].san, loc.language))
                .font(Theme.mono(14, last ? .bold : .medium))
                .foregroundColor(last ? Theme.ink : Theme.inkDim)
                .padding(.horizontal, 7).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(last ? Theme.surfaceHi : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("move-\(index)")
    }

    /// The moves in one line, always showing the latest.
    private var moveStrip: some View {
        let history = vm.game.history
        let pairs = (history.count + 1) / 2
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if history.isEmpty {
                        Text(loc.t("movesEmpty")).font(Theme.font(13)).foregroundColor(Theme.inkFaint)
                    }
                    ForEach(0..<pairs, id: \.self) { i in
                        HStack(spacing: 1) {
                            Text("\(i + 1).").font(Theme.mono(13)).foregroundColor(Theme.inkFaint)
                            moveText(i * 2)
                            if i * 2 + 1 < history.count { moveText(i * 2 + 1) }
                        }
                        .id(i)
                    }
                }
                .padding(.horizontal, 16)
            }
            .onChange(of: history.count) { _ in
                withAnimation { proxy.scrollTo(max(0, (vm.game.history.count + 1) / 2 - 1), anchor: .trailing) }
            }
            .onAppear { proxy.scrollTo(max(0, pairs - 1), anchor: .trailing) }
        }
        .frame(height: 40)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(loc.t("moveHistory"))
    }

    /// The moves as a list, where the screen is wide enough to give them a column.
    private var moveColumn: some View {
        let history = vm.game.history
        let pairs = (history.count + 1) / 2
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    if history.isEmpty {
                        Text(loc.t("movesEmpty")).font(Theme.font(13)).foregroundColor(Theme.inkFaint)
                    }
                    ForEach(0..<pairs, id: \.self) { i in
                        HStack(spacing: 4) {
                            Text("\(i + 1).").font(Theme.mono(13)).foregroundColor(Theme.inkFaint).frame(width: 34, alignment: .trailing)
                            moveText(i * 2).frame(width: 84, alignment: .leading)
                            if i * 2 + 1 < history.count { moveText(i * 2 + 1) }
                        }
                        .id(i)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
            }
            .onChange(of: history.count) { _ in
                withAnimation { proxy.scrollTo(max(0, (vm.game.history.count + 1) / 2 - 1), anchor: .bottom) }
            }
            .onAppear { proxy.scrollTo(max(0, pairs - 1), anchor: .bottom) }
        }
        .frame(maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surface.opacity(0.7)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(loc.t("moveHistory"))
    }

    // MARK: Actions

    private func actionButton(_ id: String, symbol: String, label: String, tint: Color = Theme.ink, badge: Int = 0,
                              disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 19, weight: .semibold)).frame(height: 22)
                Text(label).font(.system(size: 11, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundColor(tint)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
            )
            .overlay(alignment: .topTrailing) {
                if badge > 0 {
                    Text("\(badge)").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundColor(Theme.onAccent)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(Theme.accent))
                        .offset(x: -8, y: 6)
                        .accessibilityHidden(true)
                }
            }
            .opacity(disabled ? 0.38 : 1)
        }
        .buttonStyle(PressableStyle())
        .disabled(disabled)
        .accessibilityIdentifier(id)
    }

    private var reviewButton: some View {
        actionButton("coach-review", symbol: "graduationcap.fill", label: loc.t("modeCoach"), tint: Theme.cyan,
                     disabled: !canReview || vm.thinking, action: openCoach)
            .accessibilityLabel(loc.t("coachReview"))
    }

    private var unread: Int {
        mp.opponentMuted ? 0 : max(0, mp.chatMessages.filter { !$0.mine }.count - seenIncoming)
    }

    private var actionBar: some View {
        HStack(spacing: 8) {
            switch vm.mode {
            case .bot, .oneVOne:
                if vm.canTakeBack {
                    actionButton("undo", symbol: "arrow.uturn.backward", label: loc.t("undoMove"), disabled: !vm.canUndo) { vm.undoLastTurn() }
                    actionButton("redo", symbol: "arrow.uturn.forward", label: loc.t("redoMove"), disabled: vm.thinking || !vm.canRedo) { vm.redoLastTurn() }
                }
                if vm.mode == .bot {
                    actionButton("hint", symbol: vm.hint == nil ? "lightbulb.fill" : "lightbulb.max.fill",
                                 label: loc.t(vm.hint == nil ? "hintBtn" : "hintMore"), tint: Theme.gold,
                                 disabled: vm.thinking || vm.hintLoading || vm.isOver || vm.hint?.to != nil) {
                        // The hint is drawn on the live position.
                        viewPly = nil
                        vm.requestHint()
                    }
                }
                reviewButton
            case .multiplayer:
                actionButton("chat", symbol: "bubble.left.and.bubble.right.fill", label: loc.t("chatTitle"), badge: unread) {
                    showChat = true
                }
                actionButton("resign", symbol: "flag.fill", label: loc.t("resignGame"), tint: Theme.danger,
                             disabled: vm.statusText.over || vm.multiplayerResult != nil) { showResignConfirm = true }
                    .confirmationDialog(loc.t("resignConfirmTitle"), isPresented: $showResignConfirm, titleVisibility: .visible) {
                        Button(loc.t("resignGame"), role: .destructive) { mp.resign() }
                        Button(loc.t("cancelBtn"), role: .cancel) {}
                    } message: {
                        Text(loc.t("resignConfirmText"))
                    }
                reviewButton
            }
        }
    }

    // MARK: Chat

    private var chatSheet: some View {
        let messages = mp.chatMessages.filter { $0.mine || !mp.opponentMuted }
        let name = mp.opponentName.isEmpty ? loc.t("mpOpponent") : mp.opponentName
        return VStack(spacing: 12) {
            HStack {
                Text(loc.t("chatTitle")).font(Theme.font(22, .heavy)).foregroundColor(Theme.ink)
                Spacer()
                HStack(spacing: 6) {
                    Circle().fill(mp.opponentOnline ? Theme.good : Theme.inkFaint).frame(width: 8, height: 8)
                    Text(loc.t(mp.opponentOnline ? "mpOpponentOnline" : "mpOpponentOffline").replacingOccurrences(of: "{name}", with: name))
                        .font(Theme.font(12)).foregroundColor(Theme.inkDim)
                }
            }
            .padding(.top, 18)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 6) {
                        if messages.isEmpty {
                            Text(loc.t("chatEmpty")).font(Theme.font(14)).foregroundColor(Theme.inkFaint).padding(.top, 30)
                        }
                        ForEach(messages) { msg in
                            Text(msg.text)
                                .font(Theme.font(15))
                                .foregroundColor(msg.mine ? Theme.onAccent : Theme.ink)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(msg.mine ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.surfaceHi))
                                )
                                .frame(maxWidth: .infinity, alignment: msg.mine ? .trailing : .leading)
                                .id(msg.id)
                        }
                    }
                }
                .onChange(of: mp.chatMessages.count) { _ in
                    seenIncoming = mp.chatMessages.filter { !$0.mine }.count
                    if let last = mp.chatMessages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
            }
            HStack(spacing: 8) {
                Button { mp.opponentMuted.toggle() } label: {
                    Label(loc.t(mp.opponentMuted ? "chatUnmute" : "chatMute"), systemImage: mp.opponentMuted ? "speaker.wave.2.fill" : "speaker.slash.fill")
                }
                .font(Theme.font(13, .medium)).foregroundColor(Theme.inkDim)
                Spacer()
                Button { showReportConfirm = true } label: {
                    Label(loc.t("chatReport"), systemImage: "flag.fill")
                }
                .font(Theme.font(13, .medium)).foregroundColor(Theme.danger)
            }
            .confirmationDialog(loc.t("chatReportConfirm"), isPresented: $showReportConfirm, titleVisibility: .visible) {
                Button(loc.t("chatReport"), role: .destructive) { reportOpponent() }
                Button(loc.t("cancelBtn"), role: .cancel) {}
            }
            HStack(spacing: 8) {
                TextField(loc.t("chatPlaceholder"), text: $chatText)
                    .font(Theme.font(15))
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(Capsule().fill(Theme.surfaceHi).overlay(Capsule().stroke(Theme.stroke, lineWidth: 1)))
                    .accessibilityIdentifier("chat-text")
                Button {
                    mp.sendChat(chatText)
                    chatText = ""
                } label: {
                    Image(systemName: "paperplane.fill").foregroundColor(Theme.onAccent)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(Theme.accent))
                }
                .disabled(chatText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel(loc.t("chatSend"))
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .background(Theme.bg.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear { seenIncoming = mp.chatMessages.filter { !$0.mine }.count }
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

    // MARK: Promotion sheet

    private struct PromoIdentifiable: Identifiable { let id = 0 }
    private var promotionSheetBinding: Binding<PromoIdentifiable?> {
        Binding(
            get: { vm.promotionCandidates != nil ? PromoIdentifiable() : nil },
            set: { if $0 == nil { vm.promotionCandidates = nil } }
        )
    }

    private var promotionSheet: some View {
        VStack(spacing: 18) {
            Text(loc.t("promoTitle")).font(Theme.font(18, .bold)).foregroundColor(Theme.ink)
            HStack(spacing: 12) {
                ForEach([PieceType.queen, .rook, .bishop, .knight], id: \.self) { type in
                    Button {
                        vm.choosePromotion(type)
                    } label: {
                        PieceIcon(type: type, color: vm.game.turn, size: 44)
                            .frame(width: 68, height: 68)
                            .background(
                                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surfaceHi)
                                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                            )
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel(spokenPiece(type, vm.game.turn, loc.language))
                    .accessibilityIdentifier("promo-\(type.rawValue)")
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg.ignoresSafeArea())
        .presentationDetents([.height(190)])
    }

    // MARK: Result sheets

    private func resultCard(symbol: String, title: String, text: String, celebrate: Bool = false, @ViewBuilder buttons: () -> some View) -> some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .bold))
                .foregroundColor(Theme.onAccent)
                .frame(width: 72, height: 72)
                .background(Circle().fill(Theme.accent))
                .shadow(color: Theme.violet.opacity(0.5), radius: 18)
                .accessibilityHidden(true)
            Text(title).font(Theme.font(26, .heavy)).foregroundColor(Theme.ink).multilineTextAlignment(.center)
            Text(text).font(Theme.font(15)).foregroundColor(Theme.inkDim).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 10) { buttons() }.padding(.top, 8)
        }
        .padding(24)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay { if celebrate { ConfettiView() } }
        .background(Theme.bg.ignoresSafeArea())
        .presentationDetents([.height(430), .large])
        .presentationDragIndicator(.visible)
    }

    private struct ResultIdentifiable: Identifiable { let id: String }
    private var multiplayerResultBinding: Binding<ResultIdentifiable?> {
        Binding(
            get: { vm.multiplayerResult == dismissedResult ? nil : vm.multiplayerResult.map { ResultIdentifiable(id: $0) } },
            set: { if $0 == nil { dismissedResult = vm.multiplayerResult } }
        )
    }

    private func multiplayerResultSheet(_ wrapped: ResultIdentifiable) -> some View {
        let result = wrapped.id
        let resignedColor = result.hasPrefix("resign-") ? PieceColor(rawValue: String(result.suffix(1))) : nil
        let iWon = resignedColor != nil && resignedColor != vm.networkColor
        return resultCard(symbol: iWon ? "crown.fill" : "flag.fill",
                          title: loc.t(iWon ? "resultOpponentResignedTitle" : "resultYouResignedTitle"),
                          text: loc.t(iWon ? "resultOpponentResignedText" : "resultYouResignedText"), celebrate: iWon) {
            if vm.game.history.count >= 2 {
                Button(loc.t("coachReview")) { openCoach() }.buttonStyle(PrimaryButtonStyle())
            }
            Button(loc.t("backToMenu")) {
                dismissedResult = vm.multiplayerResult
                mp.leaveRoom()
                onBackToMenu()
            }.buttonStyle(SecondaryButtonStyle(fullWidth: true))
        }
    }

    /// How the game ended, for the sheet and for the top bar once the sheet is closed.
    private var resultInfo: (symbol: String, title: String, text: String) {
        let status = vm.statusText
        let winnerText = loc.t(status.winner == .white ? "resultCheckmateWhite" : "resultCheckmateBlack")
        if status.key == "checkmate" {
            // Against the bot the result is personal, and a loss points to the Coach.
            let text = vm.mode == .bot ? loc.t(status.winner == vm.playerColor ? "resultBotWon" : "resultBotLost") : winnerText
            return ("crown.fill", loc.t("resultCheckmateTitle"), text)
        } else if status.key == "stalemate" {
            return ("equal", loc.t("resultStalemateTitle"), loc.t("resultStalemateText"))
        } else if status.key == "timeout" {
            return ("clock.fill", loc.t("resultTimeTitle"), winnerText)
        } else if status.key == "timeoutDraw" {
            return ("equal", loc.t("resultDrawMatTitle"), loc.t("resultTimeDraw"))
        } else if vm.game.result == .draw50 {
            return ("equal", loc.t("resultDraw50Title"), loc.t("resultDraw50Text"))
        } else if vm.game.result == .drawRepetition {
            return ("equal", loc.t("resultDrawRepTitle"), loc.t("resultDrawRepText"))
        }
        return ("equal", loc.t("resultDrawMatTitle"), loc.t("resultDrawMatText"))
    }

    private var resultSheet: some View {
        let info = resultInfo
        // A win is the player's own against the bot or online; on a shared device somebody always won.
        let winner = vm.statusText.winner
        let mine: PieceColor? = vm.mode == .bot ? vm.playerColor : (vm.mode == .multiplayer ? vm.networkColor : winner)
        return resultCard(symbol: info.symbol, title: info.title, text: info.text, celebrate: winner != nil && winner == mine) {
            if vm.game.history.count >= 2 {
                Button(loc.t("coachReview")) { openCoach() }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("result-coach-review")
            }
            HStack(spacing: 10) {
                // An online match can't be restarted in place — the room is over.
                if vm.mode != .multiplayer {
                    Button(loc.t("newGame")) { vm.showResult = false; restart() }.buttonStyle(SecondaryButtonStyle(fullWidth: true))
                }
                Button(loc.t("backToMenu")) {
                    vm.showResult = false
                    leave()
                }.buttonStyle(SecondaryButtonStyle(fullWidth: true))
            }
        }
    }
}
