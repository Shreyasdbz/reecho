// Receives Finder and file-provider changes without polling or holding the main queue.
import Foundation

final class LibraryFolderWatcher: NSObject, NSFilePresenter, @unchecked Sendable {
    enum Change: Sendable { case memos, dictionary, root }
    let presentedItemURL: URL?
    let presentedItemOperationQueue: OperationQueue
    private let changed: @Sendable (Change) -> Void

    init(root: URL, changed: @escaping @Sendable (Change) -> Void) {
        presentedItemURL = root
        self.changed = changed
        presentedItemOperationQueue = OperationQueue()
        presentedItemOperationQueue.maxConcurrentOperationCount = 1
        super.init()
        NSFileCoordinator.addFilePresenter(self)
    }

    func stop() { NSFileCoordinator.removeFilePresenter(self) }

    func presentedItemDidMove(to newURL: URL) { changed(.root) }
    func presentedItemDidChange() { changed(.root) }
    func accommodatePresentedItemDeletion(completionHandler: @escaping @Sendable ((any Error)?) -> Void) {
        changed(.root)
        completionHandler(nil)
    }

    func presentedSubitemDidAppear(at url: URL) { subitem(url) }
    func presentedSubitemDidChange(at url: URL) { subitem(url) }
    func presentedSubitem(at oldURL: URL, didMoveTo newURL: URL) {
        subitem(oldURL)
        subitem(newURL)
    }
    func accommodatePresentedSubitemDeletion(at url: URL, completionHandler: @escaping @Sendable ((any Error)?) -> Void)
    {
        subitem(url)
        completionHandler(nil)
    }

    private func subitem(_ url: URL) {
        guard let root = presentedItemURL else { return }
        let components = url.standardizedFileURL.pathComponents.dropFirst(root.standardizedFileURL.pathComponents.count)
        switch components.first {
        case "Memos": changed(.memos)
        case "Dictionary": changed(.dictionary)
        case "Reecho Library.json": changed(.root)
        default: break
        }
    }
}
