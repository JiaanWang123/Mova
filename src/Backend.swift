import Foundation

struct Backend: Decodable {
    let app: String
    let library: String
    let identifier: String
    let executable: String
    static func load() throws -> Backend {
        let config = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Mova/backend.json")
        return try JSONDecoder().decode(Backend.self, from: Data(contentsOf: config))
    }
    var documents: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Containers/\(identifier)/Data/Documents")
    }
}
