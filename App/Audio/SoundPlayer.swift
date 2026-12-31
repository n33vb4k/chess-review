import AVFoundation
import ReviewCore
import UIKit

/// Plays board sounds and haptics.
///
/// The sounds are *synthesised* at launch (a few milliseconds of maths each) instead of
/// shipped as audio files: no licensing questions, nothing to download, and each one can
/// be tuned by changing a number. A "tock" is a short sine with a fast exponential decay
/// plus a tiny burst of noise at the start, which is what makes it sound like wood rather
/// than a beep. See docs/decisions/0010-sounds.md.
///
/// Which sound to play is decided in ReviewCore (`SoundCue`); this type only makes noise.
@MainActor
final class SoundPlayer {
  static let shared = SoundPlayer()

  private let engine = AVAudioEngine()
  private var players: [AVAudioPlayerNode] = []
  private var nextPlayer = 0
  private var buffers: [SoundCue: AVAudioPCMBuffer] = [:]
  private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
  private var started = false

  private init() {
    for cue in SoundCue.allCases { buffers[cue] = Synth.buffer(for: cue, format: format) }
    // A small pool so overlapping sounds (move + grade chime) don't cut each other off.
    for _ in 0..<4 {
      let p = AVAudioPlayerNode()
      engine.attach(p)
      engine.connect(p, to: engine.mainMixerNode, format: format)
      players.append(p)
    }
  }

  var soundsOn: Bool { UserDefaults.standard.object(forKey: SettingsKey.sounds) as? Bool ?? true }
  var hapticsOn: Bool { UserDefaults.standard.object(forKey: SettingsKey.haptics) as? Bool ?? true }

  func play(_ cue: SoundCue, delay: Duration = .zero) {
    if delay > .zero {
      Task { @MainActor in
        try? await Task.sleep(for: delay)
        self.play(cue)
      }
      return
    }
    if hapticsOn { haptic(for: cue) }
    guard soundsOn, let buffer = buffers[cue] else { return }
    guard startIfNeeded() else { return }
    let p = players[nextPlayer]
    nextPlayer = (nextPlayer + 1) % players.count
    p.stop()
    p.scheduleBuffer(buffer)
    p.play()
  }

  private func startIfNeeded() -> Bool {
    if started && engine.isRunning { return true }
    do {
      // .ambient: respects the silent switch and mixes with music, like a game would.
      try AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
      try AVAudioSession.sharedInstance().setActive(true)
      try engine.start()
      started = true
      return true
    } catch {
      return false
    }
  }

  private func haptic(for cue: SoundCue) {
    switch cue {
    case .move, .castle: UIImpactFeedbackGenerator(style: .light).impactOccurred()
    case .capture, .promote: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    case .check: UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    case .gameEnd: UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    case .good: UINotificationFeedbackGenerator().notificationOccurred(.success)
    case .bad: UINotificationFeedbackGenerator().notificationOccurred(.warning)
    case .illegal: UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
  }
}

/// Builds each sound from a list of notes.
private enum Synth {
  /// One partial: a frequency starting at `at` seconds, decaying over roughly `decay` seconds.
  struct Note {
    var freq: Double
    var at: Double = 0
    var decay: Double = 0.06
    var gain: Double = 0.5
    var noise: Double = 0      // amount of click/noise at the attack
  }

  static func notes(for cue: SoundCue) -> [Note] {
    func tock(_ at: Double, pitch: Double = 520, gain: Double = 0.55, noise: Double = 0.35) -> [Note] {
      [Note(freq: pitch, at: at, decay: 0.05, gain: gain, noise: noise),
       Note(freq: pitch * 2.7, at: at, decay: 0.018, gain: gain * 0.35)]
    }
    switch cue {
    case .move:
      return tock(0)
    case .capture:
      return tock(0, pitch: 430, gain: 0.6, noise: 0.6) + tock(0.028, pitch: 610, gain: 0.45, noise: 0.4)
    case .castle:
      return tock(0, pitch: 500) + tock(0.085, pitch: 470)
    case .check:
      return tock(0, pitch: 540) + [Note(freq: 1318.5, at: 0.02, decay: 0.16, gain: 0.22),
                                    Note(freq: 1760, at: 0.02, decay: 0.12, gain: 0.12)]
    case .promote:
      return tock(0) + [Note(freq: 1046.5, at: 0.04, decay: 0.1, gain: 0.2),
                        Note(freq: 1318.5, at: 0.11, decay: 0.1, gain: 0.2),
                        Note(freq: 1568, at: 0.18, decay: 0.18, gain: 0.22)]
    case .gameEnd:
      return tock(0, pitch: 460, gain: 0.6, noise: 0.5)
        + [523.25, 659.25, 783.99].map { Note(freq: $0, at: 0.05, decay: 0.45, gain: 0.16) }
    case .good:
      return [659.25, 830.61, 987.77, 1318.5].enumerated().map {
        Note(freq: $0.element, at: Double($0.offset) * 0.065, decay: 0.22, gain: 0.2)
      }
    case .bad:
      return [Note(freq: 311.13, at: 0, decay: 0.18, gain: 0.3),
              Note(freq: 233.08, at: 0.13, decay: 0.3, gain: 0.32)]
    case .illegal:
      return [Note(freq: 150, at: 0, decay: 0.06, gain: 0.35, noise: 0.2),
              Note(freq: 155, at: 0, decay: 0.06, gain: 0.25)]
    }
  }

  static func buffer(for cue: SoundCue, format: AVAudioFormat) -> AVAudioPCMBuffer? {
    let notes = notes(for: cue)
    let rate = format.sampleRate
    let length = (notes.map { $0.at + $0.decay * 6 }.max() ?? 0.1) + 0.01
    let frames = AVAudioFrameCount(length * rate)
    guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
          let data = buffer.floatChannelData?[0] else { return nil }
    buffer.frameLength = frames
    var rng = SystemRandomNumberGenerator()
    for i in 0..<Int(frames) {
      let t = Double(i) / rate
      var sample = 0.0
      for n in notes where t >= n.at {
        let local = t - n.at
        let env = exp(-local / n.decay) * min(1, local / 0.0015)  // 1.5 ms attack: no click from a hard start
        sample += n.gain * env * sin(2 * .pi * n.freq * local)
        if n.noise > 0, local < 0.006 {
          sample += n.noise * exp(-local / 0.0015) * Double.random(in: -1...1, using: &rng) * 0.5
        }
      }
      data[i] = Float(max(-1, min(1, sample * 0.8)))
    }
    return buffer
  }
}
