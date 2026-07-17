import Foundation
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let mnemeArchive = UTType(
        exportedAs: "com.jason.mneme.archive",
        conformingTo: .json
    )
}

struct MnemeArchiveDocument: FileDocument, Sendable {
    static let readableContentTypes: [UTType] = [.mnemeArchive]

    let archive: MnemeArchive

    init(archive: MnemeArchive) {
        self.archive = archive
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw MnemeArchiveError.invalidFile
        }
        archive = try MnemeArchive.decoded(from: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try archive.encoded())
    }
}
