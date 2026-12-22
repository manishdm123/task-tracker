/// Whether to show last week's summary card (spec 12.6). The weeks are Monday day keys.
public func shouldShowWeeklySummary(thisWeek: Int, lastDismissedWeek: Int?, lastWeekCompletions: Int) -> Bool {
    lastDismissedWeek != thisWeek && lastWeekCompletions > 0
}
