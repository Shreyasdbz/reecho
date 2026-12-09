// Limit a meeting's remote audio to one application selected in the macOS sharing picker.
@preconcurrency import ScreenCaptureKit

@available(macOS 15, *)
@MainActor
final class CallAppPicker: NSObject, SCContentSharingPickerObserver {
    private var continuation: CheckedContinuation<Void, Error>?

    private var choice: SCContentFilter?

    func choose(modes: SCContentSharingPickerMode = [.singleApplication]) async throws -> SCContentFilter {
        let picker = SCContentSharingPicker.shared
        var options = SCContentSharingPickerConfiguration()
        options.allowedPickerModes = modes
        if modes == [.singleApplication] {
            options.excludedBundleIDs = Bundle.main.bundleIdentifier.map { [$0] } ?? []
        }
        options.allowsChangingSelectedContent = false
        picker.defaultConfiguration = options
        picker.add(self)
        picker.isActive = true
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            picker.present()
        }
        guard let choice else { throw CancellationError() }
        return choice
    }

    func close() {
        complete(.failure(CancellationError()))
        SCContentSharingPicker.shared.remove(self)
        SCContentSharingPicker.shared.isActive = false
    }

    private func complete(_ result: Result<Void, Error>) {
        continuation?.resume(with: result)
        continuation = nil
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor in complete(.failure(CancellationError())) }
    }

    nonisolated func contentSharingPicker(
        _ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?
    ) {
        Task { @MainActor in
            self.choice = filter
            complete(.success(()))
        }
    }

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: Error) {
        Task { @MainActor in complete(.failure(error)) }
    }
}
