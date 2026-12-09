import SwiftUI
import AVFoundation

struct VideoLayerView: UIViewRepresentable {
	let layer: AVSampleBufferDisplayLayer
	func makeUIView(context: Context) -> LayerHost { LayerHost(layer: layer) }
	func updateUIView(_ uiView: LayerHost, context: Context) {}

	final class LayerHost: UIView {
		let videoLayer: AVSampleBufferDisplayLayer
		init(layer: AVSampleBufferDisplayLayer) {
			videoLayer = layer
			super.init(frame: .zero)
			backgroundColor = .black
			self.layer.addSublayer(videoLayer)
		}
		required init?(coder: NSCoder) { fatalError() }
		override func layoutSubviews() { super.layoutSubviews(); videoLayer.frame = bounds }
	}
}

struct StreamView: View {
	let console: Console
	@Environment(\.dismiss) var dismiss
	@StateObject private var session = StreamSession()
	@State private var showControls = true
	@State private var pin = ""

	var body: some View {
		ZStack {
			Color.black.ignoresSafeArea()
			VideoLayerView(layer: session.renderer.layer).ignoresSafeArea()

			if showControls && !session.input.hasPhysicalController {
				VirtualPadView(input: session.input)
			}

			VStack {
				HStack {
					Button { session.stop(); dismiss() } label: { Image(systemName: "xmark.circle.fill") }
					Spacer()
					Button { session.goHome() } label: { Image(systemName: "house.fill") }
					Button { showControls.toggle() } label: { Image(systemName: "gamecontroller") }
				}
				.font(.title2).foregroundStyle(.white.opacity(0.7)).padding()
				Spacer()
			}

			switch session.state {
			case .connecting: ProgressView("Đang kết nối…").tint(.white).foregroundStyle(.white)
			case .ended(let msg):
				VStack(spacing: 12) {
					Text(msg ?? "Đã ngắt kết nối").foregroundStyle(.white)
					Button("Đóng") { session.stop(); dismiss() }.buttonStyle(.borderedProminent)
				}.padding().background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
			default: EmptyView()
			}
		}
		.statusBarHidden()
		.persistentSystemOverlays(.hidden)
		.alert(session.pinIncorrect ? "PIN sai, nhập lại" : "Nhập mã đăng nhập (PIN) của console",
		       isPresented: $session.needsPin) {
			TextField("PIN", text: $pin).keyboardType(.numberPad)
			Button("OK") { session.submitPin(pin); pin = "" }
		}
		.onAppear { session.start(console: console, settings: .fromDefaults()) }
		.onDisappear { session.stop() }
	}
}
