import Foundation
import AVFoundation

/// CarLink 通话/语音下行：把 CarPlay 电话/语音 PCM 转成 CarLink 需要的
/// PCM S16LE 16 kHz 单声道 20 ms 帧，并通过扩展 ABI 送入车机语音通道。
final class CarLinkVoice {
    private let emit: (Data, Int64) -> Void
    private let label: String
    private let queue = DispatchQueue(label: "xylink.CarLinkVoice", qos: .userInteractive)
    private let outputFormat: AVAudioFormat
    private var converter: AVAudioConverter?
    private var inputFormat: AVAudioFormat?
    private var pending = ByteRingBuffer(capacity: 32768)
    private var preroll = ByteRingBuffer(capacity: 6400)
    private let prerollBytes = 6400 // 200 ms * 16 kHz * 2 bytes
    private var nextPtsMs: Int64 = 0
    private var active = false
    private var activityGeneration = 0
    private var emittedFrames = 0
    private let frameBytes = 640 // 20 ms * 16 kHz * 2 bytes
    private let maxPendingBytes = 9600 // 待发队列上限 300 ms，超出丢弃最旧字节，防后台定时器漂移无限积压
    /// 为 true 时（仅导航/提示音流 1 使用），静音填充包照常发送但不刷新语音流活跃计时，防止流 1 被续命导致音乐长时间被车机压低。
    private let ignoreSilentForActivity: Bool
    /// 导航/提示音流使用 60 ms 预缓冲 + 20 ms 定时送帧，吸收调度和网络抖动；通话/Siri 流保持原实时发送。
    private let paced: Bool
    private var paceTimer: DispatchSourceTimer?
    private var paceStarted = false
    private var paceWaitTicks = 0
    private var loggedPacedMode = false
    private var loggedSilentHoldRelease = false

    var onActiveChange: ((Bool) -> Void)?
    var onLog: ((String) -> Void)?

    /// 供重连后恢复已经处于活跃状态的语音流；仅从其他队列查询。
    var isActive: Bool { queue.sync { active } }

