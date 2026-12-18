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
        VStack(spacing: 0) {
            ScreenHeader(title: loc.t("trainTitle"), onBack: onBack)
            if exercise != nil {
                VStack(spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.surfaceHi)
                            Capsule().fill(Theme.accent)
                                .frame(width: geo.size.width * CGFloat(index + (phase == .solved || phase == .revealed ? 1 : 0)) / CGFloat(max(1, queue.count)))
                                .animation(.easeOut(duration: 0.3), value: phase)
                        }
                    }
                    .frame(height: 6)
                    .accessibilityHidden(true)
                    Text("\(index + 1) / \(queue.count)").font(Theme.font(12, .semibold)).foregroundColor(Theme.inkFaint)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .accessibilityIdentifier("training-progress")
                }
                .padding(.horizontal, 20)
                .readable()
            }
            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 14) {
                        if let exercise {
                            promptCard(exercise)
                            board(side: min(geo.size.width - 32, geo.size.height * 0.66, 600))
                            feedbackCard(exercise)
                            buttons(exercise)
                        } else if loaded {
                            doneCard
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 28)
                    .readable()
                }
            }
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
        HStack(spacing: 12) {
            PieceIcon(type: .king, color: start.turn, size: 26)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.surfaceHi))
            VStack(alignment: .leading, spacing: 3) {
                Text(loc.t(start.turn == .white ? "trainWhite" : "trainBlack")).font(Theme.font(17, .bold)).foregroundColor(Theme.ink)
                Text(origin(exercise)).font(Theme.font(13)).foregroundColor(Theme.inkDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 14)
        .accessibilityElement(children: .combine)
    }

    private func origin(_ exercise: Exercise) -> String {
        guard let played = exercise.played,
              let record = CoachStore.decode(exercise.moves.isEmpty ? played : exercise.moves + "," + played).last else { return loc.t("trainClassic") }
        return loc.t("trainFromGame").replacingOccurrences(of: "{move}", with: sanText(record.san, loc.language))
    }

    private func board(side: CGFloat) -> some View {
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
        .frame(width: max(160, side), height: max(160, side))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("training-board")
    }

    private func feedbackLine(_ symbol: String, _ text: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol).foregroundColor(color).accessibilityHidden(true)
            Text(text).foregroundColor(color).fontWeight(.bold)
        }
    }

    @ViewBuilder
    private func feedbackCard(_ exercise: Exercise) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            switch phase {
            case .solving:
                Text(hintShown ? hintText(exercise) : loc.t("trainFind")).foregroundColor(Theme.inkDim)
            case .checking:
                HStack(spacing: 8) {
                    ProgressView().tint(Theme.cyan)
                    Text(loc.t("trainChecking")).foregroundColor(Theme.inkDim)
                }
            case .wrong:
                feedbackLine("xmark.circle.fill", loc.t("trainWrong"), Theme.danger)
                if hintShown { Text(hintText(exercise)).foregroundColor(Theme.inkDim) }
            case .solved:
                feedbackLine("checkmark.circle.fill", "\(answer): " + loc.t("trainRight"), Theme.good)
                if let theme = exercise.theme { Text(loc.t("tip_" + theme.rawValue)).foregroundColor(Theme.inkDim) }
            case .revealed:
                feedbackLine("eye.fill", loc.t("trainSolution").replacingOccurrences(of: "{move}", with: answer), Theme.gold)
                if let theme = exercise.theme { Text(loc.t("tip_" + theme.rawValue)).foregroundColor(Theme.inkDim) }
            }
        }
        .font(Theme.font(15))
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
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
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("training-next")
        } else {
            HStack(spacing: 10) {
                Button {
                    hintShown = true
                    firstTry = false
                } label: {
                    Label(loc.t("hintBtn"), systemImage: "lightbulb.fill")
                }
                .buttonStyle(SecondaryButtonStyle(fullWidth: true, tint: Theme.gold)).disabled(hintShown || phase == .checking)
                Button { reveal(exercise) } label: {
                    Label(loc.t("trainShow"), systemImage: "eye.fill")
                }
                .buttonStyle(SecondaryButtonStyle(fullWidth: true)).disabled(phase == .checking)
            }
        }
    }

    private var doneCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark")
                .font(.system(size: 30, weight: .heavy))
                .foregroundColor(Theme.onAccent)
                .frame(width: 72, height: 72)
                .background(Circle().fill(Theme.accent))
                .accessibilityHidden(true)
            Text(loc.t("trainDone")).font(Theme.font(22, .heavy)).foregroundColor(Theme.ink)
            Text(loc.t("trainDoneText")).font(Theme.font(14)).foregroundColor(Theme.inkDim).multilineTextAlignment(.center)
            if let next = store.nextDue {
                Text(loc.t("trainNextDate").replacingOccurrences(of: "{date}", with: next.formatted(.dateTime.day().month(.wide).locale(loc.locale))))
                    .font(Theme.font(13, .semibold)).foregroundColor(Theme.ink)
            }
            if store.mastered > 0 {
                Text(loc.t("trainMastered").replacingOccurrences(of: "{n}", with: "\(store.mastered)")).font(Theme.font(13, .semibold)).foregroundColor(Theme.ink)
            }
            Button(loc.t("backToMenu")) { onBack() }.buttonStyle(SecondaryButtonStyle(fullWidth: true)).padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .card(padding: 24)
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
}
