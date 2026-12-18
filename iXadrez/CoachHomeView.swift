import SwiftUI

/// The Coach tab: accuracy over recent games, the patterns that cost the most, and past reviews.
struct CoachHomeView: View {
    @ObservedObject var loc = Loc.shared
    @ObservedObject var store = CoachStore.shared
    var onOpenReview: (SavedReview) -> Void
    var onImport: ([MoveRecord], PieceColor?) -> Void
    @State private var showImport = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                TabTitle(title: loc.t("coachProgressTitle"), subtitle: loc.t("coachOnDevice"))

                if store.reviews.isEmpty {
                    VStack(spacing: 12) {
                        IconTile(symbol: "chart.line.uptrend.xyaxis", size: 64)
                        Text(loc.t("coachEmptyTitle")).font(Theme.font(18, .bold)).foregroundColor(Theme.ink)
                        Text(loc.t("coachNoGames"))
                            .font(Theme.font(14)).foregroundColor(Theme.inkDim).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .card(padding: 24)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("coach-empty")
                } else {
                    accuracyCard
                    if !store.topThemes.isEmpty { patternsCard }
                    pastGames
                }

                Button { showImport = true } label: {
                    Label(loc.t("importBtn"), systemImage: "square.and.arrow.down")
                }
                .buttonStyle(SecondaryButtonStyle(fullWidth: true))
                .accessibilityIdentifier("import-pgn")
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 28)
            .readable()
        }
        .sheet(isPresented: $showImport) { ImportGameView(onImport: onImport) }
    }

    private var accuracyCard: some View {
        // Oldest on the left, so the bars read as a trend.
        let recent = Array(store.reviews.prefix(10).reversed())
        return HStack(spacing: 18) {
            AccuracyRing(value: store.recentAccuracy ?? 0, size: 104, lineWidth: 10)
            VStack(alignment: .leading, spacing: 10) {
                Text(loc.t("coachRecentAccuracy")).font(Theme.font(14, .semibold)).foregroundColor(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(recent) { review in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Theme.accent)
                            .opacity(0.4 + 0.6 * Double(review.accuracy) / 100)
                            .frame(maxWidth: 14)
                            .frame(height: max(5, CGFloat(review.accuracy) * 0.5))
                    }
                }
                .frame(height: 50, alignment: .bottom)
                .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .card(padding: 18)
    }

    private var patternsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionLabel(loc.t("coachYourPatterns"))
            ForEach(store.topThemes.prefix(3), id: \.theme) { item in
                HStack(alignment: .top, spacing: 12) {
                    Text("×\(item.count)")
                        .font(Theme.font(14, .heavy)).foregroundColor(Theme.danger)
                        .frame(width: 42, height: 32)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.danger.opacity(0.14)))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(loc.t("theme_" + item.theme.rawValue)).font(Theme.font(15, .bold)).foregroundColor(Theme.ink)
                        Text(loc.t("tip_" + item.theme.rawValue)).font(Theme.font(13)).foregroundColor(Theme.inkDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var pastGames: some View {
        VStack(spacing: 10) {
            SectionLabel(loc.t("coachPastGames")).padding(.top, 6)
            ForEach(store.reviews) { review in
                Button { onOpenReview(review) } label: {
                    HStack(spacing: 14) {
                        AccuracyRing(value: review.accuracy, size: 50, lineWidth: 5)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(review.date.formatted(.dateTime.day().month(.abbreviated).year().hour().minute()
                                .locale(loc.locale))).font(Theme.font(14, .semibold)).foregroundColor(Theme.ink)
                            Text(subtitle(review)).font(Theme.font(12)).foregroundColor(Theme.inkDim).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.inkFaint)
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity)
                    .card(padding: 12, radius: 18)
                }
                .buttonStyle(PressableStyle())
                .contextMenu {
                    Button(role: .destructive) { store.delete(review) } label: { Label(loc.t("coachDelete"), systemImage: "trash") }
                }
            }
        }
    }

    private func subtitle(_ review: SavedReview) -> String {
        let side: String
        switch review.playerColor {
        case "w": side = loc.t("coachPlayWhite")
        case "b": side = loc.t("coachPlayBlack")
        default: side = loc.t("coachBothSides")
        }
        let moves = loc.count((review.moves.split(separator: ",").count + 1) / 2, one: "coachMoveOne", many: "coachMovesN")
        let mistakes = loc.count(review.mistakes, one: "coachMistakeOne", many: "coachMistakesN")
        return "\(side) · \(moves) · \(mistakes)"
    }
}
