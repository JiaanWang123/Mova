import Foundation

@main
struct DesktopTest {
    static func main() async throws {
        let liveTest = CommandLine.arguments.contains("--switch")
        let role = ["Content":["Choices":[["Provider":"com.apple.wallpaper.choice.aerials"]]]]
        let section = ["Desktop":role,"Idle":role]
        let fixtureRoot: WallpaperStore.Map = ["Displays":[:],"Spaces":[:],"AllSpacesAndDisplays":section,"SystemDefault":section]
        let apple = try liveTest ? Data(contentsOf:base.appendingPathComponent("backups/Index.plist"))
            : PropertyListSerialization.data(fromPropertyList:fixtureRoot,format:.binary,options:0)
        let source = try WallpaperStore.read(apple)
        guard let result = try WallpaperStore.replacement(apple) else { throw Problem("Expected non-Mova fixture") }
        let changed = try WallpaperStore.read(result)
        for key in ["AllSpacesAndDisplays","SystemDefault"] {
            let before = source[key] as! WallpaperStore.Map
            let after = changed[key] as! WallpaperStore.Map
            precondition(WallpaperStore.owns(after))
            precondition((after["Idle"] as! NSDictionary).isEqual(before["Idle"]))
        }
        let second = try WallpaperStore.replacement(result)
        precondition(second == nil)
        var split = source
        split["Displays"] = ["test":true]
        let data = try PropertyListSerialization.data(fromPropertyList:split,format:.binary,options:0)
        do { _ = try WallpaperStore.replacement(data); fatalError("Split layout overwritten") }
        catch is Problem {}
        print("PASS preservation, idempotency, split layout protection")
        guard liveTest, WallpaperStore.selected,
              let saved = Selection.load(docs) else { return }
        let original = try Data(contentsOf:WallpaperStore.index)
        let library = await MainActor.run { Library() }
        let movie = Movie(URL(fileURLWithPath:saved.file),name:saved.title)
        var fixture = try WallpaperStore.read(original)
        for key in ["AllSpacesAndDisplays","SystemDefault"] {
            var section = fixture[key] as! WallpaperStore.Map
            section["Desktop"] = (source[key] as! WallpaperStore.Map)["Desktop"]
            fixture[key] = section
        }
        let temp = try PropertyListSerialization.data(fromPropertyList:fixture,format:.binary,options:0)
        try original.write(to:base.appendingPathComponent("backups/before-switch-test.plist"),options:.atomic)
        guard try Data(contentsOf:WallpaperStore.index) == original else { throw Problem("Concurrent change") }
        try temp.write(to:WallpaperStore.index,options:.atomic)
        try WallpaperStore.reloadAgent()
        try await Task.sleep(nanoseconds:5_000_000_000)
        let cleared = await MainActor.run { library.current == nil }
        print("Apple desktop",!WallpaperStore.selected,"observer cleared",cleared)
        guard Selection.load(docs)?.token == saved.token, !WallpaperStore.selected,
              let all = try WallpaperStore.read(Data(contentsOf:WallpaperStore.index))["AllSpacesAndDisplays"] as? WallpaperStore.Map,
              let desktop = all["Desktop"] as? WallpaperStore.Map, let content = desktop["Content"] as? WallpaperStore.Map,
              let choices = content["Choices"] as? [WallpaperStore.Map],
              choices.first?["Provider"] as? String == "com.apple.wallpaper.choice.aerials"
              else { throw Problem("Desktop changed, skipping restore") }
        try await Media.commit(movie,saved)
        try await Task.sleep(nanoseconds:2_000_000_000)
        let restored = await MainActor.run { library.current?.file == movie.id }
        print("Mova desktop",WallpaperStore.selected,"observer restored",restored)
        precondition(cleared && restored && WallpaperStore.selected)
    }
}
