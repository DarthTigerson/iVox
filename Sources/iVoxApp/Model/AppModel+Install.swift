import Foundation
import IVoxCore

/// Putting a book on the iPod: fetch details → download audio → split into chapters → copy with SyncEngine.addBook.
extension AppModel {
    func add(_ book: ABSBook) {
        guard addBlocker(for: book) == nil, let session, driver != nil else { return }
        installs[book.id] = .queued
        installTasks[book.id] = Task { [weak self] in
            await self?.install(bookId: book.id, session: session)
        }
    }

    /// Stops an add that hasn't started copying yet.
    func cancelInstall(_ bookId: String) {
        guard installs[bookId] != .copying else { return }
        installTasks[bookId]?.cancel()
        installTasks[bookId] = nil
        installs[bookId] = nil
    }

    private func install(bookId id: String, session: ABSSession) async {
        defer { installTasks[id] = nil }
        do {
            installs[id] = .downloading(0)
            let book = try await session.withClient { try await $0.book(id: id) }
            guard !book.audioFiles.isEmpty else { throw AppError.noAudio }
            let needed = book.audioFiles.reduce(Int64(0)) { $0 + $1.sizeBytes }
            if let d = device, needed > d.freeBytes { throw DeviceError.insufficientSpace(needed: needed, free: d.freeBytes) }

            let sources = try await download(book, session: session)

            try Task.checkCancellation()
            installs[id] = .preparing(0)
            // TODO(library-v2): pass quality to BookPreparer — BookPreparer(quality:) from `audioQualitySetting`
            // (Settings › Audio for iPod, "original"/"compact") once IVoxCore's AudioQuality lands.
            let preparer = BookPreparer(cacheDir: BookPreparer.defaultCacheDir)
            let chapters = try await preparer.prepare(book: book, sourceFiles: sources) { [weak self] p in
                Task { @MainActor in
                    if case .preparing = self?.installs[id] { self?.installs[id] = .preparing(p) }
                }
            }

            try Task.checkCancellation()
            guard let driver else { throw AppError.deviceGone }
            installs[id] = .copying
            let engine = makeEngine(for: driver)
            _ = try await onDevice { try await engine.addBook(book, chapters: chapters, driver: driver) }
            installs[id] = nil
            // Prepared chapter files stay cached; the raw downloads aren't needed any more.
            try? FileManager.default.removeItem(at: downloadFolder(for: id))
            await refreshDevice()
        } catch is CancellationError {
            installs[id] = nil
        } catch let e as URLError where e.code == .cancelled {
            installs[id] = nil
        } catch {
            if case ABSError.unauthorized = error { handleServerError(error) }
            if installs[id] != nil { installs[id] = .failed(Self.describe(error, signingIn: false)) }
            await refreshDevice()
        }
    }

    func downloadFolder(for bookId: String) -> URL {
        downloadsDirectory.appendingPathComponent(String(bookId.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" ? $0 : "_" }),
                                                  isDirectory: true)
    }

    /// Downloads every audio file (in `index` order) to ~/Library/Caches/iVox/downloads/<id>/, reusing complete files.
    private func download(_ book: ABSBook, session: ABSSession) async throws -> [URL] {
        let files = book.audioFiles.sorted { $0.index < $1.index }
        let folder = downloadFolder(for: book.id)
        let total = max(1, files.reduce(Int64(0)) { $0 + max(1, $1.sizeBytes) })
        var done: Int64 = 0
        var urls: [URL] = []
        for f in files {
            try Task.checkCancellation()
            let safeName = f.filename.replacingOccurrences(of: "/", with: "_")
            let dest = folder.appendingPathComponent(String(format: "%03d-%@", f.index, safeName))
            let existing = (try? FileManager.default.attributesOfItem(atPath: dest.path)[.size] as? NSNumber)?.int64Value
            if existing == nil || f.sizeBytes <= 0 || existing != f.sizeBytes {
                try await session.withClient { try await $0.downloadAudioFile(itemId: book.id, ino: f.ino, to: dest) }
            }
            urls.append(dest)
            done += max(1, f.sizeBytes)
            installs[book.id] = .downloading(Double(done) / Double(total))
        }
        return urls
    }
}
