import Foundation
import Darwin

/// No saved cookies, credentials, project strings or mutable tags.
enum ModelTransfer {
    static func fetch(_ model:ModelProfile,into vault:ModelVault,confirmed:Bool,resources:MacResources,
                      progress:@escaping ModelProgress = {_ in},
                      testProtocol:URLProtocol.Type? = nil) async throws {
        guard confirmed else { throw ComputeProblem.aborted }
        guard ModelProfile.catalogue.contains(model) || testProtocol != nil else { throw ComputeProblem.integrity }
        if let pause = resources.downloadBlock(model) { throw pause }
        try Task.checkCancellation()
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.httpMaximumConnectionsPerHost = 1
        config.waitsForConnectivity = false
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 24*60*60
        config.networkServiceType = .background
        if let testProtocol { config.protocolClasses = [testProtocol] }
        let delegate = WriterDelegate(model:model,vault:vault,diskReserve:resources.diskReserve,progress:progress)
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .utility
        let session = URLSession(configuration:config,delegate:delegate,delegateQueue:queue)
        defer { session.finishTasksAndInvalidate() }
        let task = session.dataTask(with:ModelDelivery(model).request)
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try await withCheckedThrowingContinuation { (continuation:CheckedContinuation<Void,Error>) in
                delegate.start(task,continuation:continuation)
            }
        } onCancel: {
            delegate.cancel(task)
        }
    }

    /// Finder supplies the only path. The original stays read-only, never a persistent bookmark.
    static func copy(_ model:ModelProfile,source:URL,into vault:ModelVault,confirmed:Bool,resources:MacResources,
                     progress:@escaping ModelProgress = {_ in}) throws {
        guard confirmed else { throw ComputeProblem.aborted }
        guard source.isFileURL, source.host == nil || source.host == "" || source.host == "localhost" else {
            throw ComputeProblem.integrity
        }
        if let pause = resources.downloadBlock(model) { throw pause }
        try Task.checkCancellation()
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let fd = open(source.path,O_RDONLY|O_NONBLOCK|O_CLOEXEC|O_NOFOLLOW)
        guard fd >= 0 else { throw ComputeProblem.integrity }
        _ = fcntl(fd,F_NOCACHE,1)
        let input = FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer { try? input.close() }
        var info = stat()
        guard fstat(fd,&info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_size == Int64(model.size) else { throw ComputeProblem.integrity }
        let writer = try ModelWriter(vault:vault,model:model,diskReserve:resources.diskReserve,progress:progress)
        while true {
            try Task.checkCancellation()
            let finished = try autoreleasepool { () throws -> Bool in
                guard let bytes = try input.read(upToCount:1_048_576), !bytes.isEmpty else { return true }
                try writer.append(bytes)
                return false
            }
            if finished { break }
        }
        try writer.finish()
    }
}

/// URLSession calls the three stream methods on a dedicated serial delegate queue.
/// The lock protects the continuation and the cancellation boundary. The writer is
/// confined to that queue, including failed-transfer cleanup.
private final class WriterDelegate:NSObject,URLSessionDataDelegate,@unchecked Sendable {
    let model:ModelProfile
    let vault:ModelVault
    let diskReserve:UInt64
    let progress:ModelProgress
    private let lock = NSLock()
    private var continuation:CheckedContinuation<Void,Error>?
    private var cancelled = false
    private var writer:ModelWriter?
    private var delivery:ModelDelivery
    private var failure:(any Error)?

    init(model:ModelProfile,vault:ModelVault,diskReserve:UInt64,progress:@escaping ModelProgress) {
        self.model = model
        self.delivery = ModelDelivery(model)
        self.vault = vault
        self.diskReserve = diskReserve
        self.progress = progress
    }

    func start(_ task:URLSessionDataTask,continuation:CheckedContinuation<Void,Error>) {
        lock.lock()
        if cancelled {
            lock.unlock()
            continuation.resume(throwing:CancellationError())
            return
        }
        self.continuation = continuation
        lock.unlock()
        task.resume()
    }

    func cancel(_ task:URLSessionDataTask) {
        lock.withLock { cancelled = true }
        task.cancel()
    }

    func urlSession(_ session:URLSession,task:URLSessionTask,
                    willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,
                    completionHandler:@escaping @Sendable (URLRequest?) -> Void) {
        guard !lock.withLock({cancelled}), failure == nil, writer == nil,
              let next = delivery.follow(response,proposal:request) else {
            failure = ComputeProblem.transport
            completionHandler(nil)
            return
        }
        completionHandler(next)
    }

    func urlSession(_ session:URLSession,task:URLSessionTask,didReceive challenge:URLAuthenticationChallenge,
                    completionHandler:@escaping @Sendable (URLSession.AuthChallengeDisposition,URLCredential?) -> Void) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust &&
            challenge.protectionSpace.host == delivery.expectedHost {
            completionHandler(.performDefaultHandling,nil)
        } else {
            completionHandler(.cancelAuthenticationChallenge,nil)
        }
    }

    func urlSession(_ session:URLSession,dataTask:URLSessionDataTask,didReceive response:URLResponse,
                    completionHandler:@escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
        guard !lock.withLock({cancelled}), failure == nil, writer == nil, delivery.accepts(response) else {
            failure = ComputeProblem.transport
            completionHandler(.cancel)
            return
        }
        do {
            writer = try ModelWriter(vault:vault,model:model,diskReserve:diskReserve,progress:progress)
            completionHandler(.allow)
        } catch {
            failure = error is MacResources.Pause ? error : (error as? ComputeProblem ?? .storage)
            completionHandler(.cancel)
        }
    }

    func urlSession(_ session:URLSession,dataTask:URLSessionDataTask,didReceive data:Data) {
        guard !lock.withLock({cancelled}), failure == nil, let writer else { dataTask.cancel(); return }
        do { try writer.append(data) } catch {
            failure = error is MacResources.Pause ? error : (error as? ComputeProblem ?? .storage)
            dataTask.cancel()
        }
    }

    func urlSession(_ session:URLSession,task:URLSessionTask,didCompleteWithError error:Error?) {
        let callback = lock.withLock {
            let value = continuation
            continuation = nil
            return value
        }
        guard let callback else { return }
        do {
            if lock.withLock({cancelled}) { throw CancellationError() }
            if let failure { throw failure }
            guard error == nil, let writer else { throw ComputeProblem.transport }
            try writer.finish { self.lock.withLock { self.cancelled } }
            self.writer = nil
            callback.resume()
        } catch {
            self.writer = nil
            callback.resume(throwing:error)
        }
    }
}
