import Foundation
import FluidAudio

/// Kokoro-82M text-to-speech on the iPhone (CoreML via FluidAudio's `KokoroAneManager`).
///
/// The model is NOT bundled with the app: it is downloaded once (Settings → Language & Voice)
/// into Application Support/fluidaudio (FluidAudio's default on iOS) and loaded from there afterwards.
/// Until then – and whenever loading or synthesis fails – the app speaks with the Apple voice.
@MainActor
final class KokoroSpeech: ObservableObject {
    static let shared = KokoroSpeech()

    enum State: Equatable {
        case notDownloaded
        case downloading(Double)
        /// Downloaded earlier, not loaded into memory yet
        case downloaded
        case loading
        case ready
        case failed(String)

        var label: String {
            switch self {
            case .notDownloaded: return "Not downloaded"
            case .downloading(let fraction): return "Downloading … \(Int(fraction * 100)) %"
            case .downloaded: return "Downloaded"
            case .loading: return "Loading …"
            case .ready: return "Ready"
            case .failed(let message): return message
            }
        }
    }

    @Published private(set) var state: State

    private var manager: KokoroAneManager?
    private var loadTask: Task<Bool, Never>?
    /// Set after the first complete download – the files then stay in Application Support
    private static let downloadedKey = "KokoroModelDownloaded"

    private init() {
        state = UserDefaults.standard.bool(forKey: Self.downloadedKey) ? .downloaded : .notDownloaded
    }

    var isDownloaded: Bool {
        switch state {
        case .notDownloaded, .downloading: return false
        case .failed: return UserDefaults.standard.bool(forKey: Self.downloadedKey)
        case .downloaded, .loading, .ready: return true
        }
    }

    var isReady: Bool { state == .ready }

    /// Download the model (about 100 MB, once) and load it. Shows progress in `state`.
    func download(voice: String) {
        guard loadTask == nil else { return }
        state = .downloading(0)
        loadTask = Task { [weak self] in
            do {
                try await KokoroAneResourceDownloader.ensureModels { progress in
                    let fraction = progress.fractionCompleted
                    Task { @MainActor in KokoroSpeech.shared.downloadProgressed(fraction) }
                }
                UserDefaults.standard.set(true, forKey: Self.downloadedKey)
            } catch {
                print("[Kokoro] Download failed: \(error)")
                self?.state = .failed("Download failed – check the internet connection and try again")
                self?.loadTask = nil
                return false
            }
            self?.loadTask = nil
            return await self?.load(voice: voice) ?? false
        }
    }

    private func downloadProgressed(_ fraction: Double) {
        guard case .downloading = state else { return }
        state = .downloading(min(max(fraction, 0), 1))
    }

    /// Load the downloaded model into memory (a few seconds). Safe to call repeatedly.
    @discardableResult
    func load(voice: String) async -> Bool {
        if state == .ready { return true }
        guard isDownloaded else { return false }
        if let loadTask { return await loadTask.value }
        state = .loading
        let task = Task<Bool, Never> { [weak self] in
            let manager = KokoroAneManager(defaultVoice: voice)
            do {
                // Finds the cached models; fetches only small missing pieces (G2P, voice pack)
                try await manager.initialize(preloadVoices: [voice])
                self?.manager = manager
                self?.state = .ready
                return true
            } catch {
                print("[Kokoro] Loading failed: \(error)")
                self?.state = .failed("Could not load the voice – using the Apple voice")
                return false
            }
        }
        loadTask = task
        let ok = await task.value
        loadTask = nil
        return ok
    }

    /// Synthesize one piece of text → 24 kHz WAV. Throws if the model is not ready.
    func synthesize(_ text: String, voice: String, speed: Double) async throws -> Data {
        guard let manager, state == .ready else { throw KokoroSpeechError.notReady }
        let clamped = min(max(speed, KokoroVoiceOption.speedRange.lowerBound), KokoroVoiceOption.speedRange.upperBound)
        return try await manager.synthesize(text: text, voice: voice, speed: Float(clamped))
    }

    /// Delete the downloaded model to free storage.
    func deleteModel() async {
        loadTask?.cancel()
        loadTask = nil
        await manager?.cleanup()
        manager = nil
        if let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            try? FileManager.default.removeItem(at: support.appendingPathComponent("fluidaudio"))
        }
        UserDefaults.standard.set(false, forKey: Self.downloadedKey)
        state = .notDownloaded
    }

    /// Kokoro (English variant) only speaks English – other languages use the Apple voice.
    static func supports(languageCode: String) -> Bool {
        languageCode.lowercased().hasPrefix("en")
    }

    /// "First sentence" + "rest", so the first sentence can play while the rest is synthesized.
    static func splitFirstSentence(_ text: String) -> (first: String, rest: String?) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var firstEnd: String.Index?
        trimmed.enumerateSubstrings(in: trimmed.startIndex..., options: [.bySentences, .substringNotRequired]) { _, range, _, stop in
            firstEnd = range.upperBound
            stop = true
        }
        guard let firstEnd, firstEnd < trimmed.endIndex else { return (trimmed, nil) }
        let head = String(trimmed[..<firstEnd]).trimmingCharacters(in: .whitespacesAndNewlines)
        let rest = String(trimmed[firstEnd...]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !head.isEmpty, !rest.isEmpty else { return (trimmed, nil) }
        return (head, rest)
    }
}

enum KokoroSpeechError: Error {
    case notReady
}
