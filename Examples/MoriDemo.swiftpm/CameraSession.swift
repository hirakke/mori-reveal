import AVFoundation
import ImageIO
import UIKit

/// Front-camera capture for the booth: delivers raw video frames (with the orientation that makes
/// them upright for MoriKit) and still photos.
///
/// Everything here is plain AVFoundation; MoriKit only ever sees the `CVPixelBuffer` plus a
/// `CGImagePropertyOrientation`.
final class CameraSession: NSObject, @unchecked Sendable {

    /// A frame and the orientation that makes it upright (mirrored, like a selfie preview).
    struct Frame: @unchecked Sendable {
        let pixelBuffer: CVPixelBuffer
        let orientation: CGImagePropertyOrientation
    }

    /// True when this device has a front camera. False in the Simulator.
    static var isAvailable: Bool {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) != nil
    }

    var onFrame: (@Sendable (Frame) -> Void)?

    private let session = AVCaptureSession()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let photoOutput = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "camera.session")
    private let frameQueue = DispatchQueue(label: "camera.frames")
    private let lock = NSLock()
    private var deviceOrientation: UIDeviceOrientation = .portrait
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var photoContinuation: CheckedContinuation<Data?, Never>?
    private var isConfigured = false

    // MARK: Lifecycle

    /// Asks for permission if needed, then starts the session. Returns false if the camera cannot be used.
    func start() async -> Bool {
        guard await Self.requestAccess() else { return false }
        return await withCheckedContinuation { cont in
            sessionQueue.async {
                guard self.configureIfNeeded() else { cont.resume(returning: false); return }
                if !self.session.isRunning { self.session.startRunning() }
                cont.resume(returning: true)
            }
        }
    }

    func stop() {
        sessionQueue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    /// Call from the main thread whenever the device orientation may have changed.
    func updateOrientation(_ o: UIDeviceOrientation) {
        guard o.isPortrait || o.isLandscape else { return }
        lock.lock(); deviceOrientation = o; lock.unlock()
    }

    private static func requestAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video)
        default: return false
        }
    }

    private func configureIfNeeded() -> Bool {
        if isConfigured { return true }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        guard session.canAddInput(input), session.canAddOutput(videoOutput), session.canAddOutput(photoOutput) else { return false }
        session.addInput(input)
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: frameQueue)
        session.addOutput(videoOutput)
        session.addOutput(photoOutput)
        rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        isConfigured = true
        return true
    }

    // MARK: Photo

    /// Captures a full-resolution photo and returns its encoded data (EXIF orientation set so the
    /// photo is upright, but not mirrored).
    func capturePhoto() async -> Data? {
        await withCheckedContinuation { cont in
            sessionQueue.async {
                guard self.session.isRunning, self.photoContinuation == nil else { cont.resume(returning: nil); return }
                self.photoContinuation = cont
                if let angle = self.rotationCoordinator?.videoRotationAngleForHorizonLevelCapture,
                   let connection = self.photoOutput.connection(with: .video),
                   connection.isVideoRotationAngleSupported(angle) {
                    connection.videoRotationAngle = angle
                }
                self.photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
            }
        }
    }

    /// Orientation that makes a front-camera buffer upright and mirrored like a selfie preview.
    private func frameOrientation() -> CGImagePropertyOrientation {
        lock.lock(); defer { lock.unlock() }
        switch deviceOrientation {
        case .portraitUpsideDown: return .rightMirrored
        case .landscapeLeft: return .downMirrored
        case .landscapeRight: return .upMirrored
        default: return .leftMirrored
        }
    }
}

extension CameraSession: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        onFrame?(Frame(pixelBuffer: pb, orientation: frameOrientation()))
    }
}

extension CameraSession: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        sessionQueue.async {
            self.photoContinuation?.resume(returning: data)
            self.photoContinuation = nil
        }
    }
}
