// Route a known recording to a virtual microphone on a disposable Mac for the call capture check.
import AVFoundation
import Foundation

guard CommandLine.arguments.count == 3 else {
    fputs("Usage: swift play-on-device.swift audio.wav output-device-UID\n", stderr)
    exit(2)
}
let file = URL(fileURLWithPath: CommandLine.arguments[1])
let route = CommandLine.arguments[2]
let player = try AVAudioPlayer(contentsOf: file)
player.currentDevice = route
player.numberOfLoops = -1
guard player.currentDevice == route, player.prepareToPlay(), player.play() else {
    fputs("Could not play the fixture on the supplied output device.\n", stderr)
    exit(1)
}
RunLoop.main.run()
