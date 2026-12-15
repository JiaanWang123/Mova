import Foundation

@main
struct NativeTest {
    static func main() async throws {
        guard CommandLine.arguments.contains("--switch"), let old = Selection.load(docs) else {
            throw Problem("Run with --switch on the installed system")
        }
        let original = Movie(URL(fileURLWithPath:old.file),name:old.title)
        let all = await MainActor.run { Library().items }
        let ack = docs.appendingPathComponent("active")
        let context = try String(contentsOf:ack,encoding:.utf8).split(separator:" ").prefix(2)
        func apply(_ movie: Movie, _ settings:Selection) async throws {
            _ = try await Media.inspect(movie)
            try await Media.commit(movie,settings)
            let text = try String(contentsOf:ack,encoding:.utf8)
            print(movie.name,text)
            let values = text.split(separator:" ")
            guard values.prefix(2) == context, let selected = Selection.load(docs),
                  selected.file == movie.id, let rate = Float(values.last ?? ""),
                  rate == (settings.policy == .paused ? 0 : settings.speed) else { throw Problem("Unexpected playback") }
            try await Task.sleep(nanoseconds:1_000_000_000)
        }
        do {
            var settings = old
            settings.policy = .continuous
            settings.speed = 0.75
            settings.zoom = 1.15
            guard let first = all.first(where:{$0.id != original.id}),
                  let second = all.last(where:{$0.id != original.id}) else { throw Problem("Need two videos") }
            try await apply(first,settings)
            settings.policy = .paused
            try await apply(first,settings)
            try await apply(second,settings)
            settings.policy = .continuous
            try await apply(second,settings)
            try await apply(original,old)
        } catch {
            try await Media.commit(original,old)
            throw error
        }
    }
}
