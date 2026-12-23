import Foundation

@MainActor
final class DirectoryWatcher {
    private var sources: [DispatchSourceFileSystemObject] = []
    private var descriptors: [Int32] = []
    private var debounceTask: Task<Void, Never>?
    private var suppressedUntil: Date = .distantPast
    private let onChange: @MainActor () -> Void

    init(onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
    }

    func suppressEvents(for seconds: TimeInterval = 0.7) {
        suppressedUntil = Date().addingTimeInterval(seconds)
    }

    func watch(urls: [URL]) {
        stop()
        let uniquePaths = Array(Set(urls.map { $0.standardizedFileURL.path })).sorted()
        for path in uniquePaths {
            guard FileManager.default.fileExists(atPath: path) else { continue }
            let fd = open(path, O_EVTONLY)
            guard fd >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd,
                eventMask: [.write, .delete, .rename, .extend, .attrib],
                queue: DispatchQueue.global(qos: .utility)
            )
            source.setEventHandler { [weak self] in
                Task { @MainActor [weak self] in
                    self?.scheduleNotify()
                }
            }
            source.setCancelHandler {
                close(fd)
            }
            descriptors.append(fd)
            sources.append(source)
            source.resume()
        }
    }

    func stop() {
        debounceTask?.cancel()
        debounceTask = nil
        for source in sources {
            source.cancel()
        }
        sources.removeAll()
        descriptors.removeAll()
    }

    private func scheduleNotify() {
        guard Date() >= suppressedUntil else { return }
        debounceTask?.cancel()
        debounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard let self, !Task.isCancelled else { return }
            guard Date() >= self.suppressedUntil else { return }
            self.onChange()
        }
    }

    deinit {
        for source in sources {
            source.cancel()
        }
    }
}
