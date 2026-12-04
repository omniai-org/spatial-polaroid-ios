import AVFoundation
import SwiftUI

enum CameraError: LocalizedError {
    case denied, unavailable, switchUnavailable, capture
    var errorDescription: String? {
        switch self {
        case .denied: return "请在设置中允许访问相机。"
        case .unavailable: return "当前设备没有可用的相机。"
        case .switchUnavailable: return "无法切换摄像头。"
        case .capture: return "未能取得拍摄的照片。"
        }
    }
}

final class Camera: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "org.sharpspatial.camera")
    private var input: AVCaptureDeviceInput?
    private var pending: (id: Int64, continuation: CheckedContinuation<Data, Error>)?
    private var processedPhoto: Result<Data, Error>?

    var canSwitch: Bool {
        device(at: .front) != nil && device(at: .back) != nil
    }

    func start() async throws -> Bool {
        let authorized: Bool
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: authorized = true
        case .notDetermined: authorized = await AVCaptureDevice.requestAccess(for: .video)
        default: authorized = false
        }
        guard authorized else { throw CameraError.denied }
        try Task.checkCancellation()
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    try self.configure()
                    if !self.session.isRunning { self.session.startRunning() }
                    guard self.session.isRunning else { throw CameraError.unavailable }
                    continuation.resume(returning: self.input?.device.position == .front)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func stop() {
        queue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    private func device(at position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
    }

    private func configure() throws {
        guard input == nil else { return }
        guard let device = device(at: .back) ?? device(at: .front) else {
            throw CameraError.unavailable
        }
        let input = try AVCaptureDeviceInput(device: device)
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        guard session.canAddInput(input) else { throw CameraError.unavailable }
        session.addInput(input)
        guard session.canAddOutput(output) else {
            session.removeInput(input)
            throw CameraError.unavailable
        }
        session.addOutput(output)
        self.input = input
    }

    func flip() async throws -> Bool {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    continuation.resume(returning: try self.replaceInput())
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func replaceInput() throws -> Bool {
        guard session.isRunning, pending == nil, let previous = input else { throw CameraError.switchUnavailable }
        let position: AVCaptureDevice.Position = previous.device.position == .front ? .back : .front
        guard let target = device(at: position) else { throw CameraError.switchUnavailable }
        let replacement = try AVCaptureDeviceInput(device: target)
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.removeInput(previous)
        guard session.canAddInput(replacement) else {
            if session.canAddInput(previous) {
                session.addInput(previous)
            } else {
                // A subsequent start can configure the session again.
                session.removeOutput(output)
                input = nil
            }
            throw CameraError.switchUnavailable
        }
        session.addInput(replacement)
        input = replacement
        return position == .front
    }

    func capture() async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                guard self.session.isRunning, let input = self.input, self.pending == nil,
                      let connection = self.output.connection(with: .video) else {
                    continuation.resume(throwing: CameraError.capture)
                    return
                }
                orient(connection, mirrored: input.device.position == .front)
                let settings = AVCapturePhotoSettings()
                self.processedPhoto = nil
                self.pending = (settings.uniqueID, continuation)
                self.output.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let id = photo.resolvedSettings.uniqueID
        let data = error == nil ? photo.fileDataRepresentation() : nil
        queue.async {
            guard self.pending?.id == id else { return }
            if let error { self.processedPhoto = .failure(error) }
            else if let data { self.processedPhoto = .success(data) }
            else { self.processedPhoto = .failure(CameraError.capture) }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
                     error: Error?) {
        let id = resolvedSettings.uniqueID
        queue.async {
            guard let pending = self.pending, pending.id == id else { return }
            let result = error.map { Result<Data, Error>.failure($0) } ?? self.processedPhoto ?? .failure(CameraError.capture)
            self.pending = nil
            self.processedPhoto = nil
            pending.continuation.resume(with: result)
        }
    }
}

private func orient(_ connection: AVCaptureConnection, mirrored: Bool) {
    if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
    if connection.isVideoMirroringSupported {
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = mirrored
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let mirrored: Bool

    func makeUIView(context: Context) -> Preview {
        let view = Preview()
        view.preview.session = session
        view.preview.videoGravity = .resizeAspectFill
        view.mirrored = mirrored
        view.applyOrientation()
        return view
    }
    func updateUIView(_ view: Preview, context: Context) {
        view.mirrored = mirrored
        view.applyOrientation()
    }

    final class Preview: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        var mirrored = false

        override func layoutSubviews() {
            super.layoutSubviews()
            applyOrientation()
        }

        func applyOrientation() {
            if let connection = preview.connection { orient(connection, mirrored: mirrored) }
        }
    }
}
