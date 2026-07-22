import Foundation
import Network
import SwiftData

struct MnemeSyncClient {
    static let host = NWEndpoint.Host("100.65.115.59")
    static let port = NWEndpoint.Port(rawValue: 19_487)!

    private let transport: MnemeDirectTransport

    init(transport: MnemeDirectTransport = MnemeDirectTransport()) {
        self.transport = transport
    }

    func synchronize(_ archive: MnemeArchive) async throws -> MnemeArchive {
        let body = try archive.encoded()
        let response = try await transport.post(body: body)
        guard response.statusCode == 200 else {
            let message = (try? JSONDecoder().decode(ServerError.self, from: response.body).error)
            throw MnemeSyncError.server(statusCode: response.statusCode, message: message)
        }

        do {
            return try MnemeArchive.decoded(from: response.body)
        } catch {
            throw MnemeSyncError.invalidArchive
        }
    }
}

private struct ServerError: Decodable {
    let error: String
}

struct MnemeDirectResponse {
    let statusCode: Int
    let body: Data
}

final class MnemeDirectTransport: @unchecked Sendable {
    private let host: NWEndpoint.Host
    private let port: NWEndpoint.Port

    init(host: NWEndpoint.Host = MnemeSyncClient.host, port: NWEndpoint.Port = MnemeSyncClient.port) {
        self.host = host
        self.port = port
    }

    func post(body: Data) async throws -> MnemeDirectResponse {
        let request = MnemeDirectRequest(host: host, port: port, body: body)
        return try await withTaskCancellationHandler {
            try await request.run()
        } onCancel: {
            request.cancel()
        }
    }
}

private final class MnemeDirectRequest: @unchecked Sendable {
    private static let maximumResponseBytes = 16 * 1_024 * 1_024

    private let queue = DispatchQueue(label: "com.jason.Mneme.sync")
    private let connection: NWConnection
    private let requestData: Data
    private var responseData = Data()
    private var continuation: CheckedContinuation<MnemeDirectResponse, Error>?

    init(host: NWEndpoint.Host, port: NWEndpoint.Port, body: Data) {
        connection = NWConnection(host: host, port: port, using: .tcp)
        var request = Data(
            "POST /v1/sync HTTP/1.0\r\nHost: \(host)\r\nContent-Type: application/json\r\nAccept: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n".utf8
        )
        request.append(body)
        requestData = request
    }

    func run() async throws -> MnemeDirectResponse {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                self.continuation = continuation
                self.start()
            }
        }
    }

    func cancel() {
        queue.async {
            self.finish(.failure(CancellationError()))
        }
    }

    private func start() {
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else {
                return
            }
            switch state {
            case .ready:
                self.sendRequest()
            case let .failed(error):
                self.finish(.failure(MnemeSyncError.network(error)))
            case .cancelled:
                self.finish(.failure(CancellationError()))
            case .setup, .preparing, .waiting:
                break
            @unknown default:
                self.finish(.failure(MnemeSyncError.invalidResponse))
            }
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 30) { [weak self] in
            self?.finish(.failure(MnemeSyncError.timeout))
        }
    }

    private func sendRequest() {
        connection.send(content: requestData, completion: .contentProcessed { [weak self] error in
            guard let self else {
                return
            }
            if let error {
                self.finish(.failure(MnemeSyncError.network(error)))
            } else {
                self.receiveResponse()
            }
        })
    }

    private func receiveResponse() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self else {
                return
            }
            if let data {
                self.responseData.append(data)
            }
            guard self.responseData.count <= Self.maximumResponseBytes else {
                self.finish(.failure(MnemeSyncError.responseTooLarge))
                return
            }
            if let error {
                self.finish(.failure(MnemeSyncError.network(error)))
            } else if isComplete {
                self.finish(Result { try self.parseResponse() })
            } else {
                self.receiveResponse()
            }
        }
    }

    private func parseResponse() throws -> MnemeDirectResponse {
        let separator = Data("\r\n\r\n".utf8)
        guard let headerRange = responseData.range(of: separator),
              let header = String(data: responseData[..<headerRange.lowerBound], encoding: .utf8),
              let statusLine = header.components(separatedBy: "\r\n").first else {
            throw MnemeSyncError.invalidResponse
        }
        let statusParts = statusLine.split(separator: " ", maxSplits: 2)
        guard statusParts.count >= 2, let statusCode = Int(statusParts[1]) else {
            throw MnemeSyncError.invalidResponse
        }
        return MnemeDirectResponse(
            statusCode: statusCode,
            body: Data(responseData[headerRange.upperBound...])
        )
    }

    private func finish(_ result: Result<MnemeDirectResponse, Error>) {
        guard let continuation else {
            return
        }
        self.continuation = nil
        connection.stateUpdateHandler = nil
        connection.cancel()
        continuation.resume(with: result)
    }
}

enum MnemeSyncError: LocalizedError {
    case network(Error)
    case timeout
    case invalidResponse
    case responseTooLarge
    case invalidArchive
    case server(statusCode: Int, message: String?)

    var errorDescription: String? {
        switch self {
        case let .network(error):
            return "无法连接同步服务器：\(error.localizedDescription) 请确认设备已连接 Tailscale 后重试。"
        case .timeout:
            return "同步服务器响应超时，请确认设备已连接 Tailscale 后重试。"
        case .invalidResponse:
            return "同步服务器返回了无法识别的响应，请重试。"
        case .responseTooLarge:
            return "同步服务器返回的资料库超过 16 MB，未修改本机数据。"
        case .invalidArchive:
            return "同步服务器返回的资料库无效，未修改本机数据。"
        case let .server(statusCode, message):
            if let message, !message.isEmpty {
                return "同步服务器拒绝了请求（\(statusCode)）：\(message)"
            }
            return "同步服务器暂时无法处理请求（\(statusCode)），请重试。"
        }
    }
}

@MainActor
enum MnemeSyncService {
    static func synchronize(
        decks: [Deck],
        cards: [MemoryCard],
        tombstones: [SyncTombstone],
        in context: ModelContext,
        client: MnemeSyncClient = MnemeSyncClient()
    ) async throws -> MnemeImportResult {
        let localArchive = try MnemeArchiveService.makeArchive(
            decks: decks,
            cards: cards,
            tombstones: tombstones
        )
        let mergedArchive = try await client.synchronize(localArchive)
        return try MnemeArchiveService.apply(mergedArchive, mode: .merge, to: context)
    }
}
