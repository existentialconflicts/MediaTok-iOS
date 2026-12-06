import Foundation
import AVFoundation
import Speech
import NaturalLanguage
import SwiftSignalKit
import Postbox
import TelegramCore
import AccountContext
import MTCore

enum MTSubtitlesError: Error {
    case noAudio
    case noPermission
    case notRecognized
    case cancelled
}

/// Speech → timed lines for a gallery video.
///
/// Engine, as decided for voice transcription (OWNER_DECISIONS 2026-10-21): with Premium, a message
/// Telegram can transcribe (a round video) uses Telegram's server transcription of that same message;
/// everything else uses Apple Speech — on the device when the language model is there, otherwise
/// Apple's server. Nothing is uploaded and no message is sent anywhere.
///
/// Audio is read in 30-second windows straight from the file and fed to the recognizer as it is
/// read: at most one window (≈ 2 MB) is in memory, never the whole track.
final class MTSubtitlesEngine {
    static let shared = MTSubtitlesEngine()

    private struct CacheEntry {
        let key: String
        let track: MTSubtitleTrack
    }

    private let lock = NSLock()
    /// Most recent first; at most `cacheLimit` tracks.
    private var cache: [CacheEntry] = []
    private let cacheLimit = 8

    private init() {
    }

    func track(context: AccountContext, message: Message, file: TelegramMediaFile) -> Signal<MTSubtitleTrack, MTSubtitlesError> {
        let targetLanguage = MTCallsMediaSettings.subtitlesTranslate.value ? MTSubtitlesEngine.targetLanguage(context: context) : nil
        let key = "\(file.fileId.namespace):\(file.fileId.id):\(targetLanguage ?? "-")"
        if let cached = self.cached(key) {
            return .single(cached)
        }
        let duration = file.duration ?? 0.0
        let recognized: Signal<MTSubtitleTrack, MTSubtitlesError>
        if context.isPremium && (file.isInstantVideo || file.isVoice) {
            recognized = MTSubtitlesEngine.telegramTrack(context: context, messageId: message.id, duration: duration)
            |> `catch` { _ -> Signal<MTSubtitleTrack, MTSubtitlesError> in
                return MTSubtitlesEngine.appleTrack(context: context, message: message, file: file, duration: duration)
            }
        } else {
            recognized = MTSubtitlesEngine.appleTrack(context: context, message: message, file: file, duration: duration)
        }
        return recognized
        |> mapToSignal { track -> Signal<MTSubtitleTrack, MTSubtitlesError> in
            guard let targetLanguage = targetLanguage else {
                return .single(track)
            }
            return MTSubtitlesEngine.translated(track, context: context, language: targetLanguage)
        }
        |> afterNext { [weak self] track in
            self?.store(key: key, track: track)
        }
    }

    private func cached(_ key: String) -> MTSubtitleTrack? {
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        guard let index = self.cache.firstIndex(where: { $0.key == key }) else {
            return nil
        }
        let entry = self.cache.remove(at: index)
        self.cache.insert(entry, at: 0)
        return entry.track
    }

    private func store(key: String, track: MTSubtitleTrack) {
        self.lock.lock()
        self.cache.removeAll(where: { $0.key == key })
        self.cache.insert(CacheEntry(key: key, track: track), at: 0)
        if self.cache.count > self.cacheLimit {
            self.cache.removeLast(self.cache.count - self.cacheLimit)
        }
        self.lock.unlock()
    }

    static func targetLanguage(context: AccountContext) -> String {
        let setting = MTCallsMediaSettings.subtitlesLanguage.value
        if !setting.isEmpty {
            return setting
        }
        let code = context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode
        return MTSubtitlesEngine.normalizedLanguage(code)
    }

    static func normalizedLanguage(_ code: String) -> String {
        let lowered = code.lowercased()
        if let range = lowered.range(of: "-") {
            return String(lowered[..<range.lowerBound])
        }
        if let range = lowered.range(of: "_") {
            return String(lowered[..<range.lowerBound])
        }
        return lowered
    }

    // MARK: Telegram

