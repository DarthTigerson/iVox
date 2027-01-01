import Charts
import IVoxCore
import SwiftUI

/// Listening stats: headline numbers, this week and the last 30 days (Audiobookshelf stats, all devices;
/// the iPod sync log when the server stats aren't loaded).
struct StatsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if !model.isLoggedIn {
                ContentUnavailableView {
                    Label("No listening stats yet", systemImage: "chart.bar.xaxis")
                } description: {
                    Text("Connect to Audiobookshelf to see how much you listen, on every device.")
                } actions: {
                    Button("Open Server Settings") { model.selection = .server }.buttonStyle(.borderedProminent)
                }
            } else {
                content
            }
        }
        .navigationTitle("Listening stats")
    }

    private var content: some View {
        let week = model.weekDays
        let month = model.listeningDays(30)
        let weekTotal = week.reduce(0) { $0 + $1.minutes }
        let monthTotal = month.reduce(0) { $0 + $1.minutes }
        return ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 14) {
                    StatTile(title: "Total listening", value: model.serverStats.map { Format.duration($0.totalTime) } ?? "—",
                             detail: model.serverStats == nil ? "Needs Audiobookshelf stats" : "All time, all devices")
                    StatTile(title: "Today", value: Format.duration(model.todayMinutes * 60), detail: "So far")
                    StatTile(title: "Current streak", value: model.streakDays == 1 ? "1 day" : "\(model.streakDays) days",
                             detail: model.streakDays > 0 ? "Keep it going" : "Listen today to start one")
                    StatTile(title: "Last 30 days", value: Format.duration(monthTotal * 60),
                             detail: "\(Format.duration(monthTotal * 60 / 30)) a day on average")
                }
                ChartCard(title: "This week", total: weekTotal) {
                    DayBars(days: week, label: .weekday)
                }
                ChartCard(title: "Last 30 days", total: monthTotal) {
                    DayBars(days: month, label: .dayOfMonth)
                }
                if model.serverStats == nil {
                    Label("Showing what iVox synced off your iPod. Audiobookshelf stats will appear once they load.",
                          systemImage: "info.circle")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            .padding(26)
            .frame(maxWidth: 900, alignment: .leading)
        }
    }
}

/// A headline number.
struct StatTile: View {
    var title: String
    var value: String
    var detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.callout.weight(.medium)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 28, weight: .regular, design: .serif)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct ChartCard<Chart: View>: View {
    var title: String
    var total: Double
    @ViewBuilder var chart: Chart

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(Theme.serif(.title2))
                Spacer()
                Text(Format.duration(total * 60)).font(.callout.weight(.medium)).foregroundStyle(.secondary).monospacedDigit()
            }
            chart.frame(height: 170)
        }
        .padding(16)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Minutes per day as bars in the accent colour; today at full strength.
struct DayBars: View {
    enum DayLabel { case weekday, dayOfMonth }
    var days: [ListeningStats.Day]
    var label: DayLabel

    var body: some View {
        let today = days.last?.date
        Chart(days, id: \.date) { day in
            BarMark(x: .value("Day", day.date, unit: .day), y: .value("Minutes", day.minutes))
                .foregroundStyle(Color.accentColor.opacity(day.date == today ? 1 : 0.6))
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4))
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(.quaternary)
                AxisValueLabel {
                    if let m = value.as(Double.self) { Text(Format.duration(m * 60)) }
                }
            }
        }
        .chartXAxis {
            switch label {
            case .weekday:
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
                }
            case .dayOfMonth:
                AxisMarks(values: .stride(by: .day, count: 5)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated), centered: true)
                }
            }
        }
        .accessibilityLabel("Minutes listened per day")
    }
}
