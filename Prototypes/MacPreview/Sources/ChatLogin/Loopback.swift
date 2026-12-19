import Darwin
import Foundation

/// A new socket per sign-in. Bound to the numerical IPv4 loopback address before
/// launching the browser, never the LAN. It has no endpoints for agent commands.
final class Loopback: Sendable {
    let port:UInt16
    private let socketFD:Int32

    init() throws {
        let fd = Darwin.socket(AF_INET,SOCK_STREAM,0)
        guard fd >= 0 else { throw LoginProblem.setup }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.stride)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_port = 0
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let ok = withUnsafeMutablePointer(to:&address) {
            $0.withMemoryRebound(to:sockaddr.self,capacity:1) { ptr in
                Darwin.bind(fd,ptr,size) == 0 && Darwin.listen(fd,6) == 0 && getsockname(fd,ptr,&size) == 0
            }
        }
        guard ok, address.sin_addr.s_addr == inet_addr("127.0.0.1"), address.sin_port != 0,
              Self.makeNonblocking(fd) else { Darwin.close(fd); throw LoginProblem.setup }
        socketFD = fd
        port = UInt16(bigEndian:address.sin_port)
    }

    deinit { Darwin.close(socketFD) }

    private static func makeNonblocking(_ fd:Int32) -> Bool {
        var yes:Int32 = 1
        return fcntl(fd,F_SETFD,FD_CLOEXEC) != -1 && fcntl(fd,F_SETFL,O_NONBLOCK) != -1 &&
            setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&yes,socklen_t(MemoryLayout.size(ofValue:yes))) == 0
    }

    static func target(_ raw:Data, port:UInt16) throws -> String {
        guard raw.count <= 16384, raw.allSatisfy({$0 == 10 || $0 == 13 || (32...126).contains($0)}),
              let text = String(data:raw,encoding:.ascii), text.hasSuffix("\r\n\r\n") else { throw LoginProblem.callback }
        // CRLF is a single Swift Character. Remove the delimiter in bytes.
        let lines = String(decoding:raw.dropLast(4),as:UTF8.self).components(separatedBy:"\r\n")
        let head = (lines.first ?? "").components(separatedBy:" ")
        guard head.count == 3, head[0] == "GET", head[2] == "HTTP/1.1", lines.count <= 80 else { throw LoginProblem.callback }
        var host:String?
        for line in lines.dropFirst() {
            guard let separator = line.firstIndex(of:":"), !line.prefix(1).contains(" "),
                  !line.contains("\r"), !line.contains("\n") else { throw LoginProblem.callback }
            let name = line[..<separator].lowercased()
            let value = line[line.index(after:separator)...].trimmingCharacters(in:.whitespaces)
            guard name == name.trimmingCharacters(in:.whitespaces), name != "transfer-encoding",
                  name != "content-length" || value == "0" else { throw LoginProblem.callback }
            if name == "host" {
                guard host == nil else { throw LoginProblem.callback }
                host = value
            }
        }
        guard host == "127.0.0.1:\(port)" else { throw LoginProblem.callback }
        return head[1]
    }

    func wait(for authorization:Authorization, limit:Duration = .seconds(600)) async throws -> Authorization.Return {
        guard authorization.port == port else { throw LoginProblem.setup }
        let until = ContinuousClock.now.advanced(by:limit)
        while ContinuousClock.now < until {
            try Task.checkCancellation()
            var peer = sockaddr_in()
            var size = socklen_t(MemoryLayout<sockaddr_in>.size)
            let fd = withUnsafeMutablePointer(to:&peer) {
                $0.withMemoryRebound(to:sockaddr.self,capacity:1) { Darwin.accept(socketFD,$0,&size) }
            }
            guard fd >= 0 else {
                if errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR { throw LoginProblem.callback }
                try await Task.sleep(for:.milliseconds(65))
                continue
            }
            defer { Darwin.close(fd) }
            guard peer.sin_family == AF_INET, peer.sin_addr.s_addr == inet_addr("127.0.0.1"),
                  Self.makeNonblocking(fd) else { continue }
            do {
                let raw = try await Self.read(fd,until:min(until,ContinuousClock.now.advanced(by:.seconds(2))))
                let target = try Self.target(raw,port:port)
                let result = try authorization.callback(target)
                try Task.checkCancellation()
                Self.reply(fd,accepted:true)
                return result
            } catch LoginProblem.denied {
                Self.reply(fd,accepted:false)
                throw LoginProblem.denied
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // Ignore other local requests, including browser preconnects and favicons.
                Self.reply(fd,accepted:false)
            }
        }
        throw LoginProblem.timeout
    }

    private static func read(_ fd:Int32,until:ContinuousClock.Instant) async throws -> Data {
        var result = Data()
        var buf = [UInt8](repeating:0,count:2048)
        while result.count < 16384, ContinuousClock.now < until {
            try Task.checkCancellation()
            let count = Darwin.recv(fd,&buf,buf.count,0)
            if count > 0 {
                result.append(contentsOf:buf.prefix(count))
                if result.range(of:Data("\r\n\r\n".utf8)) != nil { return result }
            } else if count < 0 && (errno == EWOULDBLOCK || errno == EAGAIN || errno == EINTR) {
                try await Task.sleep(for:.milliseconds(20))
            } else { break }
        }
        throw LoginProblem.callback
    }

    private static func reply(_ fd:Int32,accepted:Bool) {
        let status = accepted ? "200 OK" : "400 Bad Request"
        let message = accepted ? "Return to AgentHub to check your sign-in. You can close this tab." : "This request was not accepted. Return to AgentHub."
        let response = "HTTP/1.1 \(status)\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: \(message.utf8.count)\r\nCache-Control: no-store\r\nContent-Security-Policy: default-src 'none'; frame-ancestors 'none'\r\nReferrer-Policy: no-referrer\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n\r\n\(message)"
        _ = response.utf8CString.withUnsafeBytes { Darwin.send(fd,$0.baseAddress,$0.count-1,0) }
    }
}