    init(label: String = "CarLink 语音", ignoreSilentForActivity: Bool = false, paced: Bool = false,
         emit: @escaping (Data, Int64) -> Void) {
        self.label = label
        self.ignoreSilentForActivity = ignoreSilentForActivity
        self.paced = paced
        self.emit = emit
        self.outputFormat = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1)!
    }

    /// 任意线程调用；缓冲会被复制到编码队列。
    func write(_ buffer: AVAudioPCMBuffer, ptsMs: Int64) {
        guard buffer.frameLength > 0, let copy = Self.copy(buffer) else { return }
        queue.async { [weak self] in
            self?.process(copy, ptsMs: ptsMs)
        }
    }

    func end() {
        queue.async { [weak self] in
            guard let self else { return }
            self.stopPaceTimer()
            self.pending.clear()
            self.preroll.clear()
            self.nextPtsMs = 0
            self.paceStarted = false
            self.markInactive()
        }
    }

    private func process(_ buffer: AVAudioPCMBuffer, ptsMs: Int64) {
        if converter == nil || inputFormat?.sampleRate != buffer.format.sampleRate ||
            inputFormat?.channelCount != buffer.format.channelCount {
            guard let converter = AVAudioConverter(from: buffer.format, to: outputFormat) else { return }
            converter.primeMethod = .none
            self.converter = converter
            self.inputFormat = buffer.format
            self.pending.clear()
            self.preroll.clear()
            emittedFrames = 0
            onLog?(CWL("{1} 语音转换器就绪：{2} Hz / {3} 声道 → 16 kHz 单声道 S16LE", [label, String(describing: buffer.format.sampleRate), String(describing: buffer.format.channelCount)]))
        }
        guard let converter else { return }
        let capacity = AVAudioFrameCount(max(1, Int(ceil(Double(buffer.frameLength) * 16000.0 / buffer.format.sampleRate)) + 64))
        guard let converted = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return }
        var supplied = false
        var error: NSError?
        let status = converter.convert(to: converted, error: &error) { _, state in
            if supplied { state.pointee = .noDataNow; return nil }
            supplied = true
            state.pointee = .haveData
            return buffer
        }
        if status == .error { return }
        guard let samples = converted.floatChannelData?[0], converted.frameLength > 0 else { return }

        let n = Int(converted.frameLength)
        var sumSquares = 0.0
        var peak: Float = 0
        for i in 0..<n {
            let v = samples[i].isFinite ? samples[i] : 0
            sumSquares += Double(v) * Double(v)
            let a = abs(v)
            if a > peak { peak = a }
        }
        let rms = n > 0 ? sqrt(sumSquares / Double(n)) : 0
        // 接近零电平才视为静音；避免把高德 TTS 开头的轻辅音/淡入当成静音丢弃。
        let silent = rms < 0.0015 && peak < 0.012
        let encoded = Self.encodeSamples(samples, count: n)

        if ignoreSilentForActivity {
            if !silent {
                loggedSilentHoldRelease = false
                markActive()
            } else if !active {
                // 未激活时保留最近 200 ms 起音预卷，但不发给车机，也不刷新流活跃计时。
                appendPreroll(encoded)
                return
            } else {
                if !loggedSilentHoldRelease {
                    loggedSilentHoldRelease = true
                    onLog?(CWL("{1} 后续仅为静音填充包：尾音照常发送但不再刷新活跃计时（约 1.2 秒后释放流）", [label]))
                }
            }
        } else {
            markActive()
        }

        if active {
            if !preroll.isEmpty {
                // 预卷 + 已有待发 + 本次编码依次按纯字节写入环形缓冲，全程无 Data 切片/原地头部插入。
                let existing = pending.snapshotBytes()
                pending.clear()
                pending.append(preroll.snapshotBytes())
                pending.append(existing)
                preroll.clear()
            }
            pending.append(encoded)
            pending.dropOldest(beyond: maxPendingBytes)
        } else {
            appendPreroll(encoded)
        }
        if nextPtsMs == 0 { nextPtsMs = Int64(DispatchTime.now().uptimeNanoseconds / 1_000_000) }
        if paced {
            startPaceTimerIfNeeded()
            return
        }
        emitPendingFramesImmediately()
    }

    private func startPaceTimerIfNeeded() {
        guard paced, active, paceTimer == nil else { return }
        if !loggedPacedMode {
            loggedPacedMode = true
            onLog?(CWL("{1} 已启用 60 ms 预缓冲与 20 ms 稳定送帧", [label]))
        }
        paceStarted = false
        paceWaitTicks = 0
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + .milliseconds(20), repeating: .milliseconds(20), leeway: .milliseconds(2))
        timer.setEventHandler { [weak self] in self?.paceTick() }
        paceTimer = timer
        timer.resume()
    }

    private func stopPaceTimer() {
        paceTimer?.cancel()
        paceTimer = nil
        paceStarted = false
        paceWaitTicks = 0
    }

    private func paceTick() {
        guard active else {
            stopPaceTimer()
            return
        }
        if !paceStarted {
            paceWaitTicks += 1
            let prebufferBytes = frameBytes * 3 // 60 ms
            if pending.count < prebufferBytes && paceWaitTicks < 5 { return }
            paceStarted = true
        }
        guard pending.count >= frameBytes else { return }
        let frame = pending.readFrame(frameBytes)
        if nextPtsMs == 0 { nextPtsMs = Int64(DispatchTime.now().uptimeNanoseconds / 1_000_000) }
        emit(frame, nextPtsMs)
        nextPtsMs += 20
        emittedFrames += 1
        logMilestoneIfNeeded()
    }

    private func emitPendingFramesImmediately() {
        let now = Int64(DispatchTime.now().uptimeNanoseconds / 1_000_000)
        if nextPtsMs == 0 || now - nextPtsMs > 500 || nextPtsMs > now + 500 { nextPtsMs = now }
        while pending.count >= frameBytes {
            let frame = pending.readFrame(frameBytes)
            emit(frame, nextPtsMs)
            nextPtsMs += 20
            emittedFrames += 1
        }
        logMilestoneIfNeeded()
    }

    private func logMilestoneIfNeeded() {
        if emittedFrames == 50 || emittedFrames % 250 == 0 {
            onLog?(CWL("{1} 已送入 {2} 个 20 ms 语音帧", [label, String(describing: emittedFrames)]))
        }
    }

    private func markActive() {
        if !active {
            active = true
            onLog?(CWL("{1} 语音通道开始活跃", [label]))
            onActiveChange?(true)
        }
        activityGeneration += 1
        let generation = activityGeneration
        queue.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, self.activityGeneration == generation else { return }
            self.markInactive()
        }
    }

    private func markInactive() {
        guard active else { return }
        active = false
        stopPaceTimer()
        pending.clear()
        preroll.clear()
        nextPtsMs = 0
        onLog?(CWL("{1} 语音通道停止活跃（共送入 {2} 帧）", [label, String(describing: emittedFrames)]))
        onActiveChange?(false)
    }

    private func appendPreroll(_ data: [UInt8]) {
        // 环形缓冲容量即 200 ms，超出容量自动丢弃最旧字节，只保留最近起音预卷。
        preroll.append(data)
    }

    private static func encodeSamples(_ samples: UnsafePointer<Float>, count: Int) -> [UInt8] {
        var encoded = [UInt8]()
        encoded.reserveCapacity(count * 2)
        for index in 0..<count {
            let value = samples[index].isFinite ? max(-1, min(1, samples[index])) : 0
            let sample = Int16(max(-32768, min(32767, value * 32767)))
            let bits = UInt16(bitPattern: sample)
            // CarLink 语音通道声明的是 PcmS16le（oxp-clink VoiceDelivery / PcmMixer 按小端解析）。
            // 这里必须低字节在前；build16 写成大端会把语音变成持续噪音。
            encoded.append(UInt8(bits & 0xff))
            encoded.append(UInt8(bits >> 8))
        }
        return encoded
    }

    /// 固定容量环形字节缓冲：内部只有连续 [UInt8]，无 Data 切片表示，读取/写入永不触发 InlineSlice trap。
    private struct ByteRingBuffer {
        private var storage: [UInt8]
        private var head = 0
        private var length = 0
        private let capacity: Int

        init(capacity: Int) {
            self.capacity = max(1, capacity)
            self.storage = [UInt8](repeating: 0, count: max(1, capacity))
        }

        var count: Int { length }
        var isEmpty: Bool { length == 0 }

        mutating func clear() {
            head = 0
            length = 0
        }

        mutating func append(_ bytes: [UInt8]) {
            guard !bytes.isEmpty else { return }
            bytes.withUnsafeBufferPointer { ptr in
                if let base = ptr.baseAddress { appendBytes(base, count: ptr.count) }
            }
        }

        mutating func dropOldest(beyond maxBytes: Int) {
            let excess = max(0, length - max(0, maxBytes))
            guard excess > 0 else { return }
            head = (head + excess) % capacity
            length -= excess
            if length == 0 { head = 0 }
        }

        mutating func readFrame(_ n: Int) -> Data {
            let take = min(n, length)
            guard take > 0 else { return Data() }
            var bytes = [UInt8](repeating: 0, count: take)
            bytes.withUnsafeMutableBufferPointer { dst in
                storage.withUnsafeBufferPointer { src in
                    let s = src.baseAddress!
                    let d = dst.baseAddress!
                    let first = min(take, capacity - head)
                    memcpy(d, s + head, first)
                    if first < take { memcpy(d + first, s, take - first) }
                }
            }
            head = (head + take) % capacity
            length -= take
            if length == 0 { head = 0 }
            return Data(bytes)
        }

        func snapshotBytes() -> [UInt8] {
            guard length > 0 else { return [] }
            var out = [UInt8](repeating: 0, count: length)
            out.withUnsafeMutableBufferPointer { dst in
                storage.withUnsafeBufferPointer { src in
                    let s = src.baseAddress!
                    let d = dst.baseAddress!
                    let first = min(length, capacity - head)
                    memcpy(d, s + head, first)
                    if first < length { memcpy(d + first, s, length - first) }
                }
            }
            return out
        }

        private mutating func appendBytes(_ src: UnsafePointer<UInt8>, count n: Int) {
            guard n > 0 else { return }
            if n >= capacity {
                let tail = src.advanced(by: n - capacity)
                storage.withUnsafeMutableBufferPointer { dst in
                    if let base = dst.baseAddress { memcpy(base, tail, capacity) }
                }
                head = 0
                length = capacity
                return
            }
            let overflow = max(0, length + n - capacity)
            if overflow > 0 {
                head = (head + overflow) % capacity
                length -= overflow
            }
            let start = (head + length) % capacity
            storage.withUnsafeMutableBufferPointer { dst in
                if let base = dst.baseAddress {
                    let first = min(n, capacity - start)
                    memcpy(base + start, src, first)
                    if first < n { memcpy(base, src.advanced(by: first), n - first) }
                }
            }
            length += n
        }
    }

    private static func copy(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let format = buffer.format
        guard let source = buffer.floatChannelData,
              let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: buffer.frameLength),
              let target = copy.floatChannelData else { return nil }
        copy.frameLength = buffer.frameLength
        for channel in 0..<Int(format.channelCount) {
            memcpy(target[channel], source[channel], Int(buffer.frameLength) * MemoryLayout<Float>.size)
        }
        return copy
    }
}
