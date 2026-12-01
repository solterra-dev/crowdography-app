import AVFoundation
import SwiftUI
import UIKit

/// Shows what the camera sees. Build 27 (Jeff 2026-11-30): tap to focus there, press and hold to hold focus and exposure
/// there, pinch to zoom.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    /// A tap or a press and hold: the spot in the camera's own coordinates (0 to 1), the spot on screen, and whether to hold.
    var onFocus: (CGPoint, CGPoint, Bool) -> Void = { _, _, _ in }
    /// A pinch: how much bigger or smaller since the pinch began; `began` is true at its start.
    var onPinch: (CGFloat, Bool) -> Void = { _, _ in }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    final class Coordinator: NSObject {
        var parent: CameraPreview
        init(_ p: CameraPreview) { parent = p }

        @objc func tap(_ g: UITapGestureRecognizer) { report(g, hold: false) }
        @objc func hold(_ g: UILongPressGestureRecognizer) { if g.state == .began { report(g, hold: true) } }
        @objc func pinch(_ g: UIPinchGestureRecognizer) {
            switch g.state {
            case .began: parent.onPinch(g.scale, true)
            case .changed: parent.onPinch(g.scale, false)
            default: break
            }
        }
        private func report(_ g: UIGestureRecognizer, hold: Bool) {
            guard let v = g.view as? PreviewView else { return }
            let p = g.location(in: v)
            parent.onFocus(v.previewLayer.captureDevicePointConverted(fromLayerPoint: p), p, hold)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.previewLayer.session = session
        v.previewLayer.videoGravity = .resizeAspectFill
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:)))
        let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.hold(_:)))
        hold.minimumPressDuration = 0.6
        tap.require(toFail: hold)
        v.addGestureRecognizer(tap)
        v.addGestureRecognizer(hold)
        v.addGestureRecognizer(UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinch(_:))))
        return v
    }

    func updateUIView(_ uiView: PreviewView, context: Context) { context.coordinator.parent = self }
}
