import Charts
import SwiftUI
import TrackerCore

/// The History tab (spec 14): figures and completions of a week, month or year.
struct OverviewHistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var period = StatsPeriod.week
    /// 0 is the current period, -1 one earlier.
    @State private var offset = 0
    @State private var loaded: Loaded?

    private static let freeze = Color(hex: "#c9b9ff")

    /// The report together with the choice it was loaded for.
    private struct Loaded {
        let period: StatsPeriod
        let offset: Int
        let report: StatsReport
    }

    private struct LoadKey: Hashable {
        let period: StatsPeriod
        let offset: Int
        let revision: Int
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // The arrows move below the switch in a narrow column.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    periodPicker
                    Spacer()
                    stepper
                }
                VStack(alignment: .leading, spacing: 8) {
                    periodPicker
                    stepper
                }
            }
            if let loaded {
                kpiCards(loaded)
                chartCard(loaded)
            }
        }
        .task(id: LoadKey(period: period, offset: offset, revision: model.revision)) { load() }
    }

    private func load() {
        do {
            loaded = Loaded(period: period, offset: offset,
                            report: try model.stats.report(period, offset: offset))
        } catch {
            model.lastError = String(describing: error)
        }
    }

    // MARK: Period

    private var periodPicker: some View {
        // A new kind of period starts at the current one.
        Picker("Period", selection: Binding(get: { period }, set: { period = $0; offset = 0 })) {
            ForEach(StatsPeriod.allCases, id: \.self) { Text(name($0).capitalized).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }

    private var stepper: some View {
        HStack(spacing: 8) {
            arrow("chevron.left", label: "Previous \(name(period))") { offset -= 1 }
            if let loaded {
                Text(periodLabel(loaded))
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                    .fixedSize()
            }
            arrow("chevron.right", label: "Next \(name(period))") { offset += 1 }
                .disabled(offset >= 0)
        }
    }

    private func arrow(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(width: 16, height: 16)
        }
        .help(label)
        .accessibilityLabel(label)
    }

    private func name(_ p: StatsPeriod) -> String {
        switch p {
        case .week: "week"
        case .month: "month"
        case .year: "year"
        }
    }

    private func periodLabel(_ l: Loaded) -> String {
        let first = l.report.current.first, last = l.report.current.last
        switch l.period {
        case .week:
            let start = date(first), end = date(last)
            let startText = first.month == last.month
                ? model.format(start) { $0.day() }
                : model.format(start) { $0.day().month(.wide) }
            let endText = last.year == model.today.year
                ? model.format(end) { $0.day().month(.wide) }
                : model.format(end) { $0.day().month(.wide).year() }
            return "\(startText) – \(endText)"
        case .month: return model.format(date(first)) { $0.month(.wide).year() }
        case .year: return model.format(date(first)) { $0.year() }
        }
    }

    private func date(_ day: Day) -> Date { day.startDate(in: model.calendar) }

    // MARK: KPI cards

    private func kpiCards(_ l: Loaded) -> some View {
        let now = l.report.current, before = l.report.previous
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12, alignment: .top)],
                         alignment: .leading, spacing: 12) {
            kpi("Tasks done", "\(now.done)", "\(now.planned) planned",
                now.done - before.done, l)
            if model.gamificationEnabled {
                kpi("XP earned", "\(now.xp)", nil, now.xp - before.xp, l)
                kpi("Daily goal", "\(now.goalDaysMet) of \(counted(now.goalDaysElapsed, "day"))",
                    now.freezesUsed > 0 ? counted(now.freezesUsed, "freeze") : nil,
                    now.goalDaysMet - before.goalDaysMet, l)
            }
            kpi("Rescued", "\(now.rescued)", nil, now.rescued - before.rescued, l)
        }
    }

    private func kpi(_ title: String, _ value: String, _ detail: String?,
                     _ change: Int, _ l: Loaded) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(Theme.muted)
            (Text(value).font(.title2.bold()).foregroundStyle(Theme.text)
                + Text(detail.map { " · \($0)" } ?? "").font(.caption).foregroundStyle(Theme.muted))
                .fixedSize(horizontal: false, vertical: true)
            Text(changeText(change, l))
                .font(.caption)
                .foregroundStyle(change > 0 ? Theme.success : Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .overviewCard()
    }

    /// A lower figure is stated plainly, never in a warning colour.
    private func changeText(_ change: Int, _ l: Loaded) -> String {
        let other = l.offset < 0 ? "the \(name(l.period)) before" : "last \(name(l.period))"
        if change > 0 { return "+\(change) vs \(other)" }
        if change == 0 { return "same as \(other)" }
        return "\(-change) fewer than \(other)"
    }

    // MARK: Chart

    private func chartCard(_ l: Loaded) -> some View {
        let bars = l.report.current.bars
        let labels = Dictionary(uniqueKeysWithValues: bars.compactMap { bar in
            axisLabel(bar, l.period).map { (String(bar.first.key), $0) }
        })
        // At least 4, so the axis keeps whole numbers when there is little to show.
        let top = max(bars.map(\.count).max() ?? 0, 4)
        return VStack(alignment: .leading, spacing: 10) {
            Text(l.period == .year ? "Completions per week" : "Completions per day")
                .font(.headline)
                .foregroundStyle(Theme.text)
            Chart(bars, id: \.first.key) { bar in
                BarMark(x: .value("Date", String(bar.first.key)),
                        y: .value("Completions", height(bar, top: top)),
                        width: .ratio(0.7))
                    .foregroundStyle(color(bar))
                    .accessibilityLabel(barLabel(bar, l.period))
                    // The count, not the height: a freeze stub is not a completion.
                    .accessibilityValue("\(bar.count)")
            }
            .chartYScale(domain: 0...top)
            .chartXAxis {
                AxisMarks(values: bars.map { String($0.first.key) }.filter { labels[$0] != nil }) { value in
                    AxisValueLabel {
                        if let key = value.as(String.self), let text = labels[key] {
                            Text(text).foregroundStyle(Theme.muted)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine().foregroundStyle(Theme.line)
                    AxisValueLabel().foregroundStyle(Theme.muted)
                }
            }
            .frame(height: 180)
            if model.gamificationEnabled && l.period != .year {
                legend(showOpen: bars.contains { $0.status == .open })
            }
        }
        .overviewCard()
    }

    /// Every day of a week, every seventh day of a month, the first week of each month of a year.
    private func axisLabel(_ bar: StatsBar, _ period: StatsPeriod) -> String? {
        switch period {
        case .week: model.format(date(bar.first)) { $0.weekday(.abbreviated) }
        case .month: bar.first.day % 7 == 1 ? "\(bar.first.day)" : nil
        case .year:
            bar.first.day == 1 || bar.first.month != bar.last.month
                ? model.format(date(bar.last)) { $0.month(.narrow) }
                : nil
        }
    }

    /// A used freeze with no completions gets a short stub, so it can be seen. A miss does not.
    private func height(_ bar: StatsBar, top: Int) -> Double {
        model.gamificationEnabled && bar.status == .frozen && bar.count == 0
            ? Double(top) * 0.04
            : Double(bar.count)
    }

    private func color(_ bar: StatsBar) -> Color {
        guard model.gamificationEnabled else { return Theme.accent }
        return switch bar.status {
        case .met: Theme.success
        case .frozen: Self.freeze
        case .missed: Theme.line
        // An inactive day has no completions, so it draws nothing.
        case .open, .inactive, nil: Theme.accent
        }
    }

    private func barLabel(_ bar: StatsBar, _ period: StatsPeriod) -> String {
        let day = switch period {
        case .week: model.format(date(bar.first)) { $0.weekday(.wide) }
        case .month: model.format(date(bar.first)) { $0.day().month(.wide) }
        case .year: "Week of \(model.format(date(bar.first)) { $0.day().month(.wide) })"
        }
        var parts = [day, counted(bar.count, "completion")]
        if model.gamificationEnabled {
            switch bar.status {
            case .met: parts.append("goal met")
            case .frozen: parts.append("freeze used")
            case .missed: parts.append("goal missed")
            case .open: parts.append("goal still open")
            case .inactive, nil: break
            }
        }
        return parts.joined(separator: ", ")
    }

    private func legend(showOpen: Bool) -> some View {
        var items = [("Goal met", Theme.success), ("Freeze", Self.freeze), ("Missed", Theme.line)]
        if showOpen { items.append(("Today", Theme.accent)) }
        let entry = { (item: (String, Color)) in
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(item.1)
                    .frame(width: 9, height: 9)
                Text(item.0).fixedSize()
            }
        }
        // Two columns when one line does not fit.
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                ForEach(items, id: \.0) { entry($0) }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), alignment: .leading)],
                      alignment: .leading, spacing: 4) {
                ForEach(items, id: \.0) { entry($0) }
            }
        }
        .font(.caption)
        .foregroundStyle(Theme.muted)
    }
}
