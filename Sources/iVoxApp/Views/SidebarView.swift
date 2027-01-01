import IVoxCore
import SwiftUI

/// Library and Sync history on top; stats, the iPod and the server status pinned at the bottom.
/// The whole sidebar sits on a soft tint of the system accent colour.
struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("libraryFilter") private var filter: ReadFilter = .all

    /// A sidebar row: a screen, or the Library filtered to a reading status.
    enum Item: Hashable { case screen(Screen), status(ReadFilter) }

    private static let statuses: [(ReadFilter, String, String)] = [
        (.reading, "In Progress", "clock.arrow.circlepath"),
        (.unread, "Not Started", "circle"),
        (.finished, "Finished", "checkmark.circle"),
    ]

    var body: some View {
        List(selection: selection) {
            Section {
                ForEach(Screen.navItems) { s in
                    if s == .onIPod {
                        Label(s.title, systemImage: s.symbol)
                            .badge(model.device?.books.count ?? 0)
                            .tag(Item.screen(s))
                    } else {
                        Label(s.title, systemImage: s.symbol).tag(Item.screen(s))
                    }
                }
            } header: {
                SidebarBrand()
            }
            if model.isLoggedIn, !model.books.isEmpty {
                Section("Collections") {
                    let counts = statusCounts
                    ForEach(Self.statuses, id: \.0) { f, title, symbol in
                        Label(title, systemImage: symbol)
                            .badge(counts[f] ?? 0)
                            .tag(Item.status(f))
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) { SidebarFooter() }
        .background(Color.accentColor.opacity(0.14))
        .navigationSplitViewColumnWidth(min: 210, ideal: 230, max: 290)
    }

    /// Library + a status filter shows as that status row; picking Library itself clears the filter.
    private var selection: Binding<Item?> {
        Binding {
            guard let s = model.selection else { return nil }
            if s == .library, filter != .all { return .status(filter) }
            return .screen(s)
        } set: { item in
            switch item {
            case .screen(let s):
                if s == .library { filter = .all; model.libraryDetail = nil }
                model.selection = s
            case .status(let f):
                filter = f
                model.libraryDetail = nil
                model.selection = .library
            case nil:
                break
            }
        }
    }

    private var statusCounts: [ReadFilter: Int] {
        var c: [ReadFilter: Int] = [:]
        for b in model.books {
            switch Shelf.status(b, progress: model.progress) {
            case .reading: c[.reading, default: 0] += 1
            case .unread: c[.unread, default: 0] += 1
            case .finished: c[.finished, default: 0] += 1
            }
        }
        return c
    }
}

/// "iVox" wordmark with the waveform logo at the top of the sidebar.
struct SidebarBrand: View {
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "waveform").foregroundStyle(Theme.accentText)
            Text("iVox")
        }
        .font(.system(size: 20, weight: .semibold))
        .foregroundStyle(.primary)
        .padding(.top, 4).padding(.bottom, 10)
        .accessibilityAddTraits(.isHeader)
    }
}
