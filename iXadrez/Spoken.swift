import Foundation

/// "cavalo branco" / "white knight", for VoiceOver.
func spokenPiece(_ type: PieceType, _ color: PieceColor, _ lang: AppLanguage) -> String {
    guard lang == .pt else { return (color == .white ? "white " : "black ") + ChessCoach.nameEn(type) }
    let name = String(ChessCoach.article(type).dropFirst(2))
    let feminine = type == .rook || type == .queen
    return name + (color == .white ? (feminine ? " branca" : " branco") : (feminine ? " preta" : " preto"))
}

/// "cavalo branco de g1 para f3, xeque" / "white knight from g1 to f3, check".
func spokenMove(_ record: MoveRecord, _ lang: AppLanguage) -> String {
    let pt = lang == .pt
    var text: String
    switch record.castle {
    case "K": text = pt ? "roque pequeno" : "castles kingside"
    case "Q": text = pt ? "roque grande" : "castles queenside"
    default:
        text = spokenPiece(record.piece, record.color, lang) + (pt ? " de " : " from ") + record.from.name
        text += (record.capture ? (pt ? " captura em " : " takes on ") : (pt ? " para " : " to ")) + record.to.name
        if let promotion = record.promotion {
            text += (pt ? ", promove a " : ", promotes to ") + (pt ? String(ChessCoach.article(promotion).dropFirst(2)) : ChessCoach.nameEn(promotion))
        }
    }
    switch record.status {
    case "check": text += pt ? ", xeque" : ", check"
    case "checkmate": text += pt ? ", xeque-mate" : ", checkmate"
    default: break
    }
    return text
}
