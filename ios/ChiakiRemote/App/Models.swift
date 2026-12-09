import Foundation

struct Console: Identifiable, Codable, Hashable {
	var id = UUID()
	var name: String
	var host: String
	var isPS5: Bool
	var registKey: Data?   // 16 byte, có sau khi đăng ký
	var rpKey: Data?       // 16 byte ("morning")

	var isRegistered: Bool { (registKey?.count == 16) && (rpKey?.count == 16) }
}

final class ConsoleStore: ObservableObject {
	@Published var consoles: [Console] = [] { didSet { save() } }
	private let url: URL

	init() {
		let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
		try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
		url = dir.appendingPathComponent("consoles.json")
		if let data = try? Data(contentsOf: url), let list = try? JSONDecoder().decode([Console].self, from: data) {
			consoles = list
		}
	}

	private func save() {
		if let data = try? JSONEncoder().encode(consoles) { try? data.write(to: url, options: .atomic) }
	}

	func update(_ c: Console) {
		if let i = consoles.firstIndex(where: { $0.id == c.id }) { consoles[i] = c } else { consoles.append(c) }
	}
}

struct StreamSettings {
	var resolution: Int = 3   // 1=360p 2=540p 3=720p 4=1080p
	var fps: Int = 60
	var bitrate: Int = 0      // kbps, 0 = mặc định
	var hevc: Bool = false

	static func fromDefaults() -> StreamSettings {
		let d = UserDefaults.standard
		var s = StreamSettings()
		if d.object(forKey: "resolution") != nil { s.resolution = d.integer(forKey: "resolution") }
		if d.object(forKey: "fps") != nil { s.fps = d.integer(forKey: "fps") }
		s.bitrate = d.integer(forKey: "bitrate")
		s.hevc = d.bool(forKey: "hevc")
		return s
	}
}

enum Btn {
	static let cross: UInt32 = 1 << 0, moon: UInt32 = 1 << 1, box: UInt32 = 1 << 2, pyramid: UInt32 = 1 << 3
	static let left: UInt32 = 1 << 4, right: UInt32 = 1 << 5, up: UInt32 = 1 << 6, down: UInt32 = 1 << 7
	static let l1: UInt32 = 1 << 8, r1: UInt32 = 1 << 9, l3: UInt32 = 1 << 10, r3: UInt32 = 1 << 11
	static let options: UInt32 = 1 << 12, share: UInt32 = 1 << 13, touchpad: UInt32 = 1 << 14, ps: UInt32 = 1 << 15
	// bit "ảo" cho cò analog, chỉ dùng nội bộ
	static let l2: UInt32 = 1 << 16, r2: UInt32 = 1 << 17
}
