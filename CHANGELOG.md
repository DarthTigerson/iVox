# iVox

## v0.1.1 (2027-01-01)

### Added
- **Right-click menus** everywhere it matters:
  - **Books:** Add to iPod / Retry / Cancel Adding, Show on iPod, Remove from iPod… (with the same confirmation as the remove button), Go to Series / Author / Narrator, Open in Audiobookshelf and Copy Link.
  - **Series, collections, authors and narrators:** Open, Add the books not yet on the iPod (only if they all fit), Open in Audiobookshelf (collections and authors).
  - **Sidebar:** the iPod block offers Show on iPod, Sync Now and Eject; the Audiobookshelf block offers Server Settings, Open in Browser and Reload Library.
- **Incompatible iPod detection:** an iPod that iVox can't drive yet (such as an iPod nano) shows as **"Incompatible iPod connected"** instead of "No iPod connected", with a note that only the iPod shuffle (4th generation) is supported for now.
- **Sticky filter bar:** the Library filter bar (All / Books / Series / Collections / Authors / Narrators, read status and sort) stays pinned under the toolbar while you scroll.

### Changed
- With nothing plugged in, iVox says **"No iPod connected"** without a shuffle picture or model name, ready for more iPod models.
- With no iPod, the Continue listening card drops its iPod column and uses the full width, and the "Connect your iPod to add books" banner is gone.
- Eject only appears in the sidebar when an iPod is connected.

## v0.1.0 (2027-01-01)

First release. iVox syncs books from your Audiobookshelf server to an **iPod shuffle (4th generation)** and brings your listening back.

### Sync
- Add any book to the iPod: it's downloaded, split into chapters, converted if needed and copied, with spoken chapter titles.
- Plugging in syncs automatically: your position goes to Audiobookshelf, and newer positions from Audiobookshelf go back to the iPod.
- **Listening time counts in your Audiobookshelf stats**, with no double counting on repeat syncs.
- Finished chapters and books are kept in step.
- **Automatic repair** before every sync and add: books wiped by a Finder sync are put back from the files still on the iPod, books removed outside iVox are forgotten, and leftover files from interrupted adds are cleaned up.
- The iPod database is backed up before every write, and iVox asks before quitting while a book is being added.
- Sync history with what was sent for each book, plus notes on any repairs.

### Library
- Home page with a **Continue listening** card (blurred cover backdrop, carousel for several books in progress, iPod status and actions).
- Browse by All, Books, Series, Collections, Authors and Narrators, with a read-status filter and sort options; grid or list.
- Author and narrator profiles with photos, bios and stats.
- Sidebar collections for In Progress, Not Started and Finished, plus this week's listening, your streak and today's time.

### iPod
- On iPod page with each book's chapter, progress and size, and a Remove button.
- Shows Apple's model name with colour and revision (for example "Orange iPod shuffle (4th generation, 2010)"), with the right picture for every shuffle colour of 2010, Late 2012 and Mid 2015; you can pick the colour yourself if it's wrong.
- Sidebar split button: open On iPod, or Eject (disabled while syncing or adding).

### App
- Pure macOS look with your system accent colour, an orange shuffle app icon and a window footer with the last sync time and Sync Now.
- Demo mode with fictional books and authors for screenshots.
