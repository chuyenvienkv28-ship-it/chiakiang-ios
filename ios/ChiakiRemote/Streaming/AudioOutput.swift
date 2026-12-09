import AVFoundation

/// Phát PCM int16 đã giải mã Opus từ libchiaki.
final class AudioOutput {
	private let engine = AVAudioEngine()
	private let player = AVAudioPlayerNode()
	private var format: AVAudioFormat?
	private var channels = 2
	private let lock = NSLock()
	private var pending = 0
	private let maxPending = 12   // ~ 120ms; vượt quá thì bỏ gói để tránh trễ tích lũy

	func configure(channels: Int, rate: Int) {
		stop()
		self.channels = max(1, channels)
		let outCh = AVAudioChannelCount(min(self.channels, 2))
		guard let fmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(rate),
		                              channels: outCh, interleaved: false) else { return }
		format = fmt
		do {
			let s = AVAudioSession.sharedInstance()
			try s.setCategory(.playback, mode: .default, options: [.mixWithOthers])
			try s.setPreferredIOBufferDuration(0.005)
			try s.setActive(true)
		} catch { NSLog("AudioSession: \(error)") }

		engine.attach(player)
		engine.connect(player, to: engine.mainMixerNode, format: fmt)
		do { try engine.start(); player.play() } catch { NSLog("AudioEngine: \(error)") }
	}

	func push(_ pcm: UnsafePointer<Int16>, frames: Int) {
		guard let fmt = format, frames > 0 else { return }
		lock.lock()
		if pending >= maxPending { lock.unlock(); return }
		pending += 1
		lock.unlock()

		guard let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(frames)),
		      let ch = buf.floatChannelData else { lock.lock(); pending -= 1; lock.unlock(); return }
		buf.frameLength = AVAudioFrameCount(frames)
		let outCh = Int(fmt.channelCount)
		let scale: Float = 1.0 / 32768.0
		for c in 0..<outCh {
			let dst = ch[c]
			for f in 0..<frames { dst[f] = Float(pcm[f * channels + c]) * scale }
		}
		player.scheduleBuffer(buf) { [weak self] in
			guard let self = self else { return }
			self.lock.lock(); self.pending -= 1; self.lock.unlock()
		}
	}

	func stop() {
		player.stop()
		if engine.isRunning { engine.stop() }
		engine.reset()
		lock.lock(); pending = 0; lock.unlock()
	}
}
