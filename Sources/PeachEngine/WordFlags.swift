import Foundation
import Observation

// A stub, so the tests in this commit build and fail: the types the web's
// flag rules need, with none of the rules. The next commit fills it in.

public enum FlagReason: String, CaseIterable, Codable, Sendable {
    case notAWord = "not-a-word"
    case offensive
    case definition
    case shouldCount = "should-count"
    case rarer
    case moreCommon = "more-common"
}

public enum FlagCard: Sendable {
    case peach, definition, noDefinition
}

public struct FlagGroup: Equatable, Sendable {
    public enum Kind: Sendable { case takeItOut, fixItsCard, itsGrade }
    public let kind: Kind
    public let reasons: [FlagReason]
}

public func flagGroups(card: FlagCard, grade: Rung?, flagged: Set<FlagReason>) -> [FlagGroup] { [] }

public func flagDay(storageDay: Int) -> String { "" }

public let flagFirstDay = ""

func isWellShaped(_ f: DeviceFlag, version: String) -> Bool { false }

public protocol FlagStorage: AnyObject {
    func data(forKey key: String) -> Data?
    func set(_ value: Any?, forKey key: String)
}

extension UserDefaults: FlagStorage {}

public struct FlagRequest: Sendable {
    public enum Method: String, Sendable { case post = "POST", delete = "DELETE" }
    public let method: Method
    public let body: Data
}

public typealias FlagTransport = @Sendable (FlagRequest) async -> Int?

public struct DeviceFlag: Codable, Equatable, Identifiable, Sendable {
    public enum State: String, Codable, Sendable { case waiting, sent }
    public let id: String
    public let word: String
    public let reason: FlagReason
    public let day: String
    public let madeAt: Date
    public internal(set) var state: State
    public internal(set) var tried: Bool
    public internal(set) var triedAt: Date?
    public internal(set) var sentAt: Date?
}

public enum FlagResult: Sendable { case made, already, full }

public enum FlagSendReason: Sendable { case made, launch, online, active }

@MainActor
@Observable
public final class FlagStore {
    public static let key = "wordFlags"
    public static let maxWaiting = 50
    public static let keepDays = 60
    public static let maxPerRequest = 20
    public static let maxBodyBytes = 4096

    public init(
        storage: FlagStorage,
        transport: @escaping FlagTransport,
        now: @escaping @MainActor () -> Date,
        newId: @escaping @MainActor () -> String,
        version: String,
        online: @escaping @MainActor () -> Bool
    ) {}

    public var list: [DeviceFlag] { [] }
    public var isFull: Bool { false }
    public func flag(word: String, reason: FlagReason, day: String) async -> FlagResult { .full }
    public func takeBack(_ id: String) async {}
    public func send(_ why: FlagSendReason) async {}
}
