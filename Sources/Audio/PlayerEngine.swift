import Foundation
import AVFoundation
import MediaPlayer
import SwiftUI

enum RepeatMode: Int, CaseIterable, Codable {
    case off, all, one
}

/// Off, plain shuffle, or Smart Shuffle (shuffle with similar songs mixed in).
enum ShuffleMode: Int, Codable {
    case off, shuffle, smart
}

struct PlaybackContext: Equatable, Codable {
    var name: String
    var item: LibraryItem?
}

/// Playback settings, as the Settings > Playback page stores them.
enum AudioPrefs {
    static let d = UserDefaults.standard
    static var gapless: Bool { d.object(forKey: "settings.gapless") as? Bool ?? true }
    static var crossfade: Double { d.object(forKey: "settings.crossfade") as? Double ?? 0 }
    static var autoplay: Bool { d.object(forKey: "settings.autoplay") as? Bool ?? true }
    static var mono: Bool { d.bool(forKey: "settings.mono") }
    static var smartShuffle: Bool { d.object(forKey: "settings.smartShuffle") as? Bool ?? true }
    /// "fewer" (Fewer repeats) or "standard".
    static var shuffleStyle: String { d.string(forKey: "settings.shuffleStyle") ?? "fewer" }
    static var normalize: Bool { d.object(forKey: "settings.normalize") as? Bool ?? true }
    /// "quiet" / "normal" / "loud"
    static var volumeLevel: String { d.string(forKey: "settings.volumeLevel") ?? "normal" }
    static var eqOn: Bool { d.bool(forKey: "settings.eq.on") }
    static var eqGains: [Float] {
        (d.array(forKey: "settings.eq.gains") as? [Double])?.map(Float.init) ?? Array(repeating: 0, count: 6)
    }

    /// Loudness targets in LUFS for each volume level.
    static var targetLUFS: Float {
        switch volumeLevel {
        case "quiet": return -19
        case "loud": return -11
        default: return -14
        }
    }
}

/// One side of the two-deck engine: a player node and the file on it.
@MainActor
final class Deck {
    let node = AVAudioPlayerNode()
    var file: AVAudioFile?
    var track: Track?
    var startFrame: AVAudioFramePosition = 0
    var connectedFormat: AVAudioFormat?
    /// Bumped on every (re)schedule so stale completion callbacks are ignored.
    var generation = 0
    var gain: Float = 1     // loudness normalisation
    var fade: Float = 1     // crossfade envelope
    var startHost: UInt64?  // host time it is scheduled to start, if in the future

    var sampleRate: Double { file?.processingFormat.sampleRate ?? 44_100 }
    var length: Double { file.map { Double($0.length) / $0.processingFormat.sampleRate } ?? 0 }

    /// Seconds into the file, or nil if the node is not rendering.
    var position: Double? {
        guard let nt = node.lastRenderTime, nt.isSampleTimeValid,
              let pt = node.playerTime(forNodeTime: nt) else { return nil }
        return Double(startFrame) / sampleRate + Double(pt.sampleTime) / pt.sampleRate
    }

    /// True once a deck scheduled for the future has actually started.
    var hasStarted: Bool {
        guard let nt = node.lastRenderTime, let pt = node.playerTime(forNodeTime: nt) else { return false }
        return pt.sampleTime >= 0 && node.isPlaying
    }

    func applyVolume() { node.volume = gain * fade }

    func reset() {
        generation += 1
        node.stop()
        file = nil
        track = nil
        startFrame = 0
        fade = 1
        startHost = nil
    }
}

@MainActor
final class PlayerEngine: ObservableObject {

    @Published private(set) var current: Track?
    @Published private(set) var isPlaying = false
    @Published private(set) var progress: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var shuffleMode: ShuffleMode = .off
    @Published private(set) var repeatMode: RepeatMode = .off
    @Published private(set) var context = PlaybackContext(name: "", item: nil)
    @Published private(set) var userQueue: [Track] = []
    @Published private(set) var fromUserQueue = false
    /// Track ids Smart Shuffle added (shown with a sparkle in the queue).
    @Published private(set) var smartPicks: Set<String> = []
    @Published private(set) var rate: Float = Float(UserDefaults.standard.object(forKey: "player.rate") as? Double ?? 1)
    @Published private(set) var sleepEnd: Date?
    @Published private(set) var sleepAtTrackEnd = false

