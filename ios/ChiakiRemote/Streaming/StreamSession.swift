import Foundation
import UIKit

final class StreamSession: ObservableObject {
	enum State: Equatable { case idle, connecting, connected, ended(String?) }

	@Published var state: State = .idle
	@Published var needsPin = false
	@Published var pinIncorrect = false
	@Published var logLines: [String] = []

	let renderer = VideoRenderer()
	let audio = AudioOutput()
	let input = InputMixer()
	private var handle: OpaquePointer?   // ck_session*
	private let haptics = UIImpactFeedbackGenerator(style: .light)

	/// Khởi chạy phiên Remote Play. Trả về false nếu console chưa đăng ký hoặc init lỗi.
	@discardableResult
	func start(console: Console, settings: StreamSettings) -> Bool {
		guard let regKey = console.registKey, let rpKey = console.rpKey, console.isRegistered else {
			state = .ended("Console chưa được đăng ký."); return false
		}
		state = .connecting
		renderer.hevc = settings.hevc
		renderer.reset()

		var cb = ck_callbacks()
		cb.user = Unmanaged.passUnretained(self).toOpaque()
		cb.video_frame = { buf, size, _, _, user in
			guard let buf = buf, let user = user else { return false }
			let s = Unmanaged<StreamSession>.fromOpaque(user).takeUnretainedValue()
			return s.renderer.decode(buf, size: size)
		}
		cb.audio_config = { channels, rate, user in
			guard let user = user else { return }
			let s = Unmanaged<StreamSession>.fromOpaque(user).takeUnretainedValue()
			s.audio.configure(channels: Int(channels), rate: Int(rate))
		}
		cb.audio_frame = { pcm, frames, user in
			guard let pcm = pcm, let user = user else { return }
			let s = Unmanaged<StreamSession>.fromOpaque(user).takeUnretainedValue()
			s.audio.push(pcm, frames: frames)
		}
		cb.connected = { user in
			guard let user = user else { return }
			let s = Unmanaged<StreamSession>.fromOpaque(user).takeUnretainedValue()
			DispatchQueue.main.async { s.state = .connected; s.needsPin = false }
		}
		cb.login_pin_request = { incorrect, user in
			guard let user = user else { return }
			let s = Unmanaged<StreamSession>.fromOpaque(user).takeUnretainedValue()
			DispatchQueue.main.async { s.pinIncorrect = incorrect; s.needsPin = true }
		}
		cb.rumble = { left, right, user in
			guard let user = user else { return }
			let s = Unmanaged<StreamSession>.fromOpaque(user).takeUnretainedValue()
			if left > 0 || right > 0 { DispatchQueue.main.async { s.haptics.impactOccurred() } }
		}
		cb.quit = { _, reasonStr, isError, user in
			guard let user = user else { return }
			let s = Unmanaged<StreamSession>.fromOpaque(user).takeUnretainedValue()
			let text = reasonStr.map { String(cString: $0) }
			DispatchQueue.main.async { s.state = .ended(isError ? (text ?? "Kết nối bị ngắt") : nil) }
		}
		cb.log = { _, msg, user in
			guard let msg = msg, let user = user else { return }
			let s = Unmanaged<StreamSession>.fromOpaque(user).takeUnretainedValue()
			let line = String(cString: msg)
			DispatchQueue.main.async {
				s.logLines.append(line)
				if s.logLines.count > 300 { s.logLines.removeFirst(100) }
			}
		}

		var err: Int32 = 0
		let h: OpaquePointer? = console.host.withCString { hostPtr in
			regKey.withUnsafeBytes { rk in
				rpKey.withUnsafeBytes { mk in
					var p = ck_connect_params(
						host: hostPtr, ps5: console.isPS5,
						regist_key: rk.bindMemory(to: UInt8.self).baseAddress,
						morning: mk.bindMemory(to: UInt8.self).baseAddress,
						resolution: UInt32(settings.resolution), fps: UInt32(settings.fps),
						bitrate: UInt32(settings.bitrate), hevc: settings.hevc)
					return ck_session_create(&p, &cb, &err)
				}
			}
		}
		guard let h = h else { state = .ended("Không khởi tạo được phiên (mã lỗi \(err))."); return false }
		handle = h

		input.onChange = { [weak self] s in
			guard let self = self, let h = self.handle else { return }
			ck_session_set_controller(h, s.buttons, s.l2, s.r2, s.lx, s.ly, s.rx, s.ry)
		}
		input.attach()

		let rc = ck_session_start(h)
		if rc != 0 {
			state = .ended("Không bắt đầu được phiên (mã lỗi \(rc)).")
			stop(); return false
		}
		UIApplication.shared.isIdleTimerDisabled = true
		return true
	}

	func submitPin(_ pin: String) {
		guard let h = handle else { return }
		pin.withCString { ck_session_set_pin(h, $0) }
		needsPin = false
	}

	func goHome() { if let h = handle { ck_session_go_home(h) } }

	func stop() {
		input.detach()
		UIApplication.shared.isIdleTimerDisabled = false
		guard let h = handle else { return }
		handle = nil
		ck_session_stop(h)
		DispatchQueue.global(qos: .userInitiated).async { [self] in
			ck_session_destroy(h)   // join thread rồi giải phóng; self được giữ tới khi xong
			audio.stop()
		}
	}
}
