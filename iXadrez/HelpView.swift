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
        bodyPt: "No fim de uma partida (ou a meio, nos jogos locais), toca em “Rever com o Treinador”. O motor analisa cada lance no teu dispositivo e classifica-o: melhor lance, bom, imprecisão (?!), erro (?) ou erro grave (??). Para cada erro, explica o que aconteceu, por exemplo uma peça que ficou sem defesa, um garfo ou um mate que escapou, e mostra a verde o lance que devias ter jogado. “Repetir este momento” recomeça a partida na posição antes do erro, para tentares de novo.\n\nNo menu, o cartão Treinador mostra a tua precisão nas últimas partidas e os erros que mais se repetem, com uma dica para cada um. Também podes importar uma partida em PGN, jogada noutra app ou site, e exportar as tuas.",
        bodyEn: "At the end of a game (or midway, in local games), tap “Review with the Coach”. The engine analyses every move on your device and grades it: best move, good, inaccuracy (?!), mistake (?) or blunder (??). For each mistake it explains what happened, such as a piece left undefended or a fork or mate that was missed, and shows in green the move you should have played. “Retry this moment” restarts the game from the position before the mistake so you can try again.\n\nOn the menu, the Coach card shows your accuracy over recent games and the mistakes you repeat most, with a tip for each. You can also import a game in PGN, played in another app or site, and export your own."
    ),
    HelpBlock(
        titlePt: "Controlos", titleEn: "Controls",
        bodyPt: "Inverter — roda o tabuleiro 180°.\nVoltar Atrás / Avançar — desfaz ou refaz a tua última jogada (Contra o Bot).\nPista — mostra primeiro a peça a mover e, ao segundo toque, o lance (Contra o Bot).\nDesistir — abandona a partida (Multijogador).\nNovo Jogo — reinicia a partida atual.\nMenu — volta ao menu principal; a partida fica guardada para continuares depois.\n🔊 — liga/desliga o som.\n🇵🇹/🇬🇧 — muda o idioma entre Português e Inglês.",
        bodyEn: "Flip — rotates the board 180°.\nUndo / Redo — takes back or replays your last move (Vs Bot).\nHint — shows the piece to move first and, on the second tap, the move (Vs Bot).\nResign — concedes the game (Multiplayer).\nNew Game — restarts the current match.\nMenu — returns to the main menu; the game is kept so you can continue later.\n🔊 — toggles sound on/off.\n🇵🇹/🇬🇧 — switches the language between Portuguese and English."
    ),
]

struct HelpView: View {
    @ObservedObject var loc = Loc.shared
    var onBackToMenu: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text(loc.t("helpTitle"))
                    .font(Theme.soraExtraBold(28))
                    .foregroundColor(Theme.goldSoft)

                ForEach(0..<helpBlocks.count, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(helpBlocks[i].title(loc.language))
                            .font(Theme.sora(16, weight: .bold))
                            .foregroundColor(Theme.goldSoft)
                        Text(helpBlocks[i].body(loc.language))
                            .font(Theme.sora(14))
                            .foregroundColor(Theme.inkDim)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Theme.panel).overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.panelBorder, lineWidth: 1)))
                }

                Button(loc.t("backToMenu")) { onBackToMenu() }.buttonStyle(GhostButtonStyle())
            }
            .padding(20)
        }
    }
}
