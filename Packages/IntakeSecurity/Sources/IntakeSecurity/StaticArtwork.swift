import Foundation
import zlib

/// Restricted PNG subset. Decode a single non-interlaced 8-bit RGB(A) raster.
/// No ImageIO, embedded profiles, metadata, animation, or external references.
public struct StaticArtwork: Sendable {
    public let width: Int
    public let height: Int
    public let rgba: Data

    public init(png: Data) throws {
        let bad = InspectionFailure.unsafe
        guard png.count <= 1_048_576, png.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]) else { throw bad }
        let deadline = ContinuousClock.now + .seconds(2)
        let bytes = Array(png)
        func word(_ offset: Int) -> Int {
            bytes[offset..<offset + 4].reduce(0) { ($0 << 8) + Int($1) }
        }
        var index = 8
        var w = 0
        var h = 0
        var channels = 0
        var chunks = 0
        var compressed = [UInt8]()
        var finished = false
        while index < bytes.count {
            chunks += 1
            guard chunks <= 128, !finished, index + 12 <= bytes.count else { throw bad }
            let length = word(index)
            let start = index + 8
            let end = start + length
            guard end + 4 <= bytes.count else { throw bad }
            let crc = bytes.withUnsafeBufferPointer { crc32(0, $0.baseAddress! + index + 4, uInt(length + 4)) }
            guard Int(crc) == word(end) else { throw bad }
            switch word(index + 4) {
            case 0x4948_4452:
                guard index == 8, length == 13, bytes[start + 8] == 8,
                    [2, 6].contains(bytes[start + 9]), bytes[start + 10..<end].allSatisfy({ $0 == 0 })
                else { throw bad }
                w = word(start)
                h = word(start + 4)
                guard (1...512).contains(w), (1...512).contains(h) else { throw bad }
                channels = bytes[start + 9] == 6 ? 4 : 3
            case 0x4944_4154:
                guard channels > 0 else { throw bad }
                compressed += bytes[start..<end]
            case 0x4945_4e44:
                guard length == 0, !compressed.isEmpty else { throw bad }
                finished = true
            default: throw bad
            }
            index = end + 4
        }
        guard finished else { throw bad }
        let stride = w * channels + 1
        var pixels = [UInt8](repeating: 0, count: stride * h)
        var count = uLong(pixels.count)
        var source = uLong(compressed.count)
        guard uncompress2(&pixels, &count, compressed, &source) == Z_OK,
            count == pixels.count, source == compressed.count
        else { throw bad }
        var result = Data(capacity: 4 * w * h)
        for y in 0..<h {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else { throw InspectionFailure.limit }
            let row = y * stride
            for x in 1..<stride {
                let i = row + x
                let left = x > channels ? Int(pixels[i - channels]) : 0
                let above = y > 0 ? Int(pixels[i - stride]) : 0
                let corner = y > 0 && x > channels ? Int(pixels[i - stride - channels]) : 0
                let predictor: Int
                switch pixels[row] {
                case 0: predictor = 0
                case 1: predictor = left
                case 2: predictor = above
                case 3: predictor = (left + above) / 2
                case 4:
                    let p = left + above - corner
                    let a = abs(p - left)
                    let b = abs(p - above)
                    let c = abs(p - corner)
                    predictor = a <= b && a <= c ? left : (b <= c ? above : corner)
                default: throw bad
                }
                pixels[i] &+= UInt8(predictor)
                result.append(pixels[i])
                if channels == 3 && x % 3 == 0 { result.append(255) }
            }
        }
        width = w
        height = h
        rgba = result
    }
}

extension StaticArtwork {
    /// Entry point for the app's short-lived decoder. No settings or window initialization.
    public static func runWorker() throws {
        let input = FileHandle.standardInput
        var data = Data()
        while let chunk = try input.read(upToCount: 65536), !chunk.isEmpty {
            guard data.count + chunk.count <= 1_048_576 else { throw InspectionFailure.limit }
            data.append(chunk)
        }
        let image = try StaticArtwork(png: data)
        var result = Data([
            UInt8(image.width >> 8), UInt8(image.width & 255),
            UInt8(image.height >> 8), UInt8(image.height & 255),
        ])
        result.append(image.rgba)
        try FileHandle.standardOutput.write(contentsOf: result)
    }

    init(png: Data, worker: URL) throws {
        let child = Process()
        let input = Pipe()
        let output = Pipe()
        child.executableURL = worker
        child.arguments = ["--decode-static-png"]
        child.environment = [:]
        child.standardInput = input
        child.standardOutput = output
        child.standardError = FileHandle.nullDevice
        try child.run()
        let timer = DispatchWorkItem {
            if child.isRunning { kill(child.processIdentifier, SIGKILL) }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 4, execute: timer)
        defer {
            timer.cancel()
            try? input.fileHandleForWriting.close()
            if child.isRunning { child.terminate() }
        }
        try input.fileHandleForWriting.write(contentsOf: png)
        try input.fileHandleForWriting.close()
        var result = Data()
        while let chunk = try output.fileHandleForReading.read(upToCount: 65536), !chunk.isEmpty {
            try Task.checkCancellation()
            guard result.count + chunk.count <= 1_048_580 else { throw InspectionFailure.limit }
            result.append(chunk)
        }
        child.waitUntilExit()
        guard child.terminationStatus == 0, result.count >= 4 else { throw InspectionFailure.unsafe }
        width = Int(result[0]) * 256 + Int(result[1])
        height = Int(result[2]) * 256 + Int(result[3])
        guard (1...512).contains(width), (1...512).contains(height), result.count == 4 + width * height * 4
        else { throw InspectionFailure.unsafe }
        rgba = Data(result.dropFirst(4))
    }
}
