import Foundation
import SwiftData

struct CardBatchImport: Decodable, Sendable {
    static let currentFormatVersion = 1

    let formatVersion: Int
    let cards: [CardRecord]

    static func decoded(from data: Data) throws -> CardBatchImport {
        let batch: CardBatchImport
        do {
            batch = try JSONDecoder().decode(CardBatchImport.self, from: data)
        } catch {
            throw CardBatchImportError.invalidFile
        }
        try batch.validate()
        return batch
    }

    func validate() throws {
        guard formatVersion == Self.currentFormatVersion else {
            throw CardBatchImportError.unsupportedVersion(formatVersion)
        }
        guard !cards.isEmpty else {
            throw CardBatchImportError.emptyBatch
        }

        for (index, card) in cards.enumerated() {
            guard !card.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw CardBatchImportError.emptyQuestion(index + 1)
            }
            guard !card.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw CardBatchImportError.emptyAnswer(index + 1)
            }
        }
    }
}

extension CardBatchImport {
    struct CardRecord: Decodable, Identifiable, Sendable {
        let id = UUID()
        let question: String
        let answer: String

        private enum CodingKeys: String, CodingKey {
            case question
            case answer
        }
    }
}

enum CardBatchImportError: LocalizedError, Equatable {
    case invalidFile
    case unsupportedVersion(Int)
    case emptyBatch
    case emptyQuestion(Int)
    case emptyAnswer(Int)

    var errorDescription: String? {
        switch self {
        case .invalidFile:
            return "所选文件不是有效的 Mneme 问答 JSON。"
        case let .unsupportedVersion(version):
            return "这个文件使用不受支持的问答格式版本（\(version)）。"
        case .emptyBatch:
            return "文件中没有可导入的卡片。"
        case let .emptyQuestion(position):
            return "第 \(position) 张卡片的问题为空。"
        case let .emptyAnswer(position):
            return "第 \(position) 张卡片的答案为空。"
        }
    }
}

@MainActor
enum CardBatchImportService {
    static func apply(
        _ batch: CardBatchImport,
        to deck: Deck,
        in context: ModelContext,
        now: Date = .now
    ) throws -> Int {
        try batch.validate()

        for record in batch.cards {
            context.insert(
                MemoryCard(
                    question: record.question,
                    answer: record.answer,
                    deck: deck,
                    now: now
                )
            )
        }

        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }

        return batch.cards.count
    }
}
