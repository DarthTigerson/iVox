import IVoxCore
import SwiftUI

/// Mockup D: the iPod with capacity, the last sync, a Finder warning and the books on it.
struct OnIPodView: View {
    @Environment(AppModel.self) private var model
    @ViewState private var fillPlan: [ABSBook]?

    var body: some View {
        Group {
            if let device = model.device {
                content(device)
            } else {
                ContentUnavailableView {
                    Label(model.noDeviceText, systemImage: model.incompatibleIPod == nil ? "cable.connector.slash" : "exclamationmark.triangle")
                } description: {
                    Text(model.deviceDisabled
                         ? "iPod detection is turned off for this launch (IVOX_DISABLE_DEVICE)."
                         : model.incompatibleIPod != nil && model.incompatibleModel == .nano
                         ? "iPod nano support is on the way. For now iVox works with the iPod shuffle (4th generation)."
                         : model.incompatibleIPod != nil
                         ? "iVox works with the iPod shuffle (4th generation) for now. Support for more iPods is on the way."
                         : "Plug in your iPod. iVox sends your listening to Audiobookshelf as soon as it appears.")
                }
            }
        }
        .navigationTitle("On iPod")
        .sheet(isPresented: Binding(get: { fillPlan != nil }, set: { if !$0 { fillPlan = nil } })) {
            if let plan = fillPlan {
                FillPlanSheet(plan: plan) { model.addAll(plan) }
            }
        }
    }

    private func content(_ device: DeviceStatus) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                DeviceCard(device: device, identity: model.deviceIdentity)
                LastSyncRow()
                ShelfSuggestions()
                Divider()
                Banner(symbol: "exclamationmark.triangle.fill", tint: .orange,
                       text: "Don’t sync this iPod with Finder — it erases iVox books and resets positions.")
                HStack {
                    Text("Audiobooks").font(.system(size: 20, weight: .semibold))
                    Spacer()
                    Button { fillPlan = model.fillPlan() } label: { Label("Fill my shuffle", systemImage: "wand.and.stars") }
                        .buttonStyle(.borderless)
                        .disabled(!model.isLoggedIn || model.books.isEmpty)
                        .help("Fill the free space with books you’re reading and the next ones in your series")
                        .padding(.trailing, 10)
                    Button { model.selection = .library } label: { Label("Add books", systemImage: "plus") }
                        .buttonStyle(.borderless)
                }
                .padding(.top, 8)
                VStack(spacing: 0) {
                    ForEach(device.books, id: \.libraryItemId) { book in
                        OnIPodBookRow(book: book)
                        Divider()
                    }
                    ForEach(installing, id: \.0.id) { book, phase in
                        InstallingBookRow(book: book, phase: phase)
                        Divider()
                    }
                }
                if device.books.isEmpty && installing.isEmpty {
                    Text("No audiobooks yet. Add some from your Library.")
                        .foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 24)
                }
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 20)
        }
    }

    private var installing: [(ABSBook, InstallPhase)] {
        model.books.compactMap { b in model.installs[b.id].map { (b, $0) } }
    }
}