    private static func telegramTrack(context: AccountContext, messageId: MessageId, duration: Double) -> Signal<MTSubtitleTrack, MTSubtitlesError> {
        let transcribe = context.engine.messages.transcribeAudio(messageId: messageId)
        |> castError(MTSubtitlesError.self)
        |> mapToSignal { result -> Signal<MTSubtitleTrack, MTSubtitlesError> in
            if case .error = result {
                return .fail(.notRecognized)
            }
            // The text may still be streaming in; wait for the final one.
            return context.engine.data.subscribe(TelegramEngine.EngineData.Item.Messages.Message(id: messageId))
            |> castError(MTSubtitlesError.self)
            |> mapToSignal { message -> Signal<MTSubtitleTrack, MTSubtitlesError> in
                guard let message = message else {
                    return .fail(.notRecognized)
                }
                for attribute in message.attributes {
                    if let attribute = attribute as? AudioTranscriptionMessageAttribute {
                        if attribute.error != nil {
                            return .fail(.notRecognized)
                        }
                        if attribute.isPending {
                            return .complete()
                        }
                        let words = MTSubtitleCueBuilder.estimatedWords(text: attribute.text, duration: duration)
                        let cues = MTSubtitleCueBuilder.cues(words: words, mediaDuration: duration)
                        if cues.isEmpty {
                            return .fail(.notRecognized)
                        }
                        return .single(MTSubtitleTrack(cues: cues, isTimingEstimated: true))
                    }
                }
                return .complete()
            }
            |> take(1)
        }
        return transcribe
        |> timeout(120.0, queue: Queue.concurrentDefaultQueue(), alternate: .fail(.notRecognized))
    }

    // MARK: Apple Speech

    private static func appleTrack(context: AccountContext, message: Message, file: TelegramMediaFile, duration: Double) -> Signal<MTSubtitleTrack, MTSubtitlesError> {
        let localePreference = context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode
        return MTSubtitlesEngine.authorized()
        |> mapToSignal { _ -> Signal<String, MTSubtitlesError> in
            return MTSubtitlesEngine.localPath(context: context, message: message, file: file)
        }
        |> mapToSignal { path -> Signal<MTSubtitleTrack, MTSubtitlesError> in
            return Signal { subscriber in
                let recognizer = MTSpeechStreamRecognizer(url: URL(fileURLWithPath: path), localePreference: localePreference)
                recognizer.start(completion: { result in
                    switch result {
                    case let .success(words):
                        let cues = MTSubtitleCueBuilder.cues(words: words, mediaDuration: duration > 0.0 ? duration : nil)
                        if cues.isEmpty {
                            subscriber.putError(.notRecognized)
                        } else {
                            subscriber.putNext(MTSubtitleTrack(cues: cues, isTimingEstimated: false))
                            subscriber.putCompletion()
                        }
                    case let .failure(error):
                        subscriber.putError(error)
                    }
                })
                return ActionDisposable {
                    recognizer.cancel()
                }
            }
        }
    }

    private static func authorized() -> Signal<Void, MTSubtitlesError> {
        return Signal { subscriber in
            switch SFSpeechRecognizer.authorizationStatus() {
            case .authorized:
                subscriber.putNext(Void())
                subscriber.putCompletion()
            case .notDetermined:
                SFSpeechRecognizer.requestAuthorization { status in
                    if status == .authorized {
                        subscriber.putNext(Void())
                        subscriber.putCompletion()
                    } else {
                        subscriber.putError(.noPermission)
                    }
                }
            default:
                subscriber.putError(.noPermission)
            }
            return EmptyDisposable
        }
    }

    /// The video file on disk (with an extension AVFoundation can open), downloading it if needed.
    private static func localPath(context: AccountContext, message: Message, file: TelegramMediaFile) -> Signal<String, MTSubtitlesError> {
        let mediaBox = context.account.postbox.mediaBox
        let fetch = fetchedMediaResource(mediaBox: mediaBox, userLocation: .peer(message.id.peerId), userContentType: .video, reference: FileMediaReference.message(message: MessageReference(message), media: file).resourceReference(file.resource))
        |> `catch` { _ -> Signal<FetchResourceSourceType, NoError> in
            return .complete()
        }
        let data = mediaBox.resourceData(file.resource, pathExtension: "mp4", option: .complete(waitUntilFetchStatus: false))
        |> filter { $0.complete }
        |> take(1)
        |> map { $0.path }
        // The download runs only while someone waits for the complete file.
        return Signal<String, MTSubtitlesError> { subscriber in
            let fetchDisposable = fetch.start()
            let dataDisposable = data.start(next: { path in
                subscriber.putNext(path)
                subscriber.putCompletion()
            })
            return ActionDisposable {
                fetchDisposable.dispose()
                dataDisposable.dispose()
            }
        }
        |> timeout(45.0, queue: Queue.concurrentDefaultQueue(), alternate: .fail(.notRecognized))
    }

    // MARK: Translation

