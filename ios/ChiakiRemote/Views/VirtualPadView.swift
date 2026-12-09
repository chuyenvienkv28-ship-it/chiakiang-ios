import SwiftUI

/// Tay cầm ảo đơn giản: 2 cần analog, D-pad, 4 nút hình, L1/L2/R1/R2, Options/Share/PS.
struct VirtualPadView: View {
	@ObservedObject var input: InputMixer

	var body: some View {
		VStack {
			Spacer()
			HStack(alignment: .bottom) {
				VStack(spacing: 10) {
					HStack { PadButton("L2", Btn.l2, input); PadButton("L1", Btn.l1, input) }
					HStack(spacing: 4) {
						VStack(spacing: 4) {
							PadButton("▲", Btn.up, input)
							HStack(spacing: 4) { PadButton("◀", Btn.left, input); PadButton("▶", Btn.right, input) }
							PadButton("▼", Btn.down, input)
						}
					}
					Stick(left: true, input: input)
				}
				Spacer()
				VStack(spacing: 6) {
					HStack { PadButton("Share", Btn.share, input, small: true); PadButton("PS", Btn.ps, input, small: true); PadButton("Opt", Btn.options, input, small: true) }
					HStack { PadButton("R1", Btn.r1, input); PadButton("R2", Btn.r2, input) }
					VStack(spacing: 4) {
						PadButton("△", Btn.pyramid, input)
						HStack(spacing: 4) { PadButton("□", Btn.box, input); PadButton("○", Btn.moon, input) }
						PadButton("✕", Btn.cross, input)
					}
					Stick(left: false, input: input)
				}
			}
			.padding(.horizontal, 20).padding(.bottom, 10)
		}
		.opacity(0.65)
	}
}

struct PadButton: View {
	let label: String, mask: UInt32
	let input: InputMixer
	var small = false
	@State private var down = false

	init(_ label: String, _ mask: UInt32, _ input: InputMixer, small: Bool = false) {
		self.label = label; self.mask = mask; self.input = input; self.small = small
	}

	var body: some View {
		Text(label)
			.font(small ? .caption : .headline).foregroundStyle(.white)
			.frame(width: small ? 44 : 52, height: small ? 28 : 40)
			.background(down ? Color.white.opacity(0.5) : Color.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 10))
			.gesture(DragGesture(minimumDistance: 0)
				.onChanged { _ in if !down { down = true; input.setVirtualButton(mask, pressed: true) } }
				.onEnded { _ in down = false; input.setVirtualButton(mask, pressed: false) })
	}
}

struct Stick: View {
	let left: Bool
	let input: InputMixer
	@State private var offset: CGSize = .zero
	private let radius: CGFloat = 45

	var body: some View {
		ZStack {
			Circle().fill(Color.white.opacity(0.15)).frame(width: radius * 2, height: radius * 2)
			Circle().fill(Color.white.opacity(0.5)).frame(width: 40, height: 40).offset(offset)
		}
		.gesture(DragGesture(minimumDistance: 0)
			.onChanged { v in
				var dx = v.translation.width, dy = v.translation.height
				let d = hypot(dx, dy)
				if d > radius { dx = dx / d * radius; dy = dy / d * radius }
				offset = CGSize(width: dx, height: dy)
				input.setVirtualStick(left: left, x: Float(dx / radius), y: Float(dy / radius))   // y xuống dương
			}
			.onEnded { _ in offset = .zero; input.setVirtualStick(left: left, x: 0, y: 0) })
	}
}