    var isShuffled: Bool { shuffleMode != .off }

    /// Similar songs, for radio, autoplay and Smart Shuffle. Set by the app.
    var radioProvider: ((Track) -> [Track])?

    /// The context in the order it was handed to us, and the order we play it
    /// in (shuffled or not). `index` points into `queue`.
    private var natural: [Track] = []
    private var queue: [Track] = []
    private var index = 0

    // Audio graph: deck A / deck B -> mix -> time-pitch -> EQ -> main mixer.
    private let engine = AVAudioEngine()
    private let mix = AVAudioMixerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private let eq = AVAudioUnitEQ(numberOfBands: 6)
    private var decks: [Deck] = []
    private var active = 0
    private var armed = false        // next song scheduled on the other deck
    private var ticker: Timer?
    private var lastPublish = Date.distantPast
    private var lastSave = Date.distantPast
    private var sleepTask: Task<Void, Never>?
    private var history: [String] = UserDefaults.standard.stringArray(forKey: "player.history") ?? []

    static let eqFrequencies: [Float] = [60, 150, 400, 1000, 2400, 15000]

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        decks = [Deck(), Deck()]
        buildGraph()
        wireRemoteCommands()
        observeSession()
    }

    // MARK: Graph

    private func buildGraph() {
        for d in decks { engine.attach(d.node) }
        engine.attach(mix)
        engine.attach(timePitch)
        engine.attach(eq)
        let sr = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let stereo = AVAudioFormat(standardFormatWithSampleRate: sr > 0 ? sr : 44_100, channels: 2)
        for (i, d) in decks.enumerated() {
            engine.connect(d.node, to: mix, fromBus: 0, toBus: i, format: stereo)
            d.connectedFormat = stereo
        }
        engine.connect(mix, to: timePitch, format: stereo)
        engine.connect(timePitch, to: eq, format: stereo)
        connectOutput()
        timePitch.rate = rate
        applyEQ()
        engine.prepare()
    }

    /// Mono audio: everything is summed to one channel before the output.
    private func connectOutput() {
        let sr = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let fmt = AVAudioFormat(standardFormatWithSampleRate: sr > 0 ? sr : 44_100,
                                channels: AudioPrefs.mono ? 1 : 2)
        engine.disconnectNodeOutput(eq)
        engine.connect(eq, to: engine.mainMixerNode, format: fmt)
    }

    func applyEQ() {
        let gains = AudioPrefs.eqGains
        for (i, band) in eq.bands.enumerated() {
            band.frequency = Self.eqFrequencies[i]
            band.filterType = i == 0 ? .lowShelf : (i == 5 ? .highShelf : .parametric)
            band.bandwidth = 1.0
            band.gain = i < gains.count ? gains[i] : 0
            band.bypass = false
        }
        eq.bypass = !AudioPrefs.eqOn
    }

    /// Called by the Playback settings page whenever something changes.
    func reloadSettings() {
        applyEQ()
        connectOutput()
        for d in decks where d.track != nil {
            d.gain = gain(for: d.track!)
            d.applyVolume()
        }
        disarm()
    }

    private func startEngine() {
        guard !engine.isRunning else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        try? engine.start()
    }

    // MARK: Queue access

    var nextFromContext: [Track] {
        index + 1 < queue.count ? Array(queue[(index + 1)...]) : []
    }

    var nextUp: Track? {
        userQueue.first ?? nextFromContext.first ?? (repeatMode == .all ? queue.first : nil)
    }

    func isContext(_ item: LibraryItem) -> Bool { context.item == item }

    // MARK: Starting playback

    func play(_ track: Track, in list: [Track], context: PlaybackContext) {
        natural = list.isEmpty ? [track] : list
        self.context = context
        queue = shuffleMode == .off ? natural : shuffledOrder(first: track)
        index = queue.firstIndex(of: track) ?? 0
        fromUserQueue = false
        start(queue[index], autoplay: true)
    }

    func shufflePlay(_ list: [Track], context: PlaybackContext) {
        guard let first = list.randomElement() else { return }
        if shuffleMode == .off { shuffleMode = .shuffle }
        play(first, in: list, context: context)
    }

    func playRadio(_ seed: Track) {
        let rest = (radioProvider?(seed) ?? []).filter { $0 != seed }
        shuffleMode = .off
        play(seed, in: [seed] + rest, context: PlaybackContext(name: "\(seed.title) Radio", item: nil))
    }

    func jump(toContextTrack track: Track) {
        guard let i = queue.firstIndex(of: track) else { return }
        index = i
        fromUserQueue = false
        start(track, autoplay: true)
    }

    // MARK: Queue editing (Queue / Edit Queue sheets)

    func addToQueue(_ track: Track) { userQueue.append(track); disarm() }
    func removeFromQueue(at offsets: IndexSet) { userQueue.remove(atOffsets: offsets); disarm() }
    func clearQueue() { userQueue.removeAll(); disarm() }

    /// Everything after the current song, queued songs first.
    var upcoming: [Track] { userQueue + nextFromContext }

    /// Replace everything after the current song (positions into `upcoming`).
    private func setUpcoming(_ list: [Track]) {
        userQueue = []
        if queue.isEmpty {
            queue = list
            index = 0
        } else {
            queue = Array(queue[...min(index, queue.count - 1)]) + list
        }
        disarm()
        save()
    }

    func moveUpcoming(from source: IndexSet, to destination: Int) {
        var list = upcoming
        list.move(fromOffsets: source, toOffset: destination)
        setUpcoming(list)
    }

    func removeUpcoming(at offsets: IndexSet) {
        var list = upcoming
        list.remove(atOffsets: offsets)
        setUpcoming(list)
    }

    /// Selected songs go to the top of what plays next, keeping their order.
    func moveUpcomingToTop(_ offsets: IndexSet) {
        let list = upcoming
        let picked = offsets.sorted().map { list[$0] }
        let rest = list.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        setUpcoming(picked + rest)
    }

    func reshuffle() {
        guard shuffleMode != .off, let cur = current else { return }
        queue = shuffledOrder(first: cur)
        index = 0
        disarm()
        save()
    }

    // MARK: Shuffle

    /// Off -> Shuffle -> Smart Shuffle (if enabled in settings) -> Off.
    func toggleShuffle() {
        switch shuffleMode {
        case .off: shuffleMode = .shuffle
        case .shuffle: shuffleMode = AudioPrefs.smartShuffle ? .smart : .off
        case .smart: shuffleMode = .off
        }
        let anchor = fromUserQueue ? (queue.indices.contains(index) ? queue[index] : nil) : current
        if shuffleMode == .off {
            smartPicks = []
            queue = natural
            index = anchor.flatMap { natural.firstIndex(of: $0) } ?? 0
        } else {
            queue = anchor.map { shuffledOrder(first: $0) } ?? natural.shuffled()
            index = 0
        }
        disarm()
        save()
    }

    /// Fewer repeats pushes recently heard songs to the back; Smart Shuffle
    /// slips a similar song in after every three.
    private func shuffledOrder(first: Track) -> [Track] {
        var rest = natural.filter { $0 != first }.shuffled()
        if AudioPrefs.shuffleStyle == "fewer" {
            let recent = Set(history.suffix(50))
            rest = rest.filter { !recent.contains($0.id) } + rest.filter { recent.contains($0.id) }
        }
        guard shuffleMode == .smart else { smartPicks = []; return [first] + rest }
        let inContext = Set(natural.map(\.id))
        var picks = (radioProvider?(first) ?? []).filter { !inContext.contains($0.id) }.shuffled()
        var out: [Track] = [first]
        var ids: Set<String> = []
        for (i, t) in rest.enumerated() {
            out.append(t)
            if i % 3 == 2, let p = picks.popLast() { out.append(p); ids.insert(p.id) }
        }
        smartPicks = ids
        return out
    }

    func cycleRepeat() {
        repeatMode = RepeatMode(rawValue: (repeatMode.rawValue + 1) % RepeatMode.allCases.count) ?? .off
        disarm()
        save()
    }

    // MARK: Transport

    private var deck: Deck { decks[active] }
    private var other: Deck { decks[1 - active] }

    private func start(_ track: Track, autoplay: Bool, at time: Double = 0) {
        disarm()
        other.reset()
        let d = deck
        d.reset()
        current = track
        duration = track.duration
        progress = time
        noteHistory(track)
        guard load(track, on: d) else {
            // Unreadable file: skip it rather than stall.
            if autoplay { DispatchQueue.main.async { self.next() } }
            return
        }
        if duration <= 0 { duration = d.length }
        schedule(d, from: time)
        if autoplay {
            startEngine()
            d.node.play()
        }
        isPlaying = autoplay
        startTicker()
        publishNowPlaying()
        save()
        prefetchLoudness()
    }

    /// Open the file on a deck, matching the deck's connection to its format.
    private func load(_ track: Track, on d: Deck) -> Bool {
        guard let f = try? AVAudioFile(forReading: track.url) else { return false }
        d.file = f
        d.track = track
        let fmt = f.processingFormat
        if d.connectedFormat?.sampleRate != fmt.sampleRate || d.connectedFormat?.channelCount != fmt.channelCount {
            engine.disconnectNodeOutput(d.node)
            let bus = decks.firstIndex { $0 === d } ?? 0
            engine.connect(d.node, to: mix, fromBus: 0, toBus: bus, format: fmt)
            d.connectedFormat = fmt
        }
        d.gain = gain(for: track)
        d.fade = 1
        d.applyVolume()
        return true
    }

    private func schedule(_ d: Deck, from seconds: Double) {
        guard let f = d.file else { return }
        d.generation += 1
        let gen = d.generation
        d.node.stop()
        let startFrame = AVAudioFramePosition(max(0, min(seconds, d.length - 0.05)) * d.sampleRate)
        d.startFrame = startFrame
        let frames = AVAudioFrameCount(max(f.length - startFrame, 1))
        d.node.scheduleSegment(f, startingFrame: startFrame, frameCount: frames, at: nil,
                               completionCallbackType: .dataPlayedBack) { [weak self, weak d] _ in
            Task { @MainActor in
                guard let self, let d, d.generation == gen else { return }
                self.deckFinished(d)
            }
        }
    }

    private func deckFinished(_ d: Deck) {
        if d === other {           // the outgoing deck of a crossfade
            d.reset()
            return
        }
        if armed, other.hasStarted || other.startHost != nil {
            promoteOther()
            return
        }
        finished()
    }

    private func finished() {
        if sleepAtTrackEnd {
            cancelSleepTimer()
            setPlaying(false)
            seek(to: 0)
            return
        }
        if repeatMode == .one {
            seek(to: 0)
            setPlaying(true)
            return
        }
        next()
    }

    func setPlaying(_ on: Bool) {
        guard current != nil else { return }
        if on {
            startEngine()
            if deck.file == nil, let cur = current { start(cur, autoplay: true, at: progress); return }
            deck.node.play()
            if armed && other.hasStarted { other.node.play() }
        } else {
            progress = deck.position ?? progress
            disarm()
            deck.node.pause()
            engine.pause()
        }
        isPlaying = on
        updateNowPlayingElapsed()
        save()
    }

    func togglePlayPause() { setPlaying(!isPlaying) }

    /// Advance the queue state and return the next song, or nil at the end.
    private func advance(commit: Bool) -> (Track, fromUser: Bool, newIndex: Int)? {
        if let t = userQueue.first {
            if commit { userQueue.removeFirst() }
            return (t, true, index)
        }
        if index + 1 < queue.count { return (queue[index + 1], false, index + 1) }
        if repeatMode == .all, let f = queue.first { return (f, false, 0) }
        return nil
    }

    func next() {
        if let r = advance(commit: true) {
            index = r.newIndex
            fromUserQueue = r.fromUser
            start(r.0, autoplay: true)
            return
        }
        if AudioPrefs.autoplay, let seed = current,
           let more = radioProvider?(seed).filter({ $0 != seed }), !more.isEmpty {
            natural = more
            queue = more
            index = 0
            context = PlaybackContext(name: "Autoplay", item: nil)
            fromUserQueue = false
            start(queue[0], autoplay: true)
            return
        }
        setPlaying(false)
        seek(to: 0)
    }

    /// Restart the song unless you're within its first 3 seconds -- then step
    /// back. `force` skips straight back (used by the mini-player swipe).
    func previous(force: Bool = false) {
        if !force && progress > 3 {
            seek(to: 0)
            return
        }
        guard !queue.isEmpty else { seek(to: 0); return }
        if fromUserQueue {
            fromUserQueue = false
            start(queue[index], autoplay: true)
            return
        }
        guard index > 0 else { seek(to: 0); return }
        index -= 1
        start(queue[index], autoplay: true)
    }

    func seek(to seconds: Double) {
        disarm()
        let d = deck
        guard d.file != nil else { progress = seconds; return }
        let wasPlaying = isPlaying
        schedule(d, from: seconds)
        d.fade = 1
        d.applyVolume()
        if wasPlaying { d.node.play() }
        progress = seconds
        updateNowPlayingElapsed()
    }

    // MARK: Gapless / crossfade

    /// Every 50 ms: progress, and getting the next song ready on the other
    /// deck so it starts exactly when this one ends (gapless) or overlaps it
    /// by the crossfade length with equal-power fades.
    private func startTicker() {
        guard ticker == nil else { return }
        ticker = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func tick() {
        guard isPlaying, let pos = deck.position else { return }
        let remaining = deck.length - pos
        let xf = repeatMode == .one ? 0 : AudioPrefs.crossfade
        let wantsArm = (AudioPrefs.gapless || xf > 0) && repeatMode != .one && !sleepAtTrackEnd

        if wantsArm && !armed && remaining < max(xf, 0) + 2.5 && remaining > 0.2 {
            arm(remaining: remaining, crossfade: xf)
        }

        if armed && xf > 0, let startHost = other.startHost {
            let now = mach_absolute_time()
            if now >= startHost {
                let elapsed = AVAudioTime.seconds(forHostTime: now - startHost) * Double(rate)
                let t = min(max(elapsed / xf, 0), 1)
                other.fade = Float(sin(t * .pi / 2))
                deck.fade = Float(cos(t * .pi / 2))
                other.applyVolume()
                deck.applyVolume()
                if t > 0.02 && other.hasStarted { promoteOther() }
                return
            }
        }

        if Date().timeIntervalSince(lastPublish) > 0.25 {
            lastPublish = Date()
            progress = pos
            if Date().timeIntervalSince(lastSave) > 5 { save() }
        }
    }

    private func arm(remaining: Double, crossfade: Double) {
        guard let r = advance(commit: false), let nt = deck.node.lastRenderTime else { return }
        let o = other
        o.reset()
        guard load(r.0, on: o) else { return }
        schedule(o, from: 0)
        let lead = max(remaining - crossfade, 0) / Double(rate)
        let host = nt.hostTime + AVAudioTime.hostTime(forSeconds: lead)
        o.startHost = host
        o.fade = crossfade > 0 ? 0 : 1
        o.applyVolume()
        o.node.play(at: AVAudioTime(hostTime: host))
        armed = true
    }

    /// The other deck has taken over: make it the current song.
    private func promoteOther() {
        guard armed, let r = advance(commit: true) else { return }
        let t = r.0, user = r.fromUser, i = r.newIndex
        armed = false
        let old = deck
        active = 1 - active
        index = i
        fromUserQueue = user
        current = t
        duration = t.duration > 0 ? t.duration : deck.length
        progress = deck.position ?? 0
        deck.startHost = nil
        if AudioPrefs.crossfade <= 0 { old.reset() }   // a crossfade lets it finish fading
        noteHistory(t)
        publishNowPlaying()
        save()
        prefetchLoudness()
        // Keep fading the outgoing deck to silence over the rest of the overlap.
        if AudioPrefs.crossfade > 0 {
            let xf = AudioPrefs.crossfade
            Task { @MainActor [weak self, weak old] in
                let steps = 40
                for s in 0...steps {
                    try? await Task.sleep(for: .seconds(xf / Double(steps)))
                    guard let self, let old, old.track != nil, old !== self.deck else { return }
                    let tt = Double(s) / Double(steps)
                    old.fade = Float(cos((0.02 + tt * 0.98) * .pi / 2))
                    old.applyVolume()
                    self.deck.fade = Float(sin((0.02 + tt * 0.98) * .pi / 2))
                    self.deck.applyVolume()
                }
                old?.reset()
                self?.deck.fade = 1
                self?.deck.applyVolume()
            }
        }
    }

    /// Cancel a prepared next song (queue changed, seek, pause...).
    private func disarm() {
        guard armed else { return }
        armed = false
        other.reset()
        deck.fade = 1
        deck.applyVolume()
    }

    // MARK: Loudness normalisation

    private var loudness: [String: [Double]] =
        (UserDefaults.standard.dictionary(forKey: "player.loudness") as? [String: [Double]]) ?? [:]

    private func gain(for track: Track) -> Float {
        guard AudioPrefs.normalize else { return 1 }
        guard let m = loudness[track.id], m.count == 2 else {
            measureLoudness(track)
            return pow(10, -5 / 20)        // typical master until measured
        }
        var db = AudioPrefs.targetLUFS - Float(m[0])
        db = min(db, Float(-m[1]) - 1)      // never push peaks past full scale
        return pow(10, db / 20)
    }

    private var measuring: Set<String> = []

    private func measureLoudness(_ track: Track) {
        guard !measuring.contains(track.id) else { return }
        measuring.insert(track.id)
        let url = track.url, id = track.id
        Task.detached(priority: .utility) {
            let m = Self.measure(url)
            await MainActor.run {
                self.measuring.remove(id)
                guard let m else { return }
                self.loudness[id] = [m.lufs, m.peak]
                UserDefaults.standard.set(self.loudness, forKey: "player.loudness")
                for d in self.decks where d.track?.id == id {
                    d.gain = self.gain(for: d.track!)
                    d.applyVolume()
                }
            }
        }
    }

    private func prefetchLoudness() {
        guard AudioPrefs.normalize else { return }
        for t in upcoming.prefix(3) where loudness[t.id] == nil { measureLoudness(t) }
    }

    /// Gated loudness estimate from 400 ms blocks sampled across the file.
    nonisolated static func measure(_ url: URL) -> (lufs: Double, peak: Double)? {
        guard let f = try? AVAudioFile(forReading: url) else { return nil }
        let sr = f.processingFormat.sampleRate
        let block = AVAudioFrameCount(sr * 0.4)
        guard f.length > AVAudioFramePosition(block),
              let buf = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: block) else { return nil }
        let count = 60
        var energies: [Double] = []
        var peak: Float = 0
        for i in 0..<count {
            f.framePosition = AVAudioFramePosition(Double(f.length - AVAudioFramePosition(block)) * Double(i) / Double(count - 1))
            guard (try? f.read(into: buf, frameCount: block)) != nil, let ch = buf.floatChannelData else { continue }
            let n = Int(buf.frameLength)
            var sum: Double = 0
            for c in 0..<Int(buf.format.channelCount) {
                let p = ch[c]
                for s in 0..<n {
                    let v = p[s]
                    sum += Double(v * v)
                    peak = max(peak, abs(v))
                }
            }
            energies.append(sum / Double(max(n, 1)))
        }
        let loud = energies.filter { 10 * log10($0 + 1e-12) > -70 }
        guard !loud.isEmpty else { return nil }
        let mean = loud.reduce(0, +) / Double(loud.count)
        let gated = loud.filter { $0 > mean * 0.1 }          // relative gate, -10 dB
        let use = gated.isEmpty ? loud : gated
        let e = use.reduce(0, +) / Double(use.count)
        return (10 * log10(e + 1e-12) - 0.691, 20 * log10(Double(max(peak, 1e-6))))
    }

    // MARK: Speed, sleep timer

    func setRate(_ r: Float) {
        rate = min(max((r * 10).rounded() / 10, 0.5), 3.5)
        UserDefaults.standard.set(Double(rate), forKey: "player.rate")
        timePitch.rate = rate
        disarm()
        updateNowPlayingElapsed()
    }

    func setSleepTimer(minutes: Int) {
        cancelSleepTimer()
        sleepEnd = Date().addingTimeInterval(TimeInterval(minutes * 60))
        sleepTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(minutes * 60))
            guard !Task.isCancelled else { return }
            self?.setPlaying(false)
            self?.sleepEnd = nil
        }
    }

    func setSleepAtTrackEnd() {
        cancelSleepTimer()
        sleepAtTrackEnd = true
        disarm()
    }

    func cancelSleepTimer() {
        sleepTask?.cancel()
        sleepTask = nil
        sleepEnd = nil
        sleepAtTrackEnd = false
    }

    private func noteHistory(_ t: Track) {
        history.append(t.id)
        if history.count > 200 { history.removeFirst(history.count - 200) }
        UserDefaults.standard.set(history, forKey: "player.history")
    }

    // MARK: Persisting the session

    private struct Saved: Codable {
        var currentID: String
        var queueIDs: [String]
        var naturalIDs: [String]
        var index: Int
        var progress: Double
        var shuffled: Bool
        var shuffleMode: ShuffleMode?
        var repeatMode: RepeatMode
        var context: PlaybackContext
    }

    func save() {
        lastSave = Date()
        guard let current else { return }
        let s = Saved(currentID: current.id,
                      queueIDs: queue.map(\.id),
                      naturalIDs: natural.map(\.id),
                      index: index,
                      progress: progress,
                      shuffled: shuffleMode != .off,
                      shuffleMode: shuffleMode,
                      repeatMode: repeatMode,
                      context: context)
        if let data = try? JSONEncoder().encode(s) {
            UserDefaults.standard.set(data, forKey: "player.session")
        }
    }

    /// Bring back the last song, paused where it was left.
    func restore(using library: MusicLibrary) {
        guard current == nil,
              let data = UserDefaults.standard.data(forKey: "player.session"),
              let s = try? JSONDecoder().decode(Saved.self, from: data),
              let cur = library.track(s.currentID) else { return }
        natural = s.naturalIDs.compactMap(library.track)
        queue = s.queueIDs.compactMap(library.track)
        if queue.isEmpty { queue = [cur] }
        if natural.isEmpty { natural = queue }
        index = queue.firstIndex(of: cur) ?? 0
        shuffleMode = s.shuffleMode ?? (s.shuffled ? .shuffle : .off)
        repeatMode = s.repeatMode
        context = s.context
        start(cur, autoplay: false, at: s.progress)
    }

    // MARK: Audio session

    private func observeSession() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let info = note.userInfo,
                  let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            let optRaw = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let resume = AVAudioSession.InterruptionOptions(rawValue: optRaw).contains(.shouldResume)
            MainActor.assumeIsolated {
                guard let self else { return }
                if type == .began { self.setPlaying(false) }
                else if resume { self.setPlaying(true) }
            }
        }
        nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
            // Headphones pulled: pause rather than blast the speaker.
            MainActor.assumeIsolated { self?.setPlaying(false) }
        }
        // Output changed (headphones, Bluetooth): the engine stops itself.
        nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let cur = self.current else { return }
                let pos = self.deck.position ?? self.progress
                let playing = self.isPlaying
                self.connectOutput()
                self.start(cur, autoplay: playing, at: pos)
            }
        }
    }

    // MARK: Lock screen / Control Centre

    private func wireRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.setPlaying(true) }
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.setPlaying(false) }
            return .success
        }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        c.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        c.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        c.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let t = e.positionTime
            Task { @MainActor in self?.seek(to: t) }
            return .success
        }
    }

    private func publishNowPlaying() {
        guard let track = current else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: progress,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(rate) : 0.0,
        ]
        if !track.album.isEmpty { info[MPMediaItemPropertyAlbumTitle] = track.album }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info

        guard track.hasArtwork else { return }
        let id = track.id
        Task { @MainActor in
            guard let art = await ArtworkStore.shared.load(id), self.current?.id == id else { return }
            var updated = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
            updated[MPMediaItemPropertyArtwork] = Self.makeArtwork(art)
            MPNowPlayingInfoCenter.default().nowPlayingInfo = updated
        }
    }

    /// Built outside the main actor on purpose: the system calls this handler
    /// on a background queue, and a closure formed in a @MainActor context
    /// traps there on iOS 18.
    nonisolated private static func makeArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    private func updateNowPlayingElapsed() {
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = progress
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? Double(rate) : 0.0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
