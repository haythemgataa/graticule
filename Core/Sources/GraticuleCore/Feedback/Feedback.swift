import AppKit
import AVFoundation

/// What the overlay lets the hand feel and the ear hear: a tap of the trackpad and a small sound
/// for what the user did on purpose and what came of it (CLAUDE.md, section 20). Nothing for what
/// happens all the time: moving the mouse, an edge passing under the cursor.
///
/// The sounds are small dry things (ticks, a knock, a pop), made with earshot
/// from `scripts/sounds.json` and kept in `Sounds/`.
public enum Feedback {
    /// The Play Sounds switch. The app sets it before every session.
    public static var playsSounds = true
    /// The Haptic Feedback switch: taps on a Force Touch trackpad, felt while a finger is on it.
    public static var usesHaptics = true

    package enum Event: CaseIterable {
        /// A tool opens with its launch animation: a run of small ticks in the animation's own time.
        case launchMeasure, launchGuides
        /// A drag found no object.
        case miss
        /// The cursor came onto a selection or a guide that a click would remove.
        case hover
        /// The zoom lens opened, closed, or came to another whole zoom.
        case lensOpen, lensClose, zoomStep

        /// The file in `Sounds/`, without its extension. Nil: felt only.
        package var sound: String? {
            switch self {
            case .launchMeasure: "launch_measure"
            case .launchGuides: "launch_guides"
            case .miss: "miss"
            case .hover: nil
            case .lensOpen: "lens_open"
            case .lensClose: "lens_close"
            case .zoomStep: "zoom_step"
            }
        }

        /// Alignment for coming onto something, level change for a step of the zoom, generic for
        /// the rest. Nil: heard only (a session can open with no hand on the trackpad).
        package var haptic: NSHapticFeedbackManager.FeedbackPattern? {
            switch self {
            case .launchMeasure, .launchGuides: nil
            case .hover: .alignment
            case .lensOpen, .lensClose, .zoomStep: .levelChange
            case .miss: .generic
            }
        }
    }

    /// Read the sounds, in the background. Call once at app launch, so the first session's
    /// first sound doesn't wait for them.
    public static func prepare() {
        Sounds.shared.load()
    }

    /// What the zoom lens opening feels and sounds like, for the switches in Settings.
    public static func sample() {
        give(.lensOpen)
    }

    /// Where a sound is kept.
    package static func file(of sound: String) -> URL? {
        Bundle.module.url(forResource: sound, withExtension: "wav", subdirectory: "Sounds")
    }

    package static func give(_ event: Event) {
        if usesHaptics, let pattern = event.haptic {
            NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
        }
        if playsSounds, let sound = event.sound {
            Sounds.shared.play(sound)
        }
    }
}

extension Feedback {
    /// Fade an event's sound out if it is still playing: what it went with was cut short.
    package static func hush(_ event: Event) {
        if let sound = event.sound { Sounds.shared.hush(sound) }
    }
}

/// The sound files, each with a few players so one can sound over itself (a fast scroll through the zoom's stops).
/// Everything runs on a queue of its own: starting the audio device can take tens of
/// milliseconds, and a mouse move or a key press never waits for it.
private final class Sounds {
    static let shared = Sounds()

    private static let volume: Float = 0.5
    private static let voices = 3
    /// The same sound again sooner than this is left out: a scroll flying through the zoom's stops.
    private static let gap: CFTimeInterval = 0.03

    private let queue = DispatchQueue(label: "cv.haythem.graticule.sounds", qos: .userInteractive)
    private var players: [String: [AVAudioPlayer]] = [:]
    private var turn: [String: Int] = [:]
    private var lastPlayed: [String: CFTimeInterval] = [:]
    private var isLoaded = false

    func load() {
        queue.async { self.loadNow() }
    }

    func play(_ name: String) {
        let now = CACurrentMediaTime()
        queue.async {
            self.loadNow()
            guard let voices = self.players[name], !voices.isEmpty else { return }
            if let last = self.lastPlayed[name], now - last < Self.gap { return }
            self.lastPlayed[name] = now
            let index = self.turn[name, default: 0]
            self.turn[name] = (index + 1) % voices.count
            let player = voices[index]
            player.volume = Self.volume     // it may have been hushed
            player.currentTime = 0
            player.play()
        }
    }

    func hush(_ name: String) {
        queue.async {
            for player in self.players[name] ?? [] where player.isPlaying {
                player.setVolume(0, fadeDuration: 0.06)
            }
        }
    }

    private func loadNow() {
        guard !isLoaded else { return }
        isLoaded = true
        for name in Set(Feedback.Event.allCases.compactMap(\.sound)) {
            guard let url = Feedback.file(of: name) else { continue }
            players[name] = (0..<Self.voices).compactMap { _ in
                let player = try? AVAudioPlayer(contentsOf: url)
                player?.volume = Self.volume
                return player
            }
        }
    }
}
