import SwiftUI

struct ConsoleListView: View {
	@EnvironmentObject var store: ConsoleStore
	@State private var showAdd = false
	@State private var showSettings = false
	@State private var streaming: Console?
	@State private var registering: Console?

	var body: some View {
		NavigationStack {
			List {
				if store.consoles.isEmpty {
					Text("Chưa có máy PlayStation nào. Bấm + để thêm.").foregroundStyle(.secondary)
				}
				ForEach(store.consoles) { c in
					HStack {
						VStack(alignment: .leading) {
							Text(c.name.isEmpty ? c.host : c.name).font(.headline)
							Text("\(c.isPS5 ? "PS5" : "PS4") · \(c.host) · \(c.isRegistered ? "đã đăng ký" : "chưa đăng ký")")
								.font(.caption).foregroundStyle(.secondary)
						}
						Spacer()
						if c.isRegistered {
							Button("Kết nối") { streaming = c }.buttonStyle(.borderedProminent)
						} else {
							Button("Đăng ký") { registering = c }.buttonStyle(.bordered)
						}
					}
				}
				.onDelete { store.consoles.remove(atOffsets: $0) }
			}
			.navigationTitle("ChiakiRemote")
			.toolbar {
				ToolbarItem(placement: .topBarLeading) { Button { showSettings = true } label: { Image(systemName: "gearshape") } }
				ToolbarItem(placement: .topBarTrailing) { Button { showAdd = true } label: { Image(systemName: "plus") } }
			}
			.sheet(isPresented: $showAdd) { AddConsoleView().environmentObject(store) }
			.sheet(isPresented: $showSettings) { SettingsView() }
			.sheet(item: $registering) { c in RegisterView(console: c).environmentObject(store) }
			.fullScreenCover(item: $streaming) { c in StreamView(console: c) }
		}
	}
}

struct AddConsoleView: View {
	@EnvironmentObject var store: ConsoleStore
	@Environment(\.dismiss) var dismiss
	@State private var name = ""
	@State private var host = ""
	@State private var ps5 = true

	var body: some View {
		NavigationStack {
			Form {
				TextField("Tên (tuỳ chọn)", text: $name)
				TextField("Địa chỉ IP của máy", text: $host)
					.keyboardType(.numbersAndPunctuation).textInputAutocapitalization(.never).autocorrectionDisabled()
				Picker("Dòng máy", selection: $ps5) { Text("PS5").tag(true); Text("PS4").tag(false) }.pickerStyle(.segmented)
			}
			.navigationTitle("Thêm máy")
			.toolbar {
				ToolbarItem(placement: .cancellationAction) { Button("Huỷ") { dismiss() } }
				ToolbarItem(placement: .confirmationAction) {
					Button("Lưu") {
						store.consoles.append(Console(name: name, host: host.trimmingCharacters(in: .whitespaces), isPS5: ps5))
						dismiss()
					}.disabled(host.trimmingCharacters(in: .whitespaces).isEmpty)
				}
			}
		}
	}
}

struct RegisterView: View {
	@EnvironmentObject var store: ConsoleStore
	@Environment(\.dismiss) var dismiss
	@AppStorage("accountId") private var accountId = ""
	@StateObject private var reg = Registrar()
	let console: Console
	@State private var pin = ""

	var body: some View {
		NavigationStack {
			Form {
				Section(header: Text("Trên máy PlayStation"),
				        footer: Text("Vào Cài đặt > Hệ thống > Remote Play > Liên kết thiết bị (PS5) hoặc Add Device (PS4), máy sẽ hiện PIN 8 số.")) {
					TextField("PIN 8 số", text: $pin).keyboardType(.numberPad)
				}
				Section(header: Text("Tài khoản PSN"),
				        footer: Text("Account ID dạng base64 (8 byte). Xem hướng dẫn lấy ID trong README.")) {
					TextField("PSN Account ID (base64)", text: $accountId)
						.textInputAutocapitalization(.never).autocorrectionDisabled()
				}
				Section {
					Button(action: go) {
						switch reg.state {
						case .running: HStack { ProgressView(); Text("Đang đăng ký…") }
						default: Text("Đăng ký")
						}
					}.disabled(pin.count != 8 || Data(base64Encoded: accountId)?.count != 8)
					if case .failed = reg.state { Text("Đăng ký thất bại. Kiểm tra PIN, IP và Account ID.").foregroundStyle(.red) }
				}
			}
			.navigationTitle("Đăng ký")
			.toolbar { ToolbarItem(placement: .cancellationAction) { Button("Đóng") { reg.cancel(); dismiss() } } }
			.onChange(of: reg.state.isSuccess) { _, ok in
				if ok, case .success(var c) = reg.state {
					c.id = console.id
					if c.name.isEmpty { c.name = console.name }
					store.update(c); dismiss()
				}
			}
		}
	}

	private func go() {
		guard let acc = Data(base64Encoded: accountId), let p = UInt32(pin) else { return }
		reg.start(name: console.name, host: console.host, ps5: console.isPS5, accountId: acc, pin: p)
	}
}

extension Registrar.State {
	var isSuccess: Bool { if case .success = self { return true } else { return false } }
}

struct SettingsView: View {
	@Environment(\.dismiss) var dismiss
	@AppStorage("resolution") private var resolution = 3
	@AppStorage("fps") private var fps = 60
	@AppStorage("bitrate") private var bitrate = 0
	@AppStorage("hevc") private var hevc = false

	var body: some View {
		NavigationStack {
			Form {
				Picker("Độ phân giải", selection: $resolution) {
					Text("360p").tag(1); Text("540p").tag(2); Text("720p").tag(3); Text("1080p").tag(4)
				}
				Picker("FPS", selection: $fps) { Text("30").tag(30); Text("60").tag(60) }.pickerStyle(.segmented)
				Stepper("Bitrate: \(bitrate == 0 ? "mặc định" : "\(bitrate) kbps")", value: $bitrate, in: 0...30000, step: 1000)
				Toggle("H.265 / HEVC (PS5, PS4 Pro)", isOn: $hevc)
			}
			.navigationTitle("Cài đặt luồng")
			.toolbar { ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } } }
		}
	}
}
