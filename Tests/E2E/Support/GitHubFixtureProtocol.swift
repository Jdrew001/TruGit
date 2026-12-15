#if TRUGIT_E2E
import Foundation

/// Compiled only into the E2E app. Unknown requests fail locally.
final class GitHubFixtureProtocol: URLProtocol {
    private let lock = NSLock()
    private var pending: DispatchWorkItem?

    static func api() -> GitHubAPI {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [GitHubFixtureProtocol.self]
        return GitHubAPI(token: "fixture", session: URLSession(configuration: configuration))
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            guard let url = request.url, url.host == "api.github.com",
                  let fixture = ProcessInfo.processInfo.environment["TRUGIT_PULL_FIXTURE"] else {
                throw URLError(.unsupportedURL)
            }
            let data = try Data(contentsOf: URL(fileURLWithPath: fixture))
            guard let responses = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let pull = responses["pull"], let files = responses["files"] else { throw URLError(.cannotParseResponse) }
            let route = url.path
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let page = query.first { $0.name == "page" }?.value ?? "1"
            let state = query.first { $0.name == "state" }?.value ?? ""
            let pageKey = [route, state, page].joined(separator: "|")
            let pages = responses["pages"] as? [String: [String: Any]]
            let searchKey = query.first { $0.name == "q" }?.value.map { pageKey + "|" + $0 }
            var status = 200
            var headers: [String: String] = [:]
            var delayMilliseconds = 0
            let payload: Any
            if route == "/graphql", request.httpMethod == "POST" {
                let fields = try JSONSerialization.jsonObject(with: bodyData()) as? [String: Any]
                let document = fields?["query"] as? String ?? ""
                if document.hasPrefix("query TruGitPullMonitor") {
                    let variables = fields?["variables"] as? [String: String]
                    guard let owner = variables?["owner"], let repo = variables?["repo"] else {
                        throw URLError(.badURL)
                    }
                    let cursor = variables?["assignmentsAfter"] ?? variables?["reviewsAfter"] ?? "1"
                    let response = pages?["/graphql/monitor|\(owner)/\(repo)|\(cursor)"]
                    if response?["markStarted"] as? Bool == true {
                        try Data().write(to: URL(fileURLWithPath: fixture).appendingPathExtension("request-started"), options: .atomic)
                    }
                    status = response?["status"] as? Int ?? 200
                    headers = response?["headers"] as? [String: String] ?? [:]
                    delayMilliseconds = response?["delayMilliseconds"] as? Int ?? 0
                    let empty: [String: Any] = ["issueCount": 0, "nodes": []]
                    payload = response?["body"] ?? ["data": [
                        "repository": ["pullRequests": ["totalCount": 0]], "assignments": empty, "reviews": empty
                    ]]
                } else if let number = document.firstMatch(of: /pullRequest\(number: ([0-9]+)\)/)?.1,
                   document.hasPrefix("query TruGitPullActions") {
                    if let response = pages?["/graphql/actions||\(number)"], let body = response["body"] {
                        status = response["status"] as? Int ?? 200
                        delayMilliseconds = response["delayMilliseconds"] as? Int ?? 0
                        payload = body
                    } else {
                        let variables = fields?["variables"] as? [String: String]
                        let path = "/repos/\(variables?["owner"] ?? "")/\(variables?["repo"] ?? "")/pulls/\(number)||1"
                        let current = (pages?[path]?["body"] ?? pull) as? [String: Any]
                        let author = (current?["user"] as? [String: String])?["login"]
                        let login = ProcessInfo.processInfo.environment["TRUGIT_FIXTURE_LOGIN"]
                        payload = ["data": ["repository": [
                            "viewerPermission": "WRITE", "mergeCommitAllowed": true,
                            "squashMergeAllowed": true, "rebaseMergeAllowed": true,
                            "pullRequest": ["viewerCanClose": current?["state"] as? String == "open",
                                            "viewerDidAuthor": author == login, "mergeStateStatus": "CLEAN"]
                        ]]]
                    }
                } else if let response = pages?[pageKey], let body = response["body"] {
                    status = response["status"] as? Int ?? 200
                    payload = body
                } else {
                    payload = try emptyPersonalReviews(fields)
                }
            } else if let method = request.httpMethod, method == "POST" || method == "PATCH" || method == "PUT" {
                guard let ledger = ProcessInfo.processInfo.environment["TRUGIT_REQUEST_LOG"],
                      let writes = responses["writes"] as? [String: Any], let result = writes[route] else {
                    throw URLError(.unsupportedURL)
                }
                let fields = try JSONSerialization.jsonObject(with: try bodyData())
                let receipt: [String: Any] = ["method": method, "path": route, "fields": fields]
                try JSONSerialization.data(withJSONObject: receipt).write(to: URL(fileURLWithPath: ledger), options: .atomic)
                status = (responses["writeStatus"] as? [String: Int])?[route] ?? 200
                let merged = method == "PUT" && route.hasSuffix("/merge") && status == 200
                    && (result as? [String: Any])?["merged"] as? Bool == true
                if (method == "PATCH" && status == 200) || merged {
                    var updated = responses
                    if merged, var closed = pull as? [String: Any] {
                        closed["state"] = "closed"
                        closed["merged_at"] = "2026-12-14T12:00:00Z"
                        updated["pull"] = closed
                    } else {
                        updated["pull"] = result
                    }
                    try JSONSerialization.data(withJSONObject: updated)
                        .write(to: URL(fileURLWithPath: fixture), options: .atomic)
                }
                payload = result
            } else if let response = searchKey.flatMap({ pages?[$0] }) ?? pages?[pageKey], let body = response["body"] {
                status = response["status"] as? Int ?? 200
                headers = response["headers"] as? [String: String] ?? [:]
                delayMilliseconds = response["delayMilliseconds"] as? Int ?? 0
                payload = body
                if response["markStarted"] as? Bool == true {
                    let marker = URL(fileURLWithPath: fixture).appendingPathExtension("request-started")
                    try Data().write(to: marker, options: .atomic)
                }
            } else if let routes = responses["routes"] as? [String: Any], let result = routes[route] {
                payload = result
            } else {
                switch route {
                case "/repos/example/review/pulls":
                    let pullState = (pull as? [String: Any])?["state"] as? String
                    payload = state == pullState ? [pull] : []
                case "/repos/example/review/pulls/42": payload = pull
                case "/repos/example/review/pulls/42/files": payload = files
                default: throw URLError(.resourceUnavailable)
                }
            }
            let body = try JSONSerialization.data(withJSONObject: payload)
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers)!
            if delayMilliseconds > 0 {
                let item = DispatchWorkItem { [weak self] in self?.deliver(body, response: response) }
                lock.withLock { pending = item }
                DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(delayMilliseconds), execute: item)
            } else {
                deliver(body, response: response)
            }
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    private func emptyPersonalReviews(_ fields: [String: Any]?) throws -> [String: Any] {
        guard let query = fields?["query"] as? String, query.hasPrefix("query TruGitPersonalReviews"),
              let variables = fields?["variables"] as? [String: String],
              variables["owner"]?.isEmpty == false, variables["repo"]?.isEmpty == false, variables["login"]?.isEmpty == false
        else { throw URLError(.unsupportedURL) }

        var pulls: [String: Any] = [:]
        let empty: [String: Any] = ["nodes": []]
        for match in query.matches(of: /pr([0-9]+): pullRequest/) {
            pulls["pr" + String(match.1)] = ["submitted": empty, "decision": empty, "viewerLatestReviewRequest": NSNull()]
        }
        return ["data": ["repository": pulls]]
    }

    private func bodyData() throws -> Data {
        if let data = request.httpBody { return data }
        guard let stream = request.httpBodyStream else { throw URLError(.zeroByteResource) }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var bytes = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = stream.read(&bytes, maxLength: bytes.count)
            if count < 0 { throw stream.streamError ?? URLError(.cannotDecodeRawData) }
            if count == 0 { return data }
            data.append(contentsOf: bytes.prefix(count))
        }
    }

    private func deliver(_ body: Data, response: HTTPURLResponse) {
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {
        lock.withLock {
            pending?.cancel()
            pending = nil
        }
    }

}
#endif
