import Foundation
import DymeCore

// swift run behavior-report                      → markdown report of the 100 hand-judged cases
// swift run behavior-report --export 2000 [seed] → JSONL of generated days for the labelling panel
//   Each line: {"id", "narrative", "engine": {"delta", "band", "findings"}}.
//   Labellers (people or models) see only "narrative"; "engine" is for comparing afterwards.
let args = CommandLine.arguments
if let i = args.firstIndex(of: "--export") {
    let count = args.count > i + 1 ? Int(args[i + 1]) ?? 1000 : 1000
    let seed = args.count > i + 2 ? UInt64(args[i + 2]) ?? 42 : 42
    let engine = BehaviorEngine()
    let enc = JSONEncoder()
    enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    for (n, day) in BehaviorScenarioGenerator(seed: seed).days(count).enumerated() {
        let v = engine.evaluate(day)
        let row: [String: AnyEncodable] = [
            "id": .init("gen-\(seed)-\(n)"),
            "narrative": .init(day.narrative),
            "engine": .init(["delta": AnyEncodable(v.delta), "band": AnyEncodable(v.band.rawValue),
                             "findings": AnyEncodable(v.findings.map(\.kind.rawValue))]),
        ]
        print(String(decoding: try enc.encode(row), as: UTF8.self))
    }
} else {
    print(BehaviorCalibration.markdown(BehaviorCalibration().run()))
}

struct AnyEncodable: Encodable {
    let encodeBody: (Encoder) throws -> Void
    init<T: Encodable>(_ value: T) { encodeBody = value.encode }
    func encode(to encoder: Encoder) throws { try encodeBody(encoder) }
}
