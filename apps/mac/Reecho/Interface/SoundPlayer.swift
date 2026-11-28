// SoundPlayer.swift
// Plays the sound cues. The samples come from ReechoCore's synthesizer; no
// audio file is shipped.

import AVFoundation
import ReechoCore

@MainActor
final class SoundPlayer {
    private var players: [SoundCue: AVAudioPlayer] = [:]

    init() {
        for cue in SoundCue.allCases {
            let player = try? AVAudioPlayer(data: ToneSynthesizer.wave(ToneSynthesizer.samples(for: cue)))
            player?.prepareToPlay()
            players[cue] = player
        }
    }

    func play(_ cue: SoundCue) {
        guard let player = players[cue] else { return }
        player.currentTime = 0
        player.play()
    }
}
