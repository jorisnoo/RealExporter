import Foundation
import UniformTypeIdentifiers
import ZIPFoundation

enum DataLoaderError: LocalizedError {
    case invalidPath
    case missingUserJson
    case missingPostsJson
    case missingMemoriesJson
    case missingPhotosFolder
    case parsingError(String)
    case noDataFolderFound

    var errorDescription: String? {
        switch self {
        case .invalidPath:
            return "The selected path is not valid."
        case .missingUserJson:
            return "Missing user.json file."
        case .missingPostsJson:
            return "Missing posts.json file."
        case .missingMemoriesJson:
            return "Missing memories.json file."
        case .missingPhotosFolder:
            return "Missing Photos folder."
        case .parsingError(let message):
            return "Failed to parse data: \(message)"
        case .noDataFolderFound:
            return "Could not find BeReal data folder."
        }
    }
}

enum DataLoader {
    private static let fileManager = FileManager.default

    /// Parent of every extracted ZIP, so leftovers can be removed in one go.
    static let extractionRoot = FileManager.default.temporaryDirectory
        .appendingPathComponent("RealExporter-Extracted", isDirectory: true)

    /// Deletes extracted archives, e.g. on launch after a crash and on quit.
    static func removeExtractedArchives() {
        try? fileManager.removeItem(at: extractionRoot)
    }

