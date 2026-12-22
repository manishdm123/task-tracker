import AppKit
import SwiftUI

/// Gives a task list the keyboard focus.
@MainActor
final class ListFocus {
    fileprivate weak var view: NSView?

    func take() { view?.window?.makeFirstResponder(view) }
}

/// An invisible view that is first responder while a list has the keyboard, and handles
/// ⌘A (Edit > Select All) and Esc for it. It is an AppKit view because a SwiftUI
/// `.focusable` view in a split view column stops getting commands after a page change:
/// the window's hosting view then becomes first responder instead.
struct ListKeyTarget: NSViewRepresentable {
    let focus: ListFocus
    let canSelectAll: () -> Bool
    let onSelectAll: () -> Void
    /// Returns false when there is nothing to clear; Esc then goes on to the next responder.
    let onEscape: () -> Bool

    func makeNSView(context: Context) -> KeyView {
        let view = KeyView()
        view.setAccessibilityElement(false)
        return view
    }

    func updateNSView(_ view: KeyView, context: Context) {
        view.target = self
        focus.view = view
    }

    final class KeyView: NSView, NSUserInterfaceValidations {
        fileprivate var target: ListKeyTarget?

        override var acceptsFirstResponder: Bool { true }

        /// Clicks and Tab do not land here; the list calls `ListFocus.take()`.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override var canBecomeKeyView: Bool { false }

        /// False while a dialog or popover is open, so the list behind it does not change.
        private var ownsKeyboard: Bool {
            guard let window else { return false }
            return window.isKeyWindow && window.attachedSheet == nil && window.firstResponder === self
        }

        override func selectAll(_ sender: Any?) {
            if ownsKeyboard { target?.onSelectAll() }
        }

        func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
            item.action != #selector(selectAll(_:)) || (ownsKeyboard && target?.canSelectAll() == true)
        }

        override func keyDown(with event: NSEvent) {
            if event.charactersIgnoringModifiers == "\u{1b}", ownsKeyboard, target?.onEscape() == true { return }
            super.keyDown(with: event)
        }
    }
}
