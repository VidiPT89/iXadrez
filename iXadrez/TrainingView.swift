import SwiftUI

/// Solves one exercise after another: the player's own mistakes first, then the starters.
struct TrainingView: View {
    @ObservedObject var loc = Loc.shared
    @ObservedObject var store = TrainingStore.shared
    var onBack: () -> Void

    private enum Phase: Equatable { case solving, checking, wrong, solved, revealed }

    /// Fixed when the session starts, so answers don't reshuffle what's left.
    @State private var queue: [Exercise] = []
    @State private var index = 0
    @State private var start = ChessGame()
    @State private var game = ChessGame()
    @State private var pieces: [PieceInstance] = []
    @State private var phase: Phase = .solving
    @State private var firstTry = true
    @State private var hintShown = false
    @State private var selected: Square? = nil
    @State private var legalTargets: [Move] = []
    @State private var answer = ""
    @State private var loaded = false

    private var exercise: Exercise? { queue.indices.contains(index) ? queue[index] : nil }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 4) {
                    Text(loc.t("trainTitle")).font(Theme.soraExtraBold(28)).foregroundColor(Theme.goldSoft)
                        .multilineTextAlignment(.center)
                    if exercise != nil {
                        Text("\(index + 1) / \(queue.count)").font(Theme.sora(13)).foregroundColor(Theme.inkDim)
                            .accessibilityIdentifier("training-progress")
                    }
                }
                if let exercise {
                    promptCard(exercise)
                    board
                    feedbackCard(exercise)
                    buttons(exercise)
                } else if loaded {
                    doneCard
                }
                Button(loc.t("backToMenu")) { onBack() }.buttonStyle(GhostButtonStyle())
            }
            .padding(20)
        }
        .onAppear {
            guard !loaded else { return }
            queue = store.due()
            load()
            loaded = true
        }
    }

    private func load() {
        guard let exercise else { return }
        start = ChessGame()
        for record in CoachStore.decode(exercise.moves) {
            start.makeMove(from: record.from, to: record.to, promotion: record.promotion)
        }
        phase = .solving
        firstTry = true
        hintShown = false
        answer = ""
        reset()
    }

    private func reset() {
        game = start.clone()
        pieces = PieceInstance.fresh(from: game.board)
        selected = nil
        legalTargets = []
    }

    private func bestMove(_ exercise: Exercise) -> Move? {
        start.allLegalMoves(for: start.turn).first { $0.from.name + $0.to.name + ($0.promotion?.rawValue ?? "") == exercise.best }
    }

    private var canPlay: Bool { phase == .solving || phase == .wrong }

    // MARK: Cards

    private func promptCard(_ exercise: Exercise) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(loc.t(start.turn == .white ? "trainWhite" : "trainBlack")).font(Theme.sora(17, weight: .bold)).foregroundColor(Theme.ink)
            Text(origin(exercise)).font(Theme.sora(13)).foregroundColor(Theme.inkDim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(PanelBackground())
    }

    private func origin(_ exercise: Exercise) -> String {
        guard let played = exercise.played,
              let record = CoachStore.decode(exercise.moves.isEmpty ? played : exercise.moves + "," + played).last else { return loc.t("trainClassic") }
        return loc.t("trainFromGame").replacingOccurrences(of: "{move}", with: sanText(record.san, loc.language))
    }

    private var board: some View {
        let hintSquare = hintShown && canPlay ? exercise.flatMap(bestMove)?.from : nil
        return ChessBoardView(
            pieces: pieces,
            selected: selected,
            legalTargets: legalTargets,
            lastMove: game.history.last.map { ($0.from, $0.to) },
            checkSquare: game.isInCheck(game.turn) ? game.findKing(game.turn) : nil,
            hint: hintSquare.map { ($0, nil) },
            flipped: start.turn == .black,
            onTap: tap,
            canDrag: { canPlay && $0.color == start.turn },
            onDragStart: select,
            onDrop: { from, to in
                let moves = game.legalMoves(from: from).filter { $0.to == to }
                if moves.isEmpty { if to != from { deselect() } } else { play(moves) }
            }
        )
        .frame(width: boardSize, height: boardSize)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("training-board")
    }

    @ViewBuilder
    private func feedbackCard(_ exercise: Exercise) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            switch phase {
            case .solving:
                Text(hintShown ? hintText(exercise) : loc.t("trainFind")).foregroundColor(Theme.inkDim)
            case .checking:
                HStack(spacing: 8) {
                    ProgressView().tint(Theme.gold)
                    Text(loc.t("trainChecking")).foregroundColor(Theme.inkDim)
                }
            case .wrong:
                Text("✗ " + loc.t("trainWrong")).foregroundColor(Theme.danger).fontWeight(.bold)
                if hintShown { Text(hintText(exercise)).foregroundColor(Theme.inkDim) }
            case .solved:
                Text("✓ \(answer): " + loc.t("trainRight")).foregroundColor(Theme.hint).fontWeight(.bold)
                if let theme = exercise.theme { Text(loc.t("tip_" + theme.rawValue)).foregroundColor(Theme.inkDim) }
            case .revealed:
                Text(loc.t("trainSolution").replacingOccurrences(of: "{move}", with: answer)).foregroundColor(Theme.goldSoft).fontWeight(.bold)
                if let theme = exercise.theme { Text(loc.t("tip_" + theme.rawValue)).foregroundColor(Theme.inkDim) }
            }
        }
        .font(Theme.sora(14))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(PanelBackground())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("training-feedback")
    }

    private func hintText(_ exercise: Exercise) -> String {
        guard let theme = exercise.theme else { return loc.t("trainHintPiece") }
        return loc.t("tip_" + theme.rawValue)
    }

    @ViewBuilder
    private func buttons(_ exercise: Exercise) -> some View {
        if phase == .solved || phase == .revealed {
            Button(loc.t(index + 1 < queue.count ? "trainNext" : "trainFinish")) {
                index += 1
                load()
            }
            .buttonStyle(GoldButtonStyle())
            .accessibilityIdentifier("training-next")
        } else {
            HStack(spacing: 10) {
                Button(loc.t("hintBtn")) {
                    hintShown = true
                    firstTry = false
                }
                .buttonStyle(GhostButtonStyle()).disabled(hintShown || phase == .checking)
                Button(loc.t("trainShow")) { reveal(exercise) }
                    .buttonStyle(GhostButtonStyle()).disabled(phase == .checking)
            }
        }
    }

    private var doneCard: some View {
        VStack(spacing: 10) {
            Text("🎯").font(Theme.sora(44))
            Text(loc.t("trainDone")).font(Theme.sora(18, weight: .bold)).foregroundColor(Theme.goldSoft)
            Text(loc.t("trainDoneText")).font(Theme.sora(14)).foregroundColor(Theme.inkDim).multilineTextAlignment(.center)
            if let next = store.nextDue {
                Text(loc.t("trainNextDate").replacingOccurrences(of: "{date}", with: next.formatted(.dateTime.day().month(.wide).locale(loc.locale))))
                    .font(Theme.sora(13)).foregroundColor(Theme.ink)
            }
            if store.mastered > 0 {
                Text(loc.t("trainMastered").replacingOccurrences(of: "{n}", with: "\(store.mastered)")).font(Theme.sora(13)).foregroundColor(Theme.ink)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(PanelBackground())
        .accessibilityIdentifier("training-done")
    }

    // MARK: Playing

    private func tap(_ square: Square) {
        guard canPlay else { return }
        let moves = legalTargets.filter { $0.to == square }
        if selected != nil, !moves.isEmpty { return play(moves) }
        if game.pieceAt(square.r, square.c)?.color == game.turn { select(square) } else { deselect() }
    }

    private func select(_ square: Square) {
        guard canPlay, selected != square else { return }
        selected = square
        legalTargets = game.legalMoves(from: square)
        Haptics.select()
    }

    private func deselect() {
        selected = nil
        legalTargets = []
    }

    private func play(_ candidates: [Move]) {
        guard canPlay, let exercise else { return }
        // Promotions take the piece of the solution when the squares match, a queen otherwise.
        let move = candidates.first { $0.from.name + $0.to.name + ($0.promotion?.rawValue ?? "") == exercise.best } ?? candidates[0]
        let isBest = move == bestMove(exercise)
        guard let record = show(move) else { return }
        answer = sanText(record.san, loc.language)
        if isBest || record.status == "checkmate" { return finish(exercise) }

        // More than one move can be good: ask the engine before calling it wrong.
        phase = .checking
        let position = start.clone()
        let id = exercise.id
        DispatchQueue.global(qos: .userInitiated).async {
            let result = ChessAI.analyse(game: position, played: (move.from, move.to, move.promotion))
            let good = (result.played ?? .min) >= result.score - 30
            DispatchQueue.main.async {
                guard self.exercise?.id == id, phase == .checking else { return }
                if good { return finish(exercise) }
                firstTry = false
                phase = .wrong
                Haptics.warning()
                reset()
            }
        }
    }

    @discardableResult
    private func show(_ move: Move) -> MoveRecord? {
        guard let record = game.makeMove(from: move.from, to: move.to, promotion: move.promotion) else { return nil }
        pieces = PieceInstance.fresh(from: game.board)
        deselect()
        if move.capture { SoundEngine.shared.playCapture() } else { SoundEngine.shared.playMove() }
        return record
    }

    private func finish(_ exercise: Exercise) {
        phase = .solved
        Haptics.success()
        store.record(exercise, solvedAtFirstTry: firstTry)
    }

    private func reveal(_ exercise: Exercise) {
        guard let best = bestMove(exercise) else { return }
        reset()
        if let record = show(best) { answer = sanText(record.san, loc.language) }
        phase = .revealed
        store.record(exercise, solvedAtFirstTry: false)
    }

    private var boardSize: CGFloat {
        let screen = UIScreen.main.bounds
        return min(screen.width - 40, screen.height * 0.5, 640)
    }
}