    /// Lines go through the app's translation service (Telegram, or what the user picked in
    /// «Перевод»), in batches.
    private static func translated(_ track: MTSubtitleTrack, context: AccountContext, language: String) -> Signal<MTSubtitleTrack, MTSubtitlesError> {
        guard !track.cues.isEmpty else {
            return .single(track)
        }
        let sample = track.cues.prefix(20).map { $0.text }.joined(separator: " ")
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        if let detected = recognizer.dominantLanguage?.rawValue, MTSubtitlesEngine.normalizedLanguage(detected) == language {
            return .single(track)
        }
        let batchSize = 30
        var batches: [Signal<[String], NoError>] = []
        var start = 0
        while start < track.cues.count {
            let end = min(track.cues.count, start + batchSize)
            let lines = track.cues[start ..< end].map { $0.text }
            batches.append(context.engine.messages.translate(texts: lines.map { ($0, []) }, toLang: language)
            |> map { result -> [String] in
                if result.count == lines.count {
                    return result.map { $0.0 }
                }
                return lines
            }
            |> `catch` { _ -> Signal<[String], NoError> in
                return .single(lines)
            })
            start = end
        }
        return combineLatest(batches)
        |> map { parts -> MTSubtitleTrack in
            var updated = track
            var index = 0
            for part in parts {
                for line in part where index < updated.cues.count {
                    updated.cues[index].text = line
                    index += 1
                }
            }
            return updated
        }
        |> castError(MTSubtitlesError.self)
    }
}

/// Feeds an audio track to `SFSpeechRecognizer` window by window.
private final class MTSpeechStreamRecognizer {
    private static let sampleRate: Double = 16000.0
    private static let windowSeconds: Double = 30.0
    private static let windowTimeoutSeconds: Double = 22.0

    private let url: URL
    private let localePreference: String
    private let queue = Queue(name: "org.mediatok.subtitles")

    private var reader: AVAssetReader?
    private var output: AVAssetReaderTrackOutput?
    private var primaryRecognizer: SFSpeechRecognizer?
    private var recognizer: SFSpeechRecognizer?
    private var task: SFSpeechRecognitionTask?
    private var windowTimer: SwiftSignalKit.Timer?
    private var windowAttemptId: Int = 0
    private var bestWindowWords: [MTSubtitleWord] = []
    private var words: [MTSubtitleWord] = []
    private var windowStart: Double = 0.0
    private var isCancelled = false
    private var completion: ((Result<[MTSubtitleWord], MTSubtitlesError>) -> Void)?

    init(url: URL, localePreference: String) {
        self.url = url
        self.localePreference = localePreference
    }

    deinit {
        self.windowTimer?.invalidate()
        self.task?.cancel()
        self.reader?.cancelReading()
    }

    func start(completion: @escaping (Result<[MTSubtitleWord], MTSubtitlesError>) -> Void) {
        self.queue.async { [weak self] in
            guard let strongSelf = self, !strongSelf.isCancelled else {
                return
            }
            strongSelf.completion = completion
            let asset = AVURLAsset(url: strongSelf.url)
            asset.loadTracks(withMediaType: .audio, completionHandler: { [weak strongSelf] tracks, _ in
                guard let innerSelf = strongSelf else {
                    return
                }
                innerSelf.queue.async {
                    innerSelf.begin(asset: asset, track: tracks?.first)
                }
            })
        }
    }

    func cancel() {
        self.queue.async {
            self.isCancelled = true
            self.windowAttemptId += 1
            self.windowTimer?.invalidate()
            self.windowTimer = nil
            self.task?.cancel()
            self.task = nil
            self.bestWindowWords = []
            self.reader?.cancelReading()
            self.reader = nil
            self.output = nil
            self.completion = nil
        }
    }

    private func finish(_ result: Result<[MTSubtitleWord], MTSubtitlesError>) {
        self.windowAttemptId += 1
        self.windowTimer?.invalidate()
        self.windowTimer = nil
        self.task?.cancel()
        self.task = nil
        self.bestWindowWords = []
        self.reader?.cancelReading()
        self.reader = nil
        self.output = nil
        let completion = self.completion
        self.completion = nil
        completion?(result)
    }

