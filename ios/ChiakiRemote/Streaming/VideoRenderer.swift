import AVFoundation
import UIKit
import CoreMedia

/// Nhận bitstream Annex B (H.264 / H.265) từ libchiaki, đổi sang AVCC rồi đẩy vào
/// AVSampleBufferDisplayLayer — hệ thống tự giải mã bằng phần cứng (VideoToolbox).
final class VideoRenderer {
	let layer = AVSampleBufferDisplayLayer()
	var hevc = false

	private var formatDesc: CMVideoFormatDescription?
	private var vps: Data?, sps: Data?, pps: Data?
	private let lock = NSLock()

	init() {
		layer.videoGravity = .resizeAspect
		layer.backgroundColor = UIColor.black.cgColor
	}

	func reset() {
		lock.lock(); defer { lock.unlock() }
		formatDesc = nil; vps = nil; sps = nil; pps = nil
		layer.sampleBufferRenderer.flush(removingDisplayedImage: true)
	}

	/// Trả về false nếu cần yêu cầu keyframe mới.
	func decode(_ base: UnsafePointer<UInt8>, size: Int) -> Bool {
		lock.lock(); defer { lock.unlock() }

		var vcl = [(Int, Int)]()   // (offset, length) của các NAL chứa ảnh
		var paramsChanged = false

		for (off, len) in splitAnnexB(base, size) where len > 0 {
			let b0 = base[off]
			if hevc {
				let t = Int((b0 >> 1) & 0x3F)
				let d = Data(bytes: base + off, count: len)
				switch t {
				case 32: if vps != d { vps = d; paramsChanged = true }
				case 33: if sps != d { sps = d; paramsChanged = true }
				case 34: if pps != d { pps = d; paramsChanged = true }
				case 0...21: vcl.append((off, len))
				default: break
				}
			} else {
				let t = Int(b0 & 0x1F)
				let d = Data(bytes: base + off, count: len)
				switch t {
				case 7: if sps != d { sps = d; paramsChanged = true }
				case 8: if pps != d { pps = d; paramsChanged = true }
				case 1...5: vcl.append((off, len))
				default: break
				}
			}
		}

		if paramsChanged { rebuildFormat() }
		guard let fd = formatDesc else { return true }   // chưa có SPS/PPS: chờ keyframe
		if vcl.isEmpty { return true }

		// Annex B -> AVCC (độ dài 4 byte)
		var avcc = Data(capacity: size + vcl.count * 4)
		for (off, len) in vcl {
			var be = UInt32(len).bigEndian
			withUnsafeBytes(of: &be) { avcc.append(contentsOf: $0) }
			avcc.append(base + off, count: len)
		}

		guard let sb = makeSampleBuffer(avcc, fd) else { return false }
		let r = layer.sampleBufferRenderer
		if r.status == .failed {
			r.flush()
			return false
		}
		r.enqueue(sb)
		return true
	}

	private func rebuildFormat() {
		var fd: CMVideoFormatDescription?
		var status: OSStatus = -1
		if hevc {
			guard let v = vps, let s = sps, let p = pps else { return }
			status = withParamSets([v, s, p]) { ptrs, sizes in
				CMVideoFormatDescriptionCreateFromHEVCParameterSets(
					allocator: kCFAllocatorDefault, parameterSetCount: 3, parameterSetPointers: ptrs,
					parameterSetSizes: sizes, nalUnitHeaderLength: 4, extensions: nil, formatDescriptionOut: &fd)
			}
		} else {
			guard let s = sps, let p = pps else { return }
			status = withParamSets([s, p]) { ptrs, sizes in
				CMVideoFormatDescriptionCreateFromH264ParameterSets(
					allocator: kCFAllocatorDefault, parameterSetCount: 2, parameterSetPointers: ptrs,
					parameterSetSizes: sizes, nalUnitHeaderLength: 4, formatDescriptionOut: &fd)
			}
		}
		if status == noErr { formatDesc = fd }
	}

	private func withParamSets(_ sets: [Data], _ body: ([UnsafePointer<UInt8>], [Int]) -> OSStatus) -> OSStatus {
		// Giữ bản sao để con trỏ hợp lệ trong suốt lệnh gọi
		let copies = sets.map { d -> UnsafeMutablePointer<UInt8> in
			let p = UnsafeMutablePointer<UInt8>.allocate(capacity: d.count)
			d.copyBytes(to: p, count: d.count)
			return p
		}
		defer { copies.forEach { $0.deallocate() } }
		return body(copies.map { UnsafePointer($0) }, sets.map { $0.count })
	}

	private func makeSampleBuffer(_ data: Data, _ fd: CMVideoFormatDescription) -> CMSampleBuffer? {
		var block: CMBlockBuffer?
		let n = data.count
		guard CMBlockBufferCreateWithMemoryBlock(
			allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: n, blockAllocator: kCFAllocatorDefault,
			customBlockSource: nil, offsetToData: 0, dataLength: n, flags: 0, blockBufferOut: &block) == kCMBlockBufferNoErr,
			let bb = block else { return nil }
		let ok = data.withUnsafeBytes {
			CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: bb, offsetIntoDestination: 0, dataLength: n)
		}
		guard ok == kCMBlockBufferNoErr else { return nil }

		var sample: CMSampleBuffer?
		var sampleSize = n
		guard CMSampleBufferCreateReady(
			allocator: kCFAllocatorDefault, dataBuffer: bb, formatDescription: fd, sampleCount: 1,
			sampleTimingEntryCount: 0, sampleTimingArray: nil, sampleSizeEntryCount: 1,
			sampleSizeArray: &sampleSize, sampleBufferOut: &sample) == noErr, let sb = sample else { return nil }

		if let arr = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: true), CFArrayGetCount(arr) > 0 {
			let dict = unsafeBitCast(CFArrayGetValueAtIndex(arr, 0), to: CFMutableDictionary.self)
			CFDictionarySetValue(dict,
				Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
				Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
		}
		return sb
	}

	/// Tách các NAL unit khỏi dữ liệu Annex B. Trả về (offset, length) không gồm start code.
	private func splitAnnexB(_ p: UnsafePointer<UInt8>, _ size: Int) -> [(Int, Int)] {
		var starts = [(sc: Int, payload: Int)]()
		var i = 0
		while i + 3 <= size {
			if p[i] == 0 && p[i + 1] == 0 && p[i + 2] == 1 {
				starts.append((i, i + 3)); i += 3
			} else { i += 1 }
		}
		var out = [(Int, Int)]()
		for (k, s) in starts.enumerated() {
			var end = (k + 1 < starts.count) ? starts[k + 1].sc : size
			while end > s.payload && p[end - 1] == 0 { end -= 1 }   // bỏ zero đệm / phần start code 4 byte
			out.append((s.payload, end - s.payload))
		}
		return out
	}
}
