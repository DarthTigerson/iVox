import IVoxCore
import SwiftUI

/// Compact sidebar stats: "This week 5h 24m", 7 day bars, streak · today.
struct WeeklyStatsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let days = model.weekDays
        let total = days.reduce(0) { $0 + $1.minutes }
        let peak = max(1, days.map(\.minutes).max() ?? 1)
        let streak = model.streakDays
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("This week").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Text(Format.duration(total * 60)).font(.system(.title3, design: .serif)).monospacedDigit()
            }
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                    VStack(spacing: 3) {
                        Capsule()
                            .fill(Color.accentColor.opacity(i == days.count - 1 ? 1 : 0.5))
                            .frame(width: 7, height: day.minutes > 0 ? max(3, 30 * day.minutes / peak) : 2)
                        Text(day.date.formatted(.dateTime.weekday(.narrow)))
                            .font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 44, alignment: .bottom)
            HStack(spacing: 4) {
                if streak > 0 {
                    Label("\(streak)-day streak", systemImage: "flame.fill").foregroundStyle(Theme.accentText)
                } else {
                    Text("No streak yet").foregroundStyle(.secondary)
                }
                Text("·").foregroundStyle(.tertiary)
                Text("\(Format.duration(model.todayMinutes * 60)) today").foregroundStyle(.secondary)
            }
            .font(.caption.weight(.medium))
            .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}
