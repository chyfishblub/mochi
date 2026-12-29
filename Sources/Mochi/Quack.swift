import AVFoundation

/// Mochi's quack: a real recording bundled with the app (see Resources/CREDITS.md).
@MainActor
enum Quack {
    private static let player: AVAudioPlayer? = {
        guard let url = Bundle.main.url(forResource: "quack", withExtension: "wav") else { return nil }
        let player = try? AVAudioPlayer(contentsOf: url)
        player?.volume = 0.5
        player?.prepareToPlay()
        return player
    }()

    static func play() {
        player?.currentTime = 0
        player?.play()
    }
}
