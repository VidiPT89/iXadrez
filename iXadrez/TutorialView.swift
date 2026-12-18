import SwiftUI

struct Lesson {
    let titlePt: String, titleEn: String
    let textPt: String, textEn: String
    let setup: () -> ChessGame
    let goalPt: String, goalEn: String
    /// True when the position after the player's move meets the goal.
    let reached: (ChessGame) -> Bool

    func title(_ lang: AppLanguage) -> String { lang == .pt ? titlePt : titleEn }
    func text(_ lang: AppLanguage) -> String { lang == .pt ? textPt : textEn }
    func goal(_ lang: AppLanguage) -> String { lang == .pt ? goalPt : goalEn }
}

private func customGame(_ pieces: [(String, PieceType, PieceColor)], turn: PieceColor = .white,
                        castling: CastlingRights = CastlingRights(wK: false, wQ: false, bK: false, bQ: false)) -> ChessGame {
    var board: Board = Array(repeating: Array(repeating: nil, count: 8), count: 8)
    let files = Array("abcdefgh")
    for (square, type, color) in pieces {
        let chars = Array(square)
        let file = files.firstIndex(of: chars[0])!
        let rank = 8 - Int(String(chars[1]))!
        board[rank][file] = Piece(type: type, color: color)
    }
    let g = ChessGame()
    g.board = board
    g.turn = turn
    g.castling = castling
    g.enPassant = nil
    g.history = []
    return g
}

