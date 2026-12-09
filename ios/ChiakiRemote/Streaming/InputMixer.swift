import Foundation
import GameController

struct PadSnapshot: Equatable {
	var buttons: UInt32 = 0
	var l2: UInt8 = 0, r2: UInt8 = 0
	var lx: Int16 = 0, ly: Int16 = 0, rx: Int16 = 0, ry: Int16 = 0
}

/// Gộp tay cầm thật (GameController) và nút ảo trên màn hình thành một trạng thái gửi cho PlayStation.
final class InputMixer: ObservableObject {
	@Published var hasPhysicalController = false
	var onChange: ((PadSnapshot) -> Void)?

	private var physical = PadSnapshot()
	private var virtual = PadSnapshot()
	private var last = PadSnapshot()
	private let lock = NSLock()
	private var observers: [NSObjectProtocol] = []

	func attach() {
		let nc = NotificationCenter.default
		observers.append(nc.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] n in
			if let c = n.object as? GCController { self?.bind(c) }
		})
		observers.append(nc.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
			self?.hasPhysicalController = !GCController.controllers().isEmpty
		})
		GCController.controllers().forEach(bind)
	}

	func detach() {
		observers.forEach { NotificationCenter.default.removeObserver($0) }
		observers.removeAll()
		onChange = nil
	}

	private func bind(_ c: GCController) {
		guard let g = c.extendedGamepad else { return }
		hasPhysicalController = true
		g.valueChangedHandler = { [weak self] pad, _ in self?.updatePhysical(pad) }
	}

	private func updatePhysical(_ g: GCExtendedGamepad) {
		var b: UInt32 = 0
		if g.buttonA.isPressed { b |= Btn.cross }
		if g.buttonB.isPressed { b |= Btn.moon }
		if g.buttonX.isPressed { b |= Btn.box }
		if g.buttonY.isPressed { b |= Btn.pyramid }
		if g.dpad.left.isPressed { b |= Btn.left }
		if g.dpad.right.isPressed { b |= Btn.right }
		if g.dpad.up.isPressed { b |= Btn.up }
		if g.dpad.down.isPressed { b |= Btn.down }
		if g.leftShoulder.isPressed { b |= Btn.l1 }
		if g.rightShoulder.isPressed { b |= Btn.r1 }
		if g.leftThumbstickButton?.isPressed == true { b |= Btn.l3 }
		if g.rightThumbstickButton?.isPressed == true { b |= Btn.r3 }
		if g.buttonMenu.isPressed { b |= Btn.options }
		if g.buttonOptions?.isPressed == true { b |= Btn.share }
		if g.buttonHome?.isPressed == true { b |= Btn.ps }
		if let ds = g as? GCDualSenseGamepad, ds.touchpadButton.isPressed { b |= Btn.touchpad }

		var s = PadSnapshot()
		s.buttons = b
		s.l2 = UInt8(max(0, min(255, g.leftTrigger.value * 255)))
		s.r2 = UInt8(max(0, min(255, g.rightTrigger.value * 255)))
		s.lx = Self.axis(g.leftThumbstick.xAxis.value)
		s.ly = Self.axis(-g.leftThumbstick.yAxis.value)     // GC: lên dương; PlayStation: xuống dương
		s.rx = Self.axis(g.rightThumbstick.xAxis.value)
		s.ry = Self.axis(-g.rightThumbstick.yAxis.value)
		lock.lock(); physical = s; lock.unlock()
		emit()
	}

	// ---- nút ảo ----
	func setVirtualButton(_ mask: UInt32, pressed: Bool) {
		lock.lock()
		if pressed { virtual.buttons |= mask } else { virtual.buttons &= ~mask }
		lock.unlock()
		emit()
	}

	func setVirtualStick(left: Bool, x: Float, y: Float) {
		lock.lock()
		if left { virtual.lx = Self.axis(x); virtual.ly = Self.axis(y) }
		else { virtual.rx = Self.axis(x); virtual.ry = Self.axis(y) }
		lock.unlock()
		emit()
	}

	private static func axis(_ v: Float) -> Int16 { Int16(max(-1, min(1, v)) * 32767) }

	private func emit() {
		lock.lock()
		var m = PadSnapshot()
		m.buttons = (physical.buttons | virtual.buttons) & 0xFFFF
		m.l2 = max(physical.l2, (virtual.buttons & Btn.l2) != 0 ? 255 : 0)
		m.r2 = max(physical.r2, (virtual.buttons & Btn.r2) != 0 ? 255 : 0)
		m.lx = abs(physical.lx) >= abs(virtual.lx) ? physical.lx : virtual.lx
		m.ly = abs(physical.ly) >= abs(virtual.ly) ? physical.ly : virtual.ly
		m.rx = abs(physical.rx) >= abs(virtual.rx) ? physical.rx : virtual.rx
		m.ry = abs(physical.ry) >= abs(virtual.ry) ? physical.ry : virtual.ry
		let changed = (m != last)
		last = m
		lock.unlock()
		if changed { onChange?(m) }
	}
}
