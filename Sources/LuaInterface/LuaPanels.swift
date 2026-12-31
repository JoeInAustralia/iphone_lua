#if canImport(SwiftUI)
import LuaRuntime
import SwiftUI

/// Marks the window that the system's panels (sharing, photos and files) go
/// in. It is part of whatever shows a session's dialogs.
struct PanelAnchor: View {
    let session: LuaInterfaceSession

    var body: some View {
        #if os(iOS)
        AnchorView(panels: session.panels)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
        #endif
    }
}

#if os(iOS)
import PhotosUI
import UIKit
import UniformTypeIdentifiers

private struct AnchorView: UIViewRepresentable {
    let panels: LuaPanels

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        panels.anchors.add(view)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}

/// Shows the system's panels over a session's interface, one at a time.
@MainActor
final class LuaPanels: NSObject {
    fileprivate let anchors = NSHashTable<UIView>.weakObjects()

    private enum Outcome {
        case shared(Bool)
        case files([URL])
        case failed(Error)
    }

    private var continuation: CheckedContinuation<Outcome, Never>?
    private weak var controller: UIViewController?

    var isShowing: Bool { continuation != nil }

    // MARK: Requests

    func share(_ items: LuaSharedItems) async throws -> Bool {
        var things: [Any] = []
        if let text = items.text { things.append(text) }
        if let url = items.url { things.append(url) }
        if let data = items.image {
            guard let image = UIImage(data: data) else {
                throw LuaServiceError("the image is not one that can be read", .invalidData)
            }
            things.append(image)
        }
        things += items.files as [Any]
        let sheet = UIActivityViewController(activityItems: things, applicationActivities: nil)
        sheet.completionWithItemsHandler = { [weak self, weak sheet] activity, completed, _, _ in
            MainActor.assumeIsolated {
                if completed || activity == nil {
                    self?.finish(.shared(completed))
                    return
                }
                // One way of sharing was given up. Usually the sheet stays, to
                // choose another.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                    if let self, let sheet, self.controller === sheet, sheet.presentingViewController == nil {
                        self.finish(.shared(false))
                    }
                }
            }
        }
        if case .shared(let shared) = try await show(sheet) { return shared }
        return false
    }

    func pick(_ request: LuaPickerRequest) async throws -> [URL] {
        let picker: UIViewController
        switch request {
        case .photos(let kind, let multiple):
            var configuration = PHPickerConfiguration()
            configuration.selectionLimit = multiple ? 0 : 1
            // JPEG and H.264, which everything reads.
            configuration.preferredAssetRepresentationMode = .compatible
            switch kind {
            case .photo: configuration.filter = .images
            case .video: configuration.filter = .videos
            case .any: configuration.filter = .any(of: [.images, .videos])
            }
            let photos = PHPickerViewController(configuration: configuration)
            photos.delegate = self
            picker = photos
        case .files(let extensions, let multiple):
            let types = extensions.compactMap { UTType(filenameExtension: $0) }
            let files = UIDocumentPickerViewController(forOpeningContentTypes: types.isEmpty ? [.item] : types,
                                                       asCopy: true)
            files.allowsMultipleSelection = multiple
            files.delegate = self
            picker = files
        }
        picker.presentationController?.delegate = self
        if case .files(let files) = try await show(picker) { return files }
        return []
    }

    /// Puts the panel away, for a script that has been stopped.
    func cancel() {
        guard isShowing else { return }
        controller?.presentingViewController?.dismiss(animated: true)
        finish(.files([]))
    }

    // MARK: Showing

    private func show(_ panel: UIViewController) async throws -> Outcome {
        guard let top = await topController() else {
            throw LuaServiceError("there is no screen to show this on", .unavailable)
        }
        guard !Task.isCancelled else { return .files([]) }
        if let popover = panel.popoverPresentationController {
            // iPads point at something.
            popover.sourceView = top.view
            popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        controller = panel
        let outcome = await withCheckedContinuation { continuation in
            self.continuation = continuation
            top.present(panel, animated: true)
            // iOS ignores this when something else is on its way in or out. The
            // pickers are other processes, which can take many seconds to come
            // the first time, so this must not give up early.
            DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self, weak panel] in
                MainActor.assumeIsolated {
                    guard let self, let panel, self.controller === panel, panel.presentingViewController == nil,
                          !self.isLoading else { return }
                    self.finish(.failed(LuaServiceError("this could not be shown now", .unavailable)))
                }
            }
        }
        if case .failed(let error) = outcome { throw error }
        return outcome
    }

    /// The photos chosen are on their way, perhaps from iCloud.
    private var isLoading = false

    private func finish(_ outcome: Outcome) {
        isLoading = false
        controller = nil
        continuation?.resume(returning: outcome)
        continuation = nil
    }

    /// What is on top of everything in the anchors' window. Waits a little
    /// for a script that asks as soon as it starts, and for whatever is on its
    /// way in or out.
    private func topController() async -> UIViewController? {
        for _ in 0..<60 {
            if let root = anchors.allObjects.lazy.compactMap({ $0.window?.rootViewController }).first {
                var top = root
                while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
                if !top.isBeingPresented, top.presentedViewController == nil { return top }
            }
            if Task.isCancelled { return nil }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return nil
    }
}

extension LuaPanels: UIAdaptivePresentationControllerDelegate {
    /// Swiped away.
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        if !isLoading, presentationController.presentedViewController === controller { finish(.files([])) }
    }
}

extension LuaPanels: UIDocumentPickerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        finish(.files(urls))
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        finish(.files([]))
    }
}

extension LuaPanels: PHPickerViewControllerDelegate {
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        guard isShowing, !isLoading, picker === controller else { return }
        isLoading = true
        picker.dismiss(animated: true)
        let providers = results.map(\.itemProvider)
        Task {
            do {
                var files: [URL] = []
                for provider in providers { files.append(try await Self.copy(of: provider)) }
                self.finish(.files(files))
            } catch {
                self.finish(.failed(error))
            }
        }
    }

    /// A copy of a photo or video. The system's own is gone once the handler
    /// returns.
    private static func copy(of provider: NSItemProvider) async throws -> URL {
        // A Live Photo has both; it is wanted as a photo.
        let type: UTType = provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) ? .image : .movie
        return try await withCheckedThrowingContinuation { continuation in
            provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, error in
                continuation.resume(with: Result {
                    guard let url else { throw error ?? LuaServiceError("the photo could not be read", .readFailed) }
                    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    let copy = folder.appendingPathComponent(url.lastPathComponent)
                    try FileManager.default.copyItem(at: url, to: copy)
                    return copy
                })
            }
        }
    }
}
#else
/// These panels are only on iPhone and iPad.
@MainActor
final class LuaPanels {
    var isShowing: Bool { false }
    func share(_ items: LuaSharedItems) async throws -> Bool {
        throw LuaServiceError("sharing is not available here", .unavailable)
    }
    func pick(_ request: LuaPickerRequest) async throws -> [URL] {
        throw LuaServiceError("choosing files is not available here", .unavailable)
    }
    func cancel() {}
}
#endif
#endif
