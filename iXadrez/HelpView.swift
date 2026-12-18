import SwiftUI

private struct HelpBlock {
    let titlePt: String, titleEn: String
    let bodyPt: String, bodyEn: String
    func title(_ lang: AppLanguage) -> String { lang == .pt ? titlePt : titleEn }
    func body(_ lang: AppLanguage) -> String { lang == .pt ? bodyPt : bodyEn }
}

private let helpBlocks: [HelpBlock] = [
    HelpBlock(
        titlePt: "Objetivo", titleEn: "Objective",
        bodyPt: "Dar xeque-mate ao rei adversário — colocá-lo sob ataque sem qualquer forma de escapar.",
        bodyEn: "Checkmate the opponent's king — put it under attack with no way to escape."
    ),
    HelpBlock(
        titlePt: "Como jogar", titleEn: "How to play",
        bodyPt: "Toca numa peça tua para a selecionar — os lances possíveis ficam marcados com um ponto (ou um anel, se for uma captura). Toca numa das casas marcadas, ou arrasta a peça até lá, para jogar. Toca noutra peça tua para trocar a seleção.",
        bodyEn: "Tap one of your pieces to select it — legal moves are marked with a dot (or a ring, for a capture). Tap a marked square, or drag the piece there, to play the move. Tap another of your pieces to change the selection."
    ),
    HelpBlock(
        titlePt: "Modos de jogo", titleEn: "Game modes",
        bodyPt: "• 1 vs 1 — dois jogadores alternam turnos no mesmo dispositivo, com ou sem relógio.\n• Contra o Bot — escolhe a tua cor e um de 5 níveis de dificuldade (Iniciante a Mestre).\n• Treinar os teus erros — resolve as posições em que falhaste nas tuas partidas; voltam ao fim de 1, 3, 7 e 21 dias, até as dominares.\n• Multijogador — joga online com um amigo: Jogo Rápido (sem código), criar uma sala e partilhar o código, ou entrar com um código. Inclui chat.\n• Tutorial — lições passo-a-passo sobre movimentação, regras especiais, aberturas, táticas e finais.",
        bodyEn: "• 1 vs 1 — two players take turns on the same device, with or without a clock.\n• Vs Bot — choose your side and one of 5 difficulty levels (Beginner to Master).\n• Train your mistakes — solve the positions you got wrong in your own games; they come back after 1, 3, 7 and 21 days until you master them.\n• Multiplayer — play online with a friend: Quick Play (no code), create a room and share its code, or join with a code. Includes chat.\n• Tutorial — step-by-step lessons on piece movement, special rules, openings, tactics and endgames."
    ),
    HelpBlock(
        titlePt: "Treinador", titleEn: "Coach",
        bodyPt: "No fim de uma partida (ou a meio, nos jogos locais), toca em “Rever com o Treinador” (ou em “Treinador”, por baixo do tabuleiro). O motor analisa cada lance no teu dispositivo e classifica-o: melhor lance, bom, imprecisão (?!), erro (?) ou erro grave (??). Para cada erro, explica o que aconteceu, por exemplo uma peça que ficou sem defesa, um garfo ou um mate que escapou, e mostra com uma seta verde o lance que devias ter jogado. “Repetir este momento” recomeça a partida na posição antes do erro, para tentares de novo.\n\nO separador Treinador mostra a tua precisão nas últimas partidas e os erros que mais se repetem, com uma dica para cada um. Também podes importar uma partida em PGN, jogada noutra app ou site, e exportar as tuas.",
        bodyEn: "At the end of a game (or midway, in local games), tap “Review with the Coach” (or “Coach”, below the board). The engine analyses every move on your device and grades it: best move, good, inaccuracy (?!), mistake (?) or blunder (??). For each mistake it explains what happened, such as a piece left undefended or a fork or mate that was missed, and shows with a green arrow the move you should have played. “Retry this moment” restarts the game from the position before the mistake so you can try again.\n\nThe Coach tab shows your accuracy over recent games and the mistakes you repeat most, with a tip for each. You can also import a game in PGN, played in another app or site, and export your own."
    ),
    HelpBlock(
        titlePt: "Controlos", titleEn: "Controls",
        bodyPt: "No topo do tabuleiro:\n• Seta — volta ao início; a partida fica guardada para continuares depois.\n• Setas cruzadas — roda o tabuleiro 180°.\n• Seta circular — recomeça a partida.\n\nPor baixo do tabuleiro:\n• Voltar / Avançar — desfaz ou refaz a última jogada (Contra o Bot e 1 vs 1 sem relógio).\n• Pista — mostra primeiro a peça a mover e, ao segundo toque, o lance (Contra o Bot).\n• Treinador — revê a partida.\n• Chat e Desistir — no Multijogador.\n\nNas Definições escolhes as cores do tabuleiro, as coordenadas, o som, a vibração e o idioma.",
        bodyEn: "Above the board:\n• Arrow — back to the start; the game is kept so you can continue later.\n• Crossed arrows — rotates the board 180°.\n• Circular arrow — restarts the game.\n\nBelow the board:\n• Undo / Redo — takes back or replays the last move (Vs Bot, and 1 vs 1 without a clock).\n• Hint — shows the piece to move first and, on the second tap, the move (Vs Bot).\n• Coach — reviews the game.\n• Chat and Resign — in Multiplayer.\n\nIn Settings you choose the board colors, coordinates, sound, haptics and language."
    ),
]

struct HelpView: View {
    @ObservedObject var loc = Loc.shared
    var onBackToMenu: () -> Void
    @State private var open: Set<Int> = [0, 1]

    private let symbols = ["flag.checkered", "hand.tap.fill", "square.grid.2x2.fill", "graduationcap.fill", "slider.horizontal.3"]

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: loc.t("helpTitle"), onBack: onBackToMenu)
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(0..<helpBlocks.count, id: \.self) { i in
                        let expanded = open.contains(i)
                        VStack(alignment: .leading, spacing: 12) {
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    if expanded { open.remove(i) } else { open.insert(i) }
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    IconTile(symbol: symbols[i % symbols.count], size: 38)
                                    Text(helpBlocks[i].title(loc.language)).font(Theme.font(17, .bold)).foregroundColor(Theme.ink)
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 13, weight: .bold)).foregroundColor(Theme.inkFaint)
                                        .rotationEffect(.degrees(expanded ? 180 : 0))
                                        .accessibilityHidden(true)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(.isHeader)
                            if expanded {
                                Text(helpBlocks[i].body(loc.language))
                                    .font(Theme.font(15))
                                    .foregroundColor(Theme.inkDim)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 28)
                .readable()
            }
        }
    }
}
