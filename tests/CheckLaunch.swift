import Foundation
import Vision

// Check visible pixels rather than trusting a navigation callback or a running process.
let screenshot = URL(fileURLWithPath: CommandLine.arguments[1])
let request = VNRecognizeTextRequest()
request.recognitionLevel = .accurate
request.recognitionLanguages = ["en-US"]
request.usesCPUOnly = true
try VNImageRequestHandler(url: screenshot, options: [:]).perform([request])
let labels = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string.lowercased() }
let text = labels.joined(separator: " ")
let hasPrompt = text.contains("passcode")
let hasKeypad = ["abc", "def", "ghi", "jkl", "mno", "pqrs", "tuv", "wxyz"].filter { text.contains($0) }.count >= 2
print("Visible passcode prompt: \(hasPrompt), keypad: \(hasKeypad)")
guard hasPrompt && (hasKeypad || text.contains("mongflix") || text.contains("locks when")) else { exit(1) }
