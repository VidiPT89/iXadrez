import SwiftUI
import Combine

/// Post-game review: grades every move, explains the mistakes and lets the player retry them.
struct CoachView: View {
    @ObservedObject var loc = Loc.shared
    let records: [MoveRecord]
    /// The color the user played; nil when both sides were played on this device.
    let playerColor: PieceColor?
    var onTrain: () -> Void = {}
    var onRetry: (([MoveRecord]) -> Void)? = nil
    var onBack: () -> Void

    @State private var report: CoachReport? = nil
    @State private var progress: Double = 0
    /// Selected ply; -1 is the starting position.
    @State private var ply: Int = -1
    @State private var confirmRetry = false
    @State private var playing = false
    private let ticker = Timer.publish(every: 1.3, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: loc.t("coachTitle"), subtitle: report?.opening?.name(loc.language) ?? loc.t("coachOnDevice"), onBack: onBack)
            if let report {
                GeometryReader { geo in
                    ScrollView {
                        VStack(spacing: 14) {
                            summaryCard(report)
                            board(report, side: min(geo.size.width - 32, geo.size.height * 0.62, 600))
                            navigation(report)
                            explanationCard(report)
                            graphCard(report)
                            keyMomentsCard(report)
                            allMovesCard(report)
                            VStack(spacing: 10) {
                                if report.moves.contains(where: { isMine($0) && $0.quality >= .mistake }) {
                                    Button(loc.t("modeTraining")) { onTrain() }.buttonStyle(PrimaryButtonStyle())
                                }
                                ShareLink(item: pgn) { Label(loc.t("coachExport"), systemImage: "square.and.arrow.up") }
                                    .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                                    .accessibilityIdentifier("export-pgn")
                            }
                            .padding(.top, 4)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                        .padding(.bottom, 28)
                        .readable()
                    }
                }
            } else {
                analysing
            }
        }
        .onAppear(perform: analyse)
        .onReceive(ticker) { _ in
            guard playing, let report else { return }
            if ply < report.moves.count - 1 { ply += 1 }
            if ply >= report.moves.count - 1 { playing = false }
        }
    }

    private var analysing: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle().stroke(Theme.surfaceHi, lineWidth: 10)
                Circle().trim(from: 0, to: max(0.02, progress))
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.25), value: progress)
                Text("\(Int(progress * 100))%").font(Theme.font(26, .heavy)).foregroundColor(Theme.ink)
            }
            .frame(width: 120, height: 120)
            .accessibilityHidden(true)
            Text(loc.t("coachAnalysing")).font(Theme.font(15)).foregroundColor(Theme.inkDim).multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("coach-analysing")
    }

    private func analyse() {
        guard report == nil else { return }
        let records = records, playerColor = playerColor
        DispatchQueue.global(qos: .userInitiated).async {
            let result = ChessCoach.review(records) { value in
                DispatchQueue.main.async { progress = value }
            }
            DispatchQueue.main.async {
                CoachStore.shared.save(report: result, records: records, playerColor: playerColor)
                TrainingStore.shared.add(from: result, records: records, playerColor: playerColor)
                report = result
                ply = result.moves.firstIndex { isMine($0) && $0.quality >= .mistake } ?? -1
            }
        }
    }

    private func isMine(_ move: CoachMoveReview) -> Bool {
        playerColor == nil || move.record.color == playerColor
    }

    private var pgn: String {
        func name(_ color: PieceColor) -> String { playerColor == color ? loc.t("coachYou") : loc.t(color == .white ? "whitePlayer" : "blackPlayer") }
        return PGN.export(records, white: name(.white), black: name(.black))
    }

    // MARK: Cards

    private func graphCard(_ report: CoachReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(loc.t("coachGraph"))
            EvalGraph(moves: report.moves, ply: Binding(get: { ply }, set: { playing = false; ply = $0 }))
            Text(loc.t("coachGraphHelp")).font(Theme.font(12)).foregroundColor(Theme.inkFaint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func summaryCard(_ report: CoachReport) -> some View {
        HStack(spacing: 12) {
            accuracyColumn(.white, report.accuracyWhite, report)
            Rectangle().fill(Theme.stroke).frame(width: 1)
            accuracyColumn(.black, report.accuracyBlack, report)
        }
        .card(padding: 14)
    }

    private func accuracyColumn(_ color: PieceColor, _ accuracy: Int, _ report: CoachReport) -> some View {
        let side = loc.t(color == .white ? "whitePlayer" : "blackPlayer")
        return HStack(spacing: 12) {
            AccuracyRing(value: accuracy, size: 62, lineWidth: 6)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    PieceIcon(type: .king, color: color, size: 16)
                    Text(playerColor == color ? "\(side) · \(loc.t("coachYou"))" : side)
                        .font(Theme.font(13, .bold)).foregroundColor(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                }
                Text(loc.t("coachAccuracy")).font(Theme.font(11)).foregroundColor(Theme.inkFaint)
                HStack(spacing: 7) {
                    ForEach([MoveQuality.inaccuracy, .mistake, .blunder], id: \.self) { q in
                        Text("\(q.symbol) \(report.count(q, for: color))")
                            .font(Theme.font(12, .bold))
                            .foregroundColor(Self.color(q))
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func board(_ report: CoachReport, side: CGFloat) -> some View {
        let move = ply >= 0 ? report.moves[ply] : nil
        // With a suggestion, show the position before the move: the played move in yellow, the better one as a green arrow.
        let showBefore = move?.bestFrom != nil
        let boardIndex = move == nil ? 0 : (showBefore ? ply : ply + 1)
        let hint: (from: Square, to: Square?)? = move.flatMap { m in m.bestFrom.flatMap { from in m.bestTo.map { (from, $0) } } }
        return VStack(spacing: 8) {
            ChessBoardView(
                pieces: PieceInstance.fresh(from: report.boards[boardIndex]),
                lastMove: move.map { ($0.record.from, $0.record.to) },
                hint: hint,
                flipped: playerColor == .black
            )
            .frame(width: max(160, side), height: max(160, side))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("coach-board")
            if hint != nil {
                Text(loc.t("coachSuggested")).font(Theme.font(12)).foregroundColor(Theme.inkDim).multilineTextAlignment(.center)
            }
        }
    }

    private func navButton(_ symbol: String, label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surfaceHi))
                .opacity(disabled ? 0.35 : 1)
        }
        .buttonStyle(PressableStyle())
        .disabled(disabled)
        .accessibilityLabel(label)
    }

    private func navigation(_ report: CoachReport) -> some View {
        let last = report.moves.count - 1
        return HStack(spacing: 8) {
            navButton("backward.end.fill", label: loc.t("a11yFirst"), disabled: ply < 0) { playing = false; ply = -1 }
            navButton("chevron.left", label: loc.t("prevLesson"), disabled: ply < 0) { playing = false; ply = max(-1, ply - 1) }
            navButton(playing ? "pause.fill" : "play.fill", label: loc.t(playing ? "a11yPause" : "a11yPlay"), disabled: last < 0) {
                // From the end, playing starts the game over.
                if !playing, ply >= last { ply = -1 }
                playing.toggle()
            }
            .accessibilityIdentifier("coach-play")
            navButton("chevron.right", label: loc.t("nextLesson"), disabled: ply >= last) { playing = false; ply = min(last, ply + 1) }
                .accessibilityIdentifier("coach-next")
            navButton("forward.end.fill", label: loc.t("a11yLast"), disabled: ply >= last) { playing = false; ply = last }
        }
    }

    private func qualityBadge(_ quality: MoveQuality) -> some View {
        Text("\(quality.symbol) \(loc.t("q_" + quality.rawValue))".trimmingCharacters(in: .whitespaces))
            .font(Theme.font(12, .bold))
            .foregroundColor(Self.color(quality))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(Self.color(quality).opacity(0.15)))
    }

    private func explanationCard(_ report: CoachReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if ply >= 0 {
                let move = report.moves[ply]
                HStack {
                    Text("\(moveNumber(ply)) \(sanText(move.record.san, loc.language))").font(Theme.mono(19, .bold)).foregroundColor(Theme.ink)
                    Spacer()
                    qualityBadge(move.quality)
                }
                Text(move.text(loc.language)).font(Theme.font(15)).foregroundColor(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(loc.t("coachEval")): \(String(format: "%+.1f", Double(move.evalAfter) / 100))")
                    .font(Theme.font(12)).foregroundColor(Theme.inkFaint)
                if let onRetry, isMine(move), move.quality >= .inaccuracy {
                    Button {
                        if SavedGame.load() == nil { onRetry(Array(records.prefix(ply))) } else { confirmRetry = true }
                    } label: {
                        Label(loc.t("coachRetry"), systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(SecondaryButtonStyle(fullWidth: true, tint: Theme.cyan))
                    .accessibilityIdentifier("coach-retry")
                    .confirmationDialog(loc.t("replaceSaved"), isPresented: $confirmRetry, titleVisibility: .visible) {
                        Button(loc.t("replaceSavedYes"), role: .destructive) { onRetry(Array(records.prefix(ply))) }
                        Button(loc.t("cancelBtn"), role: .cancel) {}
                    }
                    .padding(.top, 2)
                }
            } else {
                Text(loc.t("coachStartTitle")).font(Theme.font(17, .bold)).foregroundColor(Theme.ink)
                Text(loc.t("coachStartText")).font(Theme.font(14)).foregroundColor(Theme.inkDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func keyMomentsCard(_ report: CoachReport) -> some View {
        let key = report.moves.filter { isMine($0) && $0.quality >= .inaccuracy }
        return VStack(alignment: .leading, spacing: 8) {
            SectionLabel(loc.t("coachKeyMoments"))
            if key.isEmpty {
                Label(loc.t("coachNoKeyMoments"), systemImage: "checkmark.seal.fill")
                    .font(Theme.font(14)).foregroundColor(Theme.good)
            }
            ForEach(key) { move in
                Button { playing = false; ply = move.id } label: {
                    HStack(spacing: 10) {
                        Text(move.quality.symbol).font(Theme.font(14, .heavy)).foregroundColor(Self.color(move.quality))
                            .frame(width: 34, height: 28)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Self.color(move.quality).opacity(0.15)))
                        Text("\(moveNumber(move.id)) \(sanText(move.record.san, loc.language))").font(Theme.mono(14, .semibold)).foregroundColor(Theme.ink)
                        if let theme = move.theme {
                            Text(loc.t("theme_" + theme.rawValue)).font(Theme.font(12)).foregroundColor(Theme.inkDim).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 7).padding(.horizontal, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(ply == move.id ? Theme.surfaceHi : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func allMovesCard(_ report: CoachReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(loc.t("coachAllMoves"))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 6)], alignment: .leading, spacing: 6) {
                ForEach(report.moves) { move in
                    Button { playing = false; ply = move.id } label: {
                        HStack(spacing: 3) {
                            Text("\(moveNumber(move.id))\(sanText(move.record.san, loc.language))").font(Theme.mono(13)).foregroundColor(Theme.ink)
                                .lineLimit(1).minimumScaleFactor(0.7)
                            if move.quality >= .inaccuracy {
                                Text(move.quality.symbol).font(Theme.mono(11, .bold)).foregroundColor(Self.color(move.quality))
                            }
                        }
                        .padding(.vertical, 6).padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(ply == move.id ? AnyShapeStyle(Theme.cyan.opacity(0.22)) : AnyShapeStyle(Theme.surfaceHi.opacity(0.6)))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: Helpers

    private func moveNumber(_ ply: Int) -> String {
        "\(ply / 2 + 1)\(ply % 2 == 0 ? "." : "…")"
    }

    static func color(_ quality: MoveQuality) -> Color {
        switch quality {
        case .best, .good: return Theme.good
        case .inaccuracy: return Theme.gold
        case .mistake: return Theme.orange
        case .blunder: return Theme.danger
        }
    }
}
