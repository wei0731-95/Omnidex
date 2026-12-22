// AVCaptureSession 的 start/stopRunning 本來就該在背景佇列呼叫（Apple 文件），只是 SDK 還沒標成 Sendable
@preconcurrency import AVFoundation
import SwiftUI

/// 自訂相機：AVCaptureSession + 拍照。模擬器沒有相機時 `isAvailable` 為 false。
@MainActor
@Observable
final class CameraController: NSObject {
    enum Status { case unknown, ready, denied, unavailable }

    private(set) var status: Status = .unknown
    nonisolated let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private var continuation: CheckedContinuation<Data?, Never>?
    private let queue = DispatchQueue(label: "omnidex.camera")
    private var configured = false

    var isAvailable: Bool { status == .ready }

    func start() async {
        guard AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil else {
            status = .unavailable
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else { status = .denied; return }
        default:
            status = .denied
            return
        }
        if !configured { configure() }
        let session = session
        queue.async { if !session.isRunning { session.startRunning() } }
        status = .ready
    }

    func stop() {
        let session = session
        queue.async { if session.isRunning { session.stopRunning() } }
    }

    private func configure() {
        session.beginConfiguration()
        session.sessionPreset = .photo
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
           let input = try? AVCaptureDeviceInput(device: device),
           session.canAddInput(input) {
            session.addInput(input)
        }
        if session.canAddOutput(output) {
            session.addOutput(output)
            output.maxPhotoQualityPrioritization = .balanced
        }
        session.commitConfiguration()
        configured = true
    }

    /// 回傳壓縮過的照片檔（不在這裡解碼，交給捕捉流程在背景縮小）
    func capture() async -> Data? {
        guard status == .ready else { return nil }
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            let settings = AVCapturePhotoSettings()
            // 物靈只需要辨識物品，不需要最高畫質：選速度優先，按下快門幾乎馬上拿到照片
            settings.photoQualityPrioritization = .speed
            output.capturePhoto(with: settings, delegate: self)
        }
    }

    fileprivate func finish(_ data: Data?) {
        continuation?.resume(returning: data)
        continuation = nil
    }
}

extension CameraController: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = photo.fileDataRepresentation()
        Task { @MainActor in self.finish(data) }
    }
}

/// 相機預覽
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}