let lessons: [Lesson] = [
    Lesson(
        titlePt: "1. Como as peças se movem", titleEn: "1. How the pieces move",
        textPt: "Cada peça move-se de forma diferente. O peão avança uma casa (duas no primeiro lance) e captura na diagonal. O cavalo salta em 'L'. O bispo move-se na diagonal. A torre move-se em linha reta. A dama combina torre e bispo. O rei move-se uma casa em qualquer direção.\n\nToca numa peça do tabuleiro para veres exatamente para onde ela pode ir.",
        textEn: "Every piece moves differently. The pawn advances one square (two on its first move) and captures diagonally. The knight jumps in an 'L' shape. The bishop moves diagonally. The rook moves in straight lines. The queen combines rook and bishop. The king moves one square in any direction.\n\nTap a piece on the board to see exactly where it can go.",
        setup: { customGame([("d4", .knight, .white), ("b6", .bishop, .white), ("g2", .rook, .white), ("a2", .pawn, .white), ("f6", .queen, .black), ("e8", .king, .black)]) },
        goalPt: "Dá xeque ao rei preto com a torre.", goalEn: "Give check to the black king with the rook.",
        reached: { $0.isInCheck(.black) && $0.history.last?.piece == .rook }
    ),
    Lesson(
        titlePt: "2. Regras especiais", titleEn: "2. Special rules",
        textPt: "O roque move o rei duas casas em direção à torre (e a torre salta para o outro lado do rei), desde que nenhum dos dois se tenha mexido e as casas entre eles estejam livres e fora de ataque.\n\nO en passant permite a um peão capturar um peão adversário que acabou de avançar duas casas, como se tivesse avançado só uma.\n\nUm peão que chega à última fileira é promovido — normalmente a dama.\n\nXeque é quando o rei está sob ataque; xeque-mate é quando não há forma de escapar; afogamento é quando o jogador não tem lances legais mas não está em xeque — resulta em empate.\n\nToca no rei para veres o roque para os dois lados.",
        textEn: "Castling moves the king two squares toward a rook (and the rook jumps to the other side of the king), as long as neither has moved and the squares between them are empty and not under attack.\n\nEn passant lets a pawn capture an enemy pawn that just advanced two squares, as if it had only moved one.\n\nA pawn reaching the last rank is promoted — usually to a queen.\n\nCheck is when the king is under attack; checkmate is when there is no way to escape; stalemate is when a player has no legal move but isn't in check — the game is a draw.\n\nTap the king to see castling on both sides.",
        setup: { customGame([("e1", .king, .white), ("h1", .rook, .white), ("a1", .rook, .white), ("e8", .king, .black)],
                                castling: CastlingRights(wK: true, wQ: true, bK: false, bQ: false)) },
        goalPt: "Faz roque para qualquer um dos lados.", goalEn: "Castle to either side.",
        reached: { $0.history.last?.castle != nil }
    ),
    Lesson(
        titlePt: "3. Princípios de abertura", titleEn: "3. Opening principles",
        textPt: "Controla o centro (casas d4, d5, e4, e5) com peões e peças. Desenvolve cavalos e bispos cedo, antes da dama. Roca cedo para pores o rei em segurança. Evita mover a mesma peça várias vezes na abertura e não saias com a dama demasiado cedo — ela pode ser atacada e perder tempo.",
        textEn: "Control the center (the d4, d5, e4, e5 squares) with pawns and pieces. Develop knights and bishops early, before the queen. Castle early to keep your king safe. Avoid moving the same piece multiple times in the opening, and don't bring your queen out too soon — it can be attacked and lose you tempo.",
        setup: {
            let g = ChessGame()
            for (from, to) in [((6, 4), (4, 4)), ((1, 4), (3, 4)), ((7, 6), (5, 5)), ((0, 1), (2, 2))] {
                g.makeMove(from: Square(r: from.0, c: from.1), to: Square(r: to.0, c: to.1))
            }
            return g
        },
        goalPt: "Desenvolve o bispo do lado do rei.", goalEn: "Develop the king's bishop.",
        reached: { $0.history.last?.piece == .bishop }
    ),
    Lesson(
        titlePt: "4. Táticas básicas", titleEn: "4. Basic tactics",
        textPt: "Garfo: uma peça ataca duas peças adversárias ao mesmo tempo (o cavalo é excelente nisto). Cravo: uma peça não se pode mover porque exporia uma peça mais valiosa atrás dela. Espeto: como o cravo, mas a peça mais valiosa está à frente e é forçada a mover-se, expondo a de trás. Ataque descoberto: mover uma peça revela o ataque de outra peça escondida atrás.\n\nJoga o cavalo para e5 e repara: ataca o rei e a torre ao mesmo tempo — um garfo.",
        textEn: "Fork: one piece attacks two enemy pieces at once (the knight is excellent at this). Pin: a piece can't move because it would expose a more valuable piece behind it. Skewer: like a pin, but the more valuable piece is in front and forced to move, exposing the one behind it. Discovered attack: moving one piece reveals an attack from another piece hidden behind it.\n\nMove the knight to e5 and notice it attacks the king and the rook at once — a fork.",
        setup: { customGame([("c4", .knight, .white), ("g1", .king, .white), ("d7", .king, .black), ("f7", .rook, .black)]) },
        goalPt: "Faz o garfo com o cavalo.", goalEn: "Play the knight fork.",
        reached: { $0.history.last?.to == Square(r: 3, c: 4) }
    ),
    Lesson(
        titlePt: "5. Finais básicos", titleEn: "5. Basic endgames",
        textPt: "Com rei e dama contra rei sozinho, encurrala o rei adversário para a margem do tabuleiro usando a dama a uma 'distância de cavalo', trazendo o teu rei para ajudar a dar o mate.\n\nOposição: em finais de rei e peão, ter o teu rei diretamente à frente do rei adversário (com uma casa de intervalo) força-o a recuar.\n\nUm peão passado (sem peões adversários a travá-lo nas colunas vizinhas) é um trunfo enorme — protege-o e empurra-o para promoção.",
        textEn: "With king and queen versus a lone king, herd the enemy king to the edge of the board using the queen at a 'knight's distance', and bring your own king up to help deliver mate.\n\nOpposition: in king-and-pawn endgames, having your king directly facing the enemy king (with one square between them) forces it to give way.\n\nA passed pawn (with no enemy pawns able to stop it on neighboring files) is a huge asset — protect it and push it toward promotion.",
        setup: { customGame([("e6", .king, .white), ("b7", .queen, .white), ("e8", .king, .black)]) },
        goalPt: "Dá xeque-mate num só lance.", goalEn: "Give checkmate in one move.",
        reached: { $0.result == .checkmate }
    ),
]

/// Which lessons the player has completed, kept between sessions.
enum LessonProgress {
    static let key = "xadrez-lessons-done"

    static func done(_ raw: String) -> Set<Int> { Set(raw.split(separator: ",").compactMap { Int($0) }) }

    static func adding(_ index: Int, to raw: String) -> String {
        done(raw).union([index]).sorted().map(String.init).joined(separator: ",")
    }
}

struct TutorialView: View {
    @ObservedObject var loc = Loc.shared
    @AppStorage(LessonProgress.key) private var doneRaw = ""
    var onBackToMenu: () -> Void

    @State private var index: Int
    @State private var game: ChessGame
    @State private var selected: Square? = nil
    @State private var legalTargets: [Move] = []
    @State private var pieces: [PieceInstance] = []
    private enum Outcome { case none, missed, reached }
    @State private var outcome: Outcome = .none
    @State private var attempt = 0

