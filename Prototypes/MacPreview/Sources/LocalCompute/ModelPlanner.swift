import Foundation
import CInference

public let mebibyte:UInt64 = 1 << 20
public let gibibyte:UInt64 = 1 << 30

/// Only public, immutable catalogue entries can be requested by a client.
/// New versions require an app review with updated length, checksum and budgets.
public struct ModelProfile:Identifiable,Hashable,Sendable {
    public let id:String
    public let size:UInt64
    public let sha256:String
    public let minimumGiB:UInt64
    public let budgetMiB:UInt64
    let recommendedGiB:UInt64
    public var name:String { "Qwen3 " + id.uppercased() }
    public var budget:UInt64 { budgetMiB * mebibyte }
    public var downloadSize:String { Self.describe(size) }
    public var memoryLimit:String { Self.describe(budget) }
    public static func describe(_ bytes:UInt64) -> String {
        ByteCountFormatter.string(fromByteCount:Int64(clamping:bytes),countStyle:.file)
    }
    public static let host = "registry.ollama.ai"
    var url:URL { URL(string:"https://" + Self.host + "/v2/library/qwen3/blobs/sha256:" + sha256)! }
    public static let catalogue:[Self] = [
        .init(id:"0.6b",size:522640096,sha256:"7f4030143c1c477224c5434f8272c662a8b042079a0a584f0a27a1684fe2e1fa",
              minimumGiB:8,budgetMiB:1280,recommendedGiB:8),
        .init(id:"1.7b",size:1359279776,sha256:"3d0b790534fe4b79525fc3692950408dca41171676ed7e21db57af5c65ef6ab6",
              minimumGiB:12,budgetMiB:2280,recommendedGiB:16),
        .init(id:"4b",size:2497280480,sha256:"3e4cb14174460404e7a233e531675303b2fbf7749c02f91864fe311ab6344e4f",
              minimumGiB:16,budgetMiB:3840,recommendedGiB:24),
        .init(id:"8b",size:5225374496,sha256:"a3de86cd1c132c822487ededd47a324c50491393e6565cd14bafa40d0b8e686f",
              minimumGiB:32,budgetMiB:7168,recommendedGiB:32),
        .init(id:"14b",size:9276184896,sha256:"a8cc1361f3145dc01f6d77c6c82c9116b9ffe3c97b34716fe20418455876c40e",
              minimumGiB:48,budgetMiB:12288,recommendedGiB:64),
        .init(id:"32b",size:20201240160,sha256:"3291abe70f16ee9682de7bfae08db5373ea9d6497e614aaad63340ad421d6312",
              minimumGiB:96,budgetMiB:25600,recommendedGiB:128),
        .init(id:"235b",size:142154073664,sha256:"791d5d11998e006548d6b58c31756562ea61446ebc7d19686608402a797ecc82",
              minimumGiB:384,budgetMiB:167936,recommendedGiB:384),
    ]
    public static func find(_ id:String) -> Self? { catalogue.first { $0.id == id } }
}

public struct MacResources:Equatable,Sendable {
    public enum Processor:String,Sendable { case apple = "Apple silicon", intel = "Intel" }
    public let physical,available,disk:UInt64
    public let processor:Processor
    public let cores:Int
    public let normalPressure:Bool
    public let lowPower:Bool
    public let hot:Bool
    public var ram:UInt64 { physical / gibibyte }
    public var reserve:UInt64 { min(8*gibibyte, max(768*mebibyte,physical/16)) }
    public var diskReserve:UInt64 { max(4*gibibyte,min(12*gibibyte,physical/4)) }
    public var threads:Int {
        let ceiling = ram <= 8 || processor == .intel ? 2 : ram < 32 ? 3 : 4
        return max(1,min(ceiling,cores/2))
    }

    public static func current(at volume:URL = FileManager.default.homeDirectoryForCurrentUser) -> Self {
        let info = ProcessInfo.processInfo
        // Use real free disk here. Do not assume that purgeable files will be evicted.
        let disk = (try? FileManager.default.attributesOfFileSystem(forPath:volume.path)[.systemFreeSize] as? NSNumber)?.uint64Value ?? 0
        #if arch(arm64)
        let processor = Processor.apple
        #else
        let processor = Processor.intel
        #endif
        return Self(physical:info.physicalMemory,available:ah_headroom(),disk:disk,processor:processor,
                    cores:info.activeProcessorCount,normalPressure:ah_pressure_ok(),
                    lowPower:info.isLowPowerModeEnabled,hot:info.thermalState == .serious || info.thermalState == .critical)
    }

    public func fitsHardware(_ model:ModelProfile) -> Bool {
        ram >= model.minimumGiB && model.budget <= physical / 2
    }

    public func downloadBlock(_ model:ModelProfile) -> Pause? {
        if !fitsHardware(model) { return .hardware }
        if disk < model.size + diskReserve { return .storage }
        return nil
    }

    public func runBlock(_ model:ModelProfile) -> Pause? {
        if !fitsHardware(model) { return .hardware }
        if !normalPressure { return .pressure }
        if hot { return .heat }
        if lowPower { return .energy }
        if available < model.budget + reserve { return .memory }
        return nil
    }

    /// Prefer a smaller everyday model. A workstation can offer the largest fit
    /// when headroom and disk both allow. No implicit switching or downloading.
    public func recommendation(installed:Set<String> = []) -> ModelProfile? {
        let eligible = ModelProfile.catalogue.filter { model in
            guard ram >= model.recommendedGiB, fitsHardware(model),
                  installed.contains(model.id) || downloadBlock(model) == nil else { return false }
            if processor == .intel && model.budget > 4*gibibyte { return false }
            return true
        }
        return eligible.last(where:{ available >= $0.budget + reserve }) ?? eligible.first
    }

    public enum Pause:String,Error,Sendable,CaseIterable {
        case hardware = "This model needs a Mac with more memory. Choose a smaller size."
        case pressure = "Memory pressure is high or unavailable. Try again when the Mac has more room."
        case memory = "There isn’t enough free memory right now. Your draft can wait, or you can choose a smaller model."
        case heat = "This Mac is running hot. Try again after it cools down."
        case energy = "Low Power Mode is on. Local work is paused to conserve battery."
        case storage = "There isn’t enough free disk space to leave a safe reserve. Choose a smaller download."
    }
}
