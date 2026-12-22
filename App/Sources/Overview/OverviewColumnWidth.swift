import AppKit
import SwiftUI

/// Widens the content column to 700 points while Overview shows (three cards in a row, also
/// with a permanent scroll bar) when the detail pane can spare them, and puts the earlier
/// width back on the other pages. SwiftUI reads a column's ideal width only at the first
/// layout, so this moves the divider of the enclosing `NSSplitView`, once per page change.
/// The user can drag the divider at any time; a width dragged in Overview is kept.
struct OverviewColumnWidth: NSViewRepresentable {
    let isOverview: Bool

    func makeNSView(context: Context) -> ColumnAnchor { ColumnAnchor() }

    func updateNSView(_ view: ColumnAnchor, context: Context) {
        guard view.isOverview != isOverview else { return }
        view.isOverview = isOverview
        // After this SwiftUI update, so the move does not start a layout inside it.
        DispatchQueue.main.async { view.adjustColumn() }
    }

    final class ColumnAnchor: NSView {
        private static let overviewWidth: CGFloat = 700
        private static let minDetailWidth: CGFloat = 240

        private static let widenedKey = "overviewColumnWidened"

        var isOverview = false
        /// The width set for Overview and the one before it; nil when the column was not widened.
        /// Stored, because AppKit also keeps the divider over a quit on Overview.
        private var widened: (to: Double, from: Double)? {
            get {
                let pair = UserDefaults.standard.array(forKey: Self.widenedKey) as? [Double]
                return pair?.count == 2 ? pair.map { ($0[0], $0[1]) } : nil
            }
            set { UserDefaults.standard.set(newValue.map { [$0.to, $0.from] }, forKey: Self.widenedKey) }
        }

        /// At launch, on another page: puts back a width that Overview left behind.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil, widened != nil else { return }
            DispatchQueue.main.async { [weak self] in self?.adjustColumn() }
        }

        func adjustColumn() {
            var ancestor = superview
            while let view = ancestor, !(view is NSSplitView) { ancestor = view.superview }
            guard let split = ancestor as? NSSplitView,
                  let column = split.arrangedSubviews.firstIndex(where: { isDescendant(of: $0) }),
                  column + 1 < split.arrangedSubviews.count else { return }
            let width = bounds.width
            var target = width
            if isOverview {
                // Already widened: keep the earlier width.
                if let widened, abs(width - widened.to) < 2 { return }
                let room = split.arrangedSubviews[column + 1].frame.width - Self.minDetailWidth
                target = max(width, min(Self.overviewWidth, width + room))
                widened = target > width ? (to: target, from: width) : nil
            } else if let widened {
                if abs(width - widened.to) < 2 { target = widened.from }
                self.widened = nil
            }
            guard target != width else { return }
            split.setPosition(split.arrangedSubviews[column].frame.maxX + target - width, ofDividerAt: column)
        }
    }
}