    init(startIndex: Int = 0, onBackToMenu: @escaping () -> Void) {
        let first = lessons.indices.contains(startIndex) ? startIndex : 0
        _index = State(initialValue: first)
        _game = State(initialValue: lessons[first].setup())
        self.onBackToMenu = onBackToMenu
    }

    var body: some View {
        let done = LessonProgress.done(doneRaw)
        return VStack(spacing: 0) {
            ScreenHeader(title: loc.t("modeTutorial"), subtitle: "\(index + 1) / \(lessons.count)", onBack: onBackToMenu)
            HStack(spacing: 6) {
                ForEach(0..<lessons.count, id: \.self) { i in
                    Button { select(i) } label: {
                        Capsule()
                            .fill(i == index ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(done.contains(i) ? Theme.good.opacity(0.7) : Theme.surfaceHi))
                            .frame(height: 6)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(lessons[i].title(loc.language))
                    .accessibilityAddTraits(i == index ? [.isSelected] : [])
                }
            }
            .padding(.horizontal, 20)
            .readable()

            GeometryReader { geo in
                ScrollView {
                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(lessons[index].title(loc.language))
                                .font(Theme.font(22, .heavy))
                                .foregroundColor(Theme.ink)
                            Text(lessons[index].text(loc.language))
                                .font(Theme.font(15))
                                .foregroundColor(Theme.inkDim)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()

                        goalCard

                        ChessBoardView(
                            pieces: pieces,
                            selected: selected,
                            legalTargets: legalTargets,
                            lastMove: outcome == .none ? nil : game.history.last.map { ($0.from, $0.to) },
                            onTap: tap,
                            canDrag: { outcome == .none && $0.color == game.turn },
                            onDragStart: { if selected != $0 { tap($0) } },
                            onDrop: { from, to in if to != from { tap(to) } }
                        )
                        .frame(width: max(160, min(geo.size.width - 32, 520)), height: max(160, min(geo.size.width - 32, 520)))
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("chess-board")

                        HStack(spacing: 10) {
                            Button(loc.t("prevLesson")) { select(index - 1) }
                                .buttonStyle(SecondaryButtonStyle(fullWidth: true)).disabled(index == 0)
                            if index == lessons.count - 1 {
                                Button(loc.t("trainFinish")) { onBackToMenu() }.buttonStyle(PrimaryButtonStyle())
                            } else {
                                Button(loc.t("nextLesson")) { select(index + 1) }.buttonStyle(PrimaryButtonStyle())
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 28)
                    .readable()
                }
            }
        }
        .onAppear { if pieces.isEmpty { resetBoard() } }
    }

    private var goalCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: outcome == .reached ? "checkmark.circle.fill" : "target")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(outcome == .reached ? AnyShapeStyle(Theme.good) : AnyShapeStyle(Theme.accent))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(lessons[index].goal(loc.language)).font(Theme.font(16, .bold)).foregroundColor(Theme.ink)
                switch outcome {
                case .none: Text(loc.t("lessonHintClick")).foregroundColor(Theme.inkDim)
                case .missed: Text(loc.t("lessonMissed")).foregroundColor(Theme.danger)
                case .reached: Text(loc.t("lessonReached")).foregroundColor(Theme.good)
                }
            }
            .font(Theme.font(13))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("lesson-goal")
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 14, highlighted: outcome == .none)
    }

    private func resetBoard() {
        attempt += 1
        game = lessons[index].setup()
        pieces = PieceInstance.fresh(from: game.board)
        outcome = .none
        selected = nil
        legalTargets = []
    }

    private func select(_ newIndex: Int) {
        guard newIndex >= 0, newIndex < lessons.count else { return }
        index = newIndex
        resetBoard()
    }

    private func tap(_ square: Square) {
        // After reaching the goal, a tap sets the board up again for another go.
        if outcome == .reached { return resetBoard() }
        guard outcome == .none else { return }
        if let sel = selected, legalTargets.contains(where: { $0.to == square }) {
            let promotion = legalTargets.first { $0.to == square }?.promotion
            guard game.makeMove(from: sel, to: square, promotion: promotion) != nil else { return }
            pieces = PieceInstance.fresh(from: game.board)
            selected = nil
            legalTargets = []
            SoundEngine.shared.playMove()
            if lessons[index].reached(game) {
                outcome = .reached
                doneRaw = LessonProgress.adding(index, to: doneRaw)
                Haptics.success()
            } else {
                outcome = .missed
                let current = attempt
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    if attempt == current { resetBoard() }
                }
            }
            return
        }
        if let piece = game.pieceAt(square.r, square.c), piece.color == game.turn {
            selected = square
            legalTargets = game.legalMoves(from: square)
        } else {
            selected = nil
            legalTargets = []
        }
    }
}
