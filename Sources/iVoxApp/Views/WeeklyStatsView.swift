import IVoxCore
import SwiftUI

/// Sidebar block from mockup B: "This week 5h 24m", 7 day bars, streak.
struct WeeklyStatsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let days = ListeningStats.minutesPerDay(model.log, endingOn: Date())
        let total = days.reduce(0) { $0 + $1.minutes }
        let peak = max(1, days.map(\.minutes).max() ?? 1)
        let streak = ListeningStats.streak(model.log, today: Date())
        VStack(alignment: .leading, spacing: 8) {
            Text("This week").font(.callout).foregroundStyle(.secondary)
            Text(Format.duration(total * 60)).font(.system(size: 26, weight: .regular, design: .serif))
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                    VStack(spacing: 5) {
                        Capsule()
                            .fill(Theme.accent.opacity(i == days.count - 1 ? 1 : 0.55))
                            .frame(width: 9, height: day.minutes > 0 ? max(4, 52 * day.minutes / peak) : 2)
                        Text(day.date.formatted(.dateTime.weekday(.narrow)))
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .help("\(day.date.formatted(.dateTime.weekday(.wide))): \(Format.listened(day.minutes * 60))")
                }
            }
            .frame(height: 72, alignment: .bottom)
            if streak > 0 {
                Label("\(streak)-day streak", systemImage: "headphones")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Theme.accent)
            } else {
                Text("Sync after listening to start a streak").font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
