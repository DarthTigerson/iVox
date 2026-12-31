import SwiftUI

/// Use `@ViewState` instead of `@State` in this target.
///
/// The macOS 27 SDK declares `State` as both a property wrapper and an attached macro, and `@State`
/// resolves to the macro, whose plugin (SwiftUIMacros) ships only with Xcode.app. Command Line Tools
/// can't expand it, so the alias makes the attribute resolve to the plain property wrapper.
typealias ViewState = SwiftUI.State
