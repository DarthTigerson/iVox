import Foundation
import IVoxCore

/// "Up next" after a finished book in a series.
struct UpNextOffer: Identifiable, Equatable {
    var finished: ABSBook
    var next: ABSBook
    var id: String { next.id }
}

/// Keeping the shuffle full of the right books (ShelfPlanner). Everything here only suggests: views confirm,
/// then adds go through `add(_:)` (the install queue) and removes through `remove(bookId:)` (the device queue).
extension AppModel {
    /// Books on the iPod plus those being added, so suggestions don't repeat them.
    var onDeviceOrComing: Set<String> {
        var ids = Set(device?.books.map(\.libraryItemId) ?? [])
        for (id, phase) in installs where phase.isActive { ids.insert(id) }
        return ids
    }

    /// For each book finished in the latest sync or finished on the iPod: the next unread book of its series.
    var upNextOffers: [UpNextOffer] {
        guard device != nil else { return [] }
        var finishedIds: [String] = log.first?.books.filter(\.isFinished).map(\.libraryItemId) ?? []
        finishedIds += readyToRemove.map(\.libraryItemId)
        var offers: [UpNextOffer] = []
        let onDevice = onDeviceOrComing
        for id in finishedIds {
            guard let book = books.first(where: { $0.id == id }),
                  let next = ShelfPlanner.upNext(finished: book, library: books, progress: progress, onDevice: onDevice),
                  !dismissedUpNext.contains(next.id), !offers.contains(where: { $0.next.id == next.id })
            else { continue }
            offers.append(UpNextOffer(finished: book, next: next))
        }
        return offers
    }

    /// Finished books still on the iPod (empty when Settings › Finished books is "Never").
    var readyToRemove: [BookOnDevice] {
        guard autoTidySetting == .ask, let device else { return [] }
        return ShelfPlanner.readyToRemove(onDevice: device.books, progress: progress)
            .filter { !removing.contains($0.libraryItemId) }
    }

    /// What "Fill my shuffle" would add, in order, given free space minus adds already under way.
    func fillPlan() -> [ABSBook] {
        guard let device else { return [] }
        return ShelfPlanner.fill(freeBytes: device.freeBytes - reservedBytes, library: books, progress: progress,
                                 onDevice: onDeviceOrComing, quality: audioQuality)
    }

    /// Queues confirmed books for the iPod (each goes through the normal install queue and space check).
    func addAll(_ plan: [ABSBook]) {
        for book in plan { add(book) }
    }

    /// Removes confirmed books from the iPod one after another through the device queue.
    func removeAll(_ bookIds: [String]) async {
        for id in bookIds { await remove(bookId: id) }
    }
}
