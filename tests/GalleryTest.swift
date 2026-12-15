import Foundation
@main struct TestGallery {
    static func main() async throws {
        let rows = try JSONSerialization.jsonObject(with:Data(contentsOf:library.appendingPathComponent("library.json"))) as! [String:Any]
        let movies = (rows["wallpapers"] as! [[String:Any]]).map {
            Movie(library.appendingPathComponent($0["file"] as! String),name:$0["title"] as? String,
                  image:library.appendingPathComponent($0["thumbnail"] as! String))
        }
        if CommandLine.arguments.contains("--publish"), !FileManager.default.fileExists(atPath:base.appendingPathComponent("paths.json").path) {
            try await Gallery.publish(movies)
        }
        var g = try Gallery.load(docs)
        let n = g.items.count
        precondition(n >= movies.count && n > 1)
        for movie in movies {
            let row = g.items.first { $0.preset.file == movie.id }!
            var a = stat(), b = stat()
            precondition(stat(movie.id,&a) == 0 && stat(row.video(docs).path,&b) == 0 && a.st_ino == b.st_ino && a.st_dev == b.st_dev)
            precondition(FileManager.default.fileExists(atPath:row.cover(docs).path))
        }
        for row in g.items {
            g.bind(row.preset,to:"mova-live")
            precondition(Set(g.items.map(\.choice)).count == n)
            precondition(g.items.first(where:{$0.choice == "mova-live"})?.id == row.id)
        }
        print("Gallery OK",n)
    }
}