    /// BeReal writes dates with fractional seconds (`2024-01-15T12:00:00.123Z`),
    /// which `.iso8601` rejects on older systems, so both forms are parsed here.
    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            for includingFractionalSeconds in [true, false] {
                let style = Date.ISO8601FormatStyle(includingFractionalSeconds: includingFractionalSeconds)
                if let date = try? style.parse(string) { return date }
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date: \(string)")
        }
        return decoder
    }

    static func loadFromURL(_ url: URL) async throws -> BeRealExport {
        let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false

        if isDirectory {
            return try await loadFromFolder(url)
        } else if url.pathExtension.lowercased() == "zip" {
            return try await loadFromZip(url)
        } else {
            throw DataLoaderError.invalidPath
        }
    }

    static func loadFromFolder(_ folderURL: URL) async throws -> BeRealExport {
        let dataFolderURL = try findDataFolder(in: folderURL)
        return try await parseDataFolder(dataFolderURL, temporaryDirectory: nil)
    }

    static func loadFromZip(_ zipURL: URL) async throws -> BeRealExport {
        let tempDirectory = extractionRoot.appendingPathComponent(UUID().uuidString)
        try fileManager.createDirectory(at: tempDirectory, withIntermediateDirectories: true)

        do {
            try await extractZip(zipURL, to: tempDirectory)
            let dataFolderURL = try findDataFolder(in: tempDirectory)
            return try await parseDataFolder(dataFolderURL, temporaryDirectory: tempDirectory)
        } catch {
            try? fileManager.removeItem(at: tempDirectory)
            throw error
        }
    }

    private static func findDataFolder(in directory: URL) throws -> URL {
        let contents = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )

        for item in contents {
            let isDirectory = (try? item.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            if isDirectory {
                let userJsonPath = item.appendingPathComponent("user.json")
                if fileManager.fileExists(atPath: userJsonPath.path) {
                    return item
                }

                if let nestedResult = try? findDataFolder(in: item) {
                    return nestedResult
                }
            }
        }

        let userJsonPath = directory.appendingPathComponent("user.json")
        if fileManager.fileExists(atPath: userJsonPath.path) {
            return directory
        }

        throw DataLoaderError.noDataFolderFound
    }

    private static func parseDataFolder(_ folderURL: URL, temporaryDirectory: URL?) async throws -> BeRealExport {
        let userURL = folderURL.appendingPathComponent("user.json")
        let postsURL = folderURL.appendingPathComponent("posts.json")
        let memoriesURL = folderURL.appendingPathComponent("memories.json")
        let photosURL = folderURL.appendingPathComponent("Photos")

        guard fileManager.fileExists(atPath: userURL.path) else {
            throw DataLoaderError.missingUserJson
        }
        guard fileManager.fileExists(atPath: postsURL.path) else {
            throw DataLoaderError.missingPostsJson
        }
        guard fileManager.fileExists(atPath: memoriesURL.path) else {
            throw DataLoaderError.missingMemoriesJson
        }
        guard fileManager.fileExists(atPath: photosURL.path) else {
            throw DataLoaderError.missingPhotosFolder
        }

        let decoder = makeDecoder()

        let user: User
        do {
            let userData = try Data(contentsOf: userURL)
            user = try decoder.decode(User.self, from: userData)
        } catch {
            throw DataLoaderError.parsingError("user.json - \(error.localizedDescription)")
        }

        let posts: [Post]
        do {
            let postsData = try Data(contentsOf: postsURL)
            posts = try decoder.decode([Post].self, from: postsData)
        } catch {
            throw DataLoaderError.parsingError("posts.json - \(error.localizedDescription)")
        }

        let memories: [Memory]
        do {
            let memoriesData = try Data(contentsOf: memoriesURL)
            memories = try decoder.decode([Memory].self, from: memoriesData)
        } catch {
            throw DataLoaderError.parsingError("memories.json - \(error.localizedDescription)")
        }

        let conversationImages = loadConversationImages(from: folderURL)
        let comments = loadComments(from: folderURL, decoder: decoder)

        return BeRealExport(
            user: user,
            posts: posts,
            memories: memories,
            conversationImages: conversationImages,
            comments: comments,
            baseURL: folderURL,
            temporaryDirectory: temporaryDirectory
        )
    }

    private static func loadComments(from folderURL: URL, decoder: JSONDecoder) -> [Comment] {
        let commentsURL = folderURL.appendingPathComponent("comments.json")

        guard fileManager.fileExists(atPath: commentsURL.path),
              let commentsData = try? Data(contentsOf: commentsURL),
              let comments = try? decoder.decode([Comment].self, from: commentsData) else {
            return []
        }

        return comments
    }

    private static func loadConversationImages(from folderURL: URL) -> [ConversationImage] {
        let conversationsURL = folderURL.appendingPathComponent("conversations")

        guard fileManager.fileExists(atPath: conversationsURL.path) else {
            return []
        }

        var images: [ConversationImage] = []
        let imageExtensions = ["webp", "jpg", "jpeg", "png", "heic"]

        guard let conversationFolders = try? fileManager.contentsOfDirectory(
            at: conversationsURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        let decoder = makeDecoder()

        for conversationFolder in conversationFolders {
            let isDirectory = (try? conversationFolder.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false

            guard isDirectory else { continue }

            let conversationId = conversationFolder.lastPathComponent

            var messageDates: [String: Date] = [:]
            let chatLogURL = conversationFolder.appendingPathComponent("chat_log.json")
            if let chatLogData = try? Data(contentsOf: chatLogURL),
               let chatLog = try? decoder.decode(ChatLog.self, from: chatLogData) {
                for message in chatLog.messages {
                    messageDates[message.id] = message.createdAt
                }
            }

            guard let files = try? fileManager.contentsOfDirectory(
                at: conversationFolder,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }

            for file in files {
                let ext = file.pathExtension.lowercased()
                if imageExtensions.contains(ext) {
                    let filename = file.lastPathComponent
                    let messageId = filename.split(separator: "-").first.map(String.init)
                    let date = messageId.flatMap { messageDates[$0] }

                    let image = ConversationImage(
                        id: "\(conversationId)_\(filename)",
                        url: file,
                        conversationId: conversationId,
                        filename: filename,
                        date: date
                    )
                    images.append(image)
                }
            }
        }

        return images
    }

    /// Runs off the main actor so large archives don't block the UI.
    @concurrent
    private nonisolated static func extractZip(_ zipURL: URL, to destination: URL) async throws {
        do {
            try FileManager().unzipItem(at: zipURL, to: destination)
        } catch {
            throw DataLoaderError.parsingError("Failed to extract ZIP file")
        }
    }
}
