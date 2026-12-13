import Foundation
import PeachEngine

// A stub, so the tests in this commit build and fail: no server, no stand-in,
// a plain request and a default session. The next commit fills it in.
enum FlagServer {
    static let production = URL(string: "about:blank")!
    static var endpoint: URL? { nil }
    static func version(short: String, build: String) -> String { "" }
    static var sessionConfiguration: URLSessionConfiguration { .default }
    static func urlRequest(_ request: FlagRequest, to url: URL) -> URLRequest { URLRequest(url: url) }
    static func standIn(_ name: String?) -> FlagTransport { { _ in nil } }
}