    private func begin(asset: AVURLAsset, track: AVAssetTrack?) {
        if self.isCancelled {
            return
        }
        guard let track = track, let reader = try? AVAssetReader(asset: asset) else {
            self.finish(.failure(.noAudio))
            return
        }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: MTSpeechStreamRecognizer.sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
            self.finish(.failure(.noAudio))
            return
        }
        reader.add(output)
        guard reader.startReading() else {
            self.finish(.failure(.noAudio))
            return
        }
        guard let recognizer = MTSpeechStreamRecognizer.makeRecognizer(preference: self.localePreference) else {
            self.finish(.failure(.notRecognized))
            return
        }
        self.reader = reader
        self.output = output
        self.primaryRecognizer = recognizer
        self.recognizer = recognizer
        self.runWindow()
    }

    private static func configureRecognizerQueue(_ recognizer: SFSpeechRecognizer) -> SFSpeechRecognizer {
        let operationQueue = OperationQueue()
        operationQueue.maxConcurrentOperationCount = 1
        recognizer.queue = operationQueue
        return recognizer
    }

    private static func makeRecognizer(preference: String) -> SFSpeechRecognizer? {
        let wanted = MTSubtitlesEngine.normalizedLanguage(preference)
        let supported = SFSpeechRecognizer.supportedLocales()
        var candidates: [Locale] = []
        if wanted == "ru" {
            candidates.append(Locale(identifier: "ru-RU"))
        } else if wanted == "en" {
            candidates.append(Locale(identifier: "en-US"))
        }
        if let exact = supported.first(where: { MTSubtitlesEngine.normalizedLanguage($0.identifier) == wanted }) {
            candidates.append(exact)
        }
        candidates.append(Locale.current)
        candidates.append(Locale(identifier: "en-US"))
        candidates.append(Locale(identifier: "ru-RU"))
        for locale in candidates {
            if let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable {
                return MTSpeechStreamRecognizer.configureRecognizerQueue(recognizer)
            }
        }
        return nil
    }

    private static func makeFallbackRecognizer(excluding currentLocale: Locale) -> SFSpeechRecognizer? {
        let currentLang = MTSubtitlesEngine.normalizedLanguage(currentLocale.identifier)
        let wantedLang = currentLang == "en" ? "ru" : "en"
        let supported = SFSpeechRecognizer.supportedLocales()
        var candidates: [Locale] = [Locale(identifier: wantedLang == "ru" ? "ru-RU" : "en-US")]
        if let match = supported.first(where: { MTSubtitlesEngine.normalizedLanguage($0.identifier) == wantedLang }) {
            candidates.append(match)
        }
        for locale in candidates {
            if let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable {
                return MTSpeechStreamRecognizer.configureRecognizerQueue(recognizer)
            }
        }
        return nil
    }

    private func runWindow() {
        if self.isCancelled {
            return
        }
        guard let reader = self.reader, let output = self.output, self.recognizer != nil else {
            return
        }
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: MTSpeechStreamRecognizer.sampleRate, channels: 1, interleaved: false) else {
            self.finish(.failure(.noAudio))
            return
        }

        let windowStart = self.windowStart
        let windowFrames = MTSpeechStreamRecognizer.sampleRate * MTSpeechStreamRecognizer.windowSeconds
        var buffers: [AVAudioPCMBuffer] = []
        var appendedFrames: Double = 0.0
        var reachedEnd = false

        while appendedFrames < windowFrames {
            guard reader.status == .reading, let sampleBuffer = output.copyNextSampleBuffer() else {
                reachedEnd = true
                break
            }
            let frames = CMSampleBufferGetNumSamples(sampleBuffer)
            guard frames > 0, let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer), let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)), let channel = buffer.floatChannelData?[0] else {
                continue
            }
            buffer.frameLength = AVAudioFrameCount(frames)
            let status = CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: frames * MemoryLayout<Float>.size, destination: channel)
            if status != kCMBlockBufferNoErr {
                continue
            }
            buffers.append(buffer)
            appendedFrames += Double(frames)
        }

        if appendedFrames == 0.0 || buffers.isEmpty {
            // Nothing left to recognize (the previous window ended exactly at the end).
            self.finish(self.words.isEmpty ? .failure(.notRecognized) : .success(self.words))
            return
        }

        self.recognizeWindowBuffers(
            buffers: buffers,
            windowStart: windowStart,
            appendedFrames: appendedFrames,
            reachedEnd: reachedEnd,
            useOnDevice: false,
            didFallbackLocale: false
        )
    }

    private func recognizeWindowBuffers(
        buffers: [AVAudioPCMBuffer],
        windowStart: Double,
        appendedFrames: Double,
        reachedEnd: Bool,
        useOnDevice: Bool,
        didFallbackLocale: Bool
    ) {
        if self.isCancelled {
            return
        }
        guard let recognizer = self.recognizer else {
            self.finish(self.words.isEmpty ? .failure(.notRecognized) : .success(self.words))
            return
        }

        self.windowAttemptId += 1
        let attemptId = self.windowAttemptId
        self.bestWindowWords = []
        self.windowTimer?.invalidate()
        self.windowTimer = nil
        self.task?.cancel()
        self.task = nil

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = useOnDevice && recognizer.supportsOnDeviceRecognition
        if #available(iOS 16.0, *) {
            request.addsPunctuation = true
        }
        request.taskHint = .dictation

        let windowDuration = max(0.5, appendedFrames / MTSpeechStreamRecognizer.sampleRate)
        let timer = SwiftSignalKit.Timer(timeout: MTSpeechStreamRecognizer.windowTimeoutSeconds, repeat: false, completion: { [weak self] in
            guard let strongSelf = self else {
                return
            }
            strongSelf.settleWindowAttempt(
                attemptId: attemptId,
                hadError: true,
                buffers: buffers,
                windowStart: windowStart,
                appendedFrames: appendedFrames,
                reachedEnd: reachedEnd,
                useOnDevice: useOnDevice,
                didFallbackLocale: didFallbackLocale
            )
        }, queue: self.queue)
        self.windowTimer = timer
        timer.start()

        self.task = recognizer.recognitionTask(with: request, resultHandler: { [weak self] result, error in
            guard let strongSelf = self else {
                return
            }
            let isFinal = result?.isFinal ?? false
            let hadError = error != nil
            var candidateWords: [MTSubtitleWord] = []
            if let result = result {
                let segments = result.bestTranscription.segments
                let hasTiming = segments.contains(where: { $0.timestamp > 0.0 || $0.duration > 0.0 })
                if hasTiming {
                    for segment in segments {
                        candidateWords.append(MTSubtitleWord(text: segment.substring, start: windowStart + segment.timestamp, duration: segment.duration))
                    }
                } else {
                    let formatted = result.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !formatted.isEmpty {
                        candidateWords = MTSubtitleCueBuilder.estimatedWords(text: formatted, duration: windowDuration).map { word in
                            MTSubtitleWord(text: word.text, start: windowStart + word.start, duration: word.duration)
                        }
                    }
                }
            }
            let resolvedWords = candidateWords
            strongSelf.queue.async {
                if strongSelf.isCancelled || strongSelf.windowAttemptId != attemptId {
                    return
                }
                if !resolvedWords.isEmpty {
                    strongSelf.bestWindowWords = resolvedWords
                }
                if !isFinal && !hadError {
                    return
                }
                strongSelf.settleWindowAttempt(
                    attemptId: attemptId,
                    hadError: hadError,
                    buffers: buffers,
                    windowStart: windowStart,
                    appendedFrames: appendedFrames,
                    reachedEnd: reachedEnd,
                    useOnDevice: useOnDevice,
                    didFallbackLocale: didFallbackLocale
                )
            }
        })

        for buffer in buffers {
            request.append(buffer)
        }
        request.endAudio()
    }

    private func settleWindowAttempt(
        attemptId: Int,
        hadError: Bool,
        buffers: [AVAudioPCMBuffer],
        windowStart: Double,
        appendedFrames: Double,
        reachedEnd: Bool,
        useOnDevice: Bool,
        didFallbackLocale: Bool
    ) {
        if self.isCancelled || self.windowAttemptId != attemptId {
            return
        }
        self.windowAttemptId += 1
        self.windowTimer?.invalidate()
        self.windowTimer = nil
        self.task?.cancel()
        self.task = nil

        let windowWords = self.bestWindowWords
        self.bestWindowWords = []

        if windowWords.isEmpty, hadError, !useOnDevice, let recognizer = self.recognizer, recognizer.supportsOnDeviceRecognition {
            self.recognizeWindowBuffers(
                buffers: buffers,
                windowStart: windowStart,
                appendedFrames: appendedFrames,
                reachedEnd: reachedEnd,
                useOnDevice: true,
                didFallbackLocale: didFallbackLocale
            )
            return
        }

        if windowWords.isEmpty, self.words.isEmpty, windowStart == 0.0, !didFallbackLocale, let currentLocale = self.recognizer?.locale, let fallback = MTSpeechStreamRecognizer.makeFallbackRecognizer(excluding: currentLocale) {
            self.recognizer = fallback
            self.recognizeWindowBuffers(
                buffers: buffers,
                windowStart: windowStart,
                appendedFrames: appendedFrames,
                reachedEnd: reachedEnd,
                useOnDevice: false,
                didFallbackLocale: true
            )
            return
        }

        if windowWords.isEmpty, didFallbackLocale, windowStart == 0.0, !reachedEnd, let primary = self.primaryRecognizer {
            self.recognizer = primary
        }

        self.words.append(contentsOf: windowWords)
        if reachedEnd {
            self.finish(self.words.isEmpty ? .failure(.notRecognized) : .success(self.words))
        } else {
            self.windowStart = windowStart + appendedFrames / MTSpeechStreamRecognizer.sampleRate
            self.runWindow()
        }
    }
}
