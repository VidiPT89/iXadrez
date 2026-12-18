import SwiftUI

/// The Learn tab: the player's own mistakes to train, the lessons, and the rules.
struct LearnView: View {
    @ObservedObject var loc = Loc.shared
    @ObservedObject var training = TrainingStore.shared
    @AppStorage(LessonProgress.key) private var doneRaw = ""
    var onOpenTraining: () -> Void
    var onOpenLesson: (Int) -> Void
    var onOpenHelp: () -> Void

    var body: some View {
        let done = LessonProgress.done(doneRaw)
        return ScrollView {
            VStack(spacing: 16) {
                TabTitle(title: loc.t("learnTitle"), subtitle: loc.t("learnSubtitle"))
                trainingCard

                SectionLabel("\(loc.t("learnLessons")) · \(done.count)/\(lessons.count)").padding(.top, 6)
                VStack(spacing: 10) {
                    ForEach(lessons.indices, id: \.self) { i in lessonRow(i, done: done.contains(i)) }
                }

                Button(action: onOpenHelp) {
                    HStack(spacing: 14) {
                        IconTile(symbol: "book.closed.fill")
                        VStack(alignment: .leading, spacing: 3) {
                            Text(loc.t("setHelp")).font(Theme.font(16, .bold)).foregroundColor(Theme.ink)
                            Text(loc.t("modeHelpDesc")).font(Theme.font(13)).foregroundColor(Theme.inkDim)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.inkFaint)
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity)
                    .card(padding: 14, radius: 18)
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("mode-help")
                .padding(.top, 6)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 28)
            .readable()
        }
    }

    private var trainingCard: some View {
        let due = training.due().count
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                IconTile(symbol: "target", size: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(loc.t("modeTraining")).font(Theme.font(19, .heavy)).foregroundColor(Theme.ink)
                    Text(due == 0 ? loc.t("trainNoneDue") : loc.count(due, one: "trainDueOne", many: "trainDue"))
                        .font(Theme.font(13)).foregroundColor(Theme.inkDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            if training.mastered > 0 {
                Label(loc.t("trainMastered").replacingOccurrences(of: "{n}", with: "\(training.mastered)"), systemImage: "checkmark.seal.fill")
                    .font(Theme.font(13, .semibold)).foregroundColor(Theme.good)
            }
            Button(loc.t("trainStart"), action: onOpenTraining)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("learn-training")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 18, highlighted: due > 0)
    }

    private func lessonRow(_ i: Int, done: Bool) -> some View {
        // Titles are stored as "1. How the pieces move": the number goes in the badge.
        let title = lessons[i].title(loc.language)
        let name = title.split(separator: " ", maxSplits: 1).last.map(String.init) ?? title
        return Button { onOpenLesson(i) } label: {
            HStack(spacing: 14) {
                Text("\(i + 1)")
                    .font(Theme.font(17, .heavy))
                    .foregroundStyle(done ? AnyShapeStyle(Theme.onAccent) : AnyShapeStyle(Theme.accent))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(done ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.surfaceHi)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(Theme.font(16, .bold)).foregroundColor(Theme.ink).multilineTextAlignment(.leading)
                    Text(lessons[i].goal(loc.language)).font(Theme.font(13)).foregroundColor(Theme.inkDim).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: done ? "checkmark.circle.fill" : "chevron.right")
                    .font(.system(size: done ? 20 : 13, weight: .semibold))
                    .foregroundColor(done ? Theme.good : Theme.inkFaint)
                    .accessibilityLabel(done ? loc.t("lessonDone") : "")
                    .accessibilityHidden(!done)
            }
            .frame(maxWidth: .infinity)
            .card(padding: 14, radius: 18)
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("lesson-\(i)")
    }
}
