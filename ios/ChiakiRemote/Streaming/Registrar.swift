import Foundation

/// Đăng ký (pairing) với PS4/PS5 bằng PIN hiển thị trên máy ("Link Device").
final class Registrar: ObservableObject {
	enum State { case idle, running, success(Console), failed }
	@Published var state: State = .idle

	private var handle: OpaquePointer?
	private var pending: Console?

	func start(name: String, host: String, ps5: Bool, accountId: Data, pin: UInt32) {
		guard accountId.count == 8 else { state = .failed; return }
		cancel()
		pending = Console(name: name, host: host, isPS5: ps5)
		state = .running
		let ctx = Unmanaged.passRetained(self).toOpaque()
		handle = host.withCString { hp in
			accountId.withUnsafeBytes { ap in
				ck_regist_start(hp, ps5, ap.bindMemory(to: UInt8.self).baseAddress, pin, { ok, regKey, rpKey, nick, user in
					guard let user = user else { return }
					let me = Unmanaged<Registrar>.fromOpaque(user).takeRetainedValue()
					var result: Console?
					if ok, let regKey = regKey, let rpKey = rpKey, var c = me.pending {
						c.registKey = Data(bytes: regKey, count: 16)
						c.rpKey = Data(bytes: rpKey, count: 16)
						if c.name.isEmpty, let nick = nick {
							let n = String(cString: nick)
							if !n.isEmpty { c.name = n }
						}
						result = c
					}
					DispatchQueue.main.async { me.state = result.map { .success($0) } ?? .failed }
				}, ctx)
			}
		}
		if handle == nil {
			Unmanaged<Registrar>.fromOpaque(ctx).release()
			state = .failed
		}
	}

	func cancel() {
		guard let h = handle else { return }
		handle = nil
		DispatchQueue.global().async { ck_regist_destroy(h) }
	}
}
