// Verify the real simulator display is showing the game, using public board labels.
import Foundation
import Vision

let request = VNRecognizeTextRequest()
request.recognitionLevel = .accurate
let image = URL(fileURLWithPath: CommandLine.arguments[1])
try VNImageRequestHandler(url: image).perform([request])
let labels = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string.lowercased() }
let anchors = ["draw pile", "last move", "current turn", "discard", "individual game", "teams"]
let visible = anchors.filter { anchor in labels.contains { $0.contains(anchor) } }
guard visible.count >= 2 else {
    FileHandle.standardError.write(Data("Game board labels missing in \(image.lastPathComponent)\n".utf8))
    exit(1)
}
print("Verified board labels: " + visible.joined(separator: ", "))
