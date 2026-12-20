import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

// MARK: - Camera manager (capture + live barcode detection)

final class CameraManager: NSObject, ObservableObject,
                           AVCapturePhotoCaptureDelegate,
                           AVCaptureMetadataOutputObjectsDelegate {
    @Published var permissionDenied = false
    @Published var hasCamera = true
    @Published var torchOn = false
    @Published var isRunning = false

    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let metadataOutput = AVCaptureMetadataOutput()
    private var device: AVCaptureDevice?
    private let sessionQueue = DispatchQueue(label: "laqta.camera.session")
    private var isConfigured = false
    private var lastBarcode: String?
    private var lastBarcodeDate = Date.distantPast

    var onPhoto: ((UIImage) -> Void)?
    var onBarcode: ((String) -> Void)?

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.configureAndRun()
                    } else {
                        self?.permissionDenied = true
                    }
                }
            }
        default:
            permissionDenied = true
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
            DispatchQueue.main.async { self.isRunning = false }
        }
    }

    private func configureAndRun() {
        // Read the @Published flag on the caller's (main) thread before
        // hopping to the session queue.
        let cameraAvailable = hasCamera
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                self.configureSession()
            }
            if cameraAvailable && !self.session.isRunning {
                self.session.startRunning()
            }
            DispatchQueue.main.async { self.isRunning = self.session.isRunning }
        }
    }

    private func configureSession() {
        session.beginConfiguration()
        // 1080p is plenty for product identification and far lighter
        // than full-resolution photo capture on device.
        session.sessionPreset = session.canSetSessionPreset(.hd1920x1080) ? .hd1920x1080 : .photo
        defer {
            session.commitConfiguration()
            isConfigured = true
        }
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: camera),
              session.canAddInput(input)
        else {
            DispatchQueue.main.async { self.hasCamera = false }
            return
        }
        device = camera
        session.addInput(input)
        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
        }
        if session.canAddOutput(metadataOutput) {
            session.addOutput(metadataOutput)
            metadataOutput.setMetadataObjectsDelegate(self, queue: .main)
            let wanted: [AVMetadataObject.ObjectType] = [.ean13, .ean8, .upce, .code128, .qr]
            metadataOutput.metadataObjectTypes = wanted.filter {
                metadataOutput.availableMetadataObjectTypes.contains($0)
            }
        }
    }

    func toggleTorch() {
        guard let device, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = torchOn ? .off : .on
            device.unlockForConfiguration()
            torchOn.toggle()
            Haptics.tap()
        } catch {
            // Torch unavailable; ignore.
        }
    }

    func capturePhoto() {
        let settings = AVCapturePhotoSettings()
        if photoOutput.supportedFlashModes.contains(.on) {
            settings.flashMode = torchOn ? .on : .off
        }
        photoOutput.capturePhoto(with: settings, delegate: self)
        Haptics.tap()
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        guard error == nil,
              let data = photo.fileDataRepresentation(),
              let image = UIImage(data: data)
        else { return }
        DispatchQueue.main.async { [weak self] in
            self?.onPhoto?(image)
        }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = object.stringValue, !value.isEmpty
        else { return }
        // Debounce repeated reads of the same code.
        if value == lastBarcode, Date().timeIntervalSince(lastBarcodeDate) < 4 { return }
        lastBarcode = value
        lastBarcodeDate = Date()
        Haptics.success()
        onBarcode?(value)
    }
}

// MARK: - Preview

final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

    override func layoutSubviews() {
        super.layoutSubviews()
        previewLayer.frame = bounds
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.previewLayer.frame = uiView.bounds
    }
}

// MARK: - Photo picker

struct PhotoPicker: UIViewControllerRepresentable {
    var onPick: (UIImage) -> Void
    // Not private: the nested Coordinator calls parent.dismiss().
    @Environment(\.dismiss) var dismiss

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PhotoPicker
        init(parent: PhotoPicker) { self.parent = parent }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.dismiss()
            guard let provider = results.first?.itemProvider,
                  provider.canLoadObject(ofClass: UIImage.self)
            else { return }
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                guard let image = object as? UIImage else { return }
                DispatchQueue.main.async { self.parent.onPick(image) }
            }
        }
    }
}

// MARK: - Interactive crop

struct CropView: View {
    let image: UIImage
    var onConfirm: (UIImage) -> Void
    var onUseFullImage: () -> Void
    var onCancel: () -> Void = {}

    /// Crop rectangle normalized to the displayed image (0...1).
    @State private var crop = CGRect(x: 0.15, y: 0.22, width: 0.70, height: 0.50)
    @State private var dragStart: CGRect?
    @State private var resizeStart: CGRect?

    var body: some View {
        VStack(spacing: 16) {
            cropHeader

            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .overlay {
                    GeometryReader { geo in
                        let displayed = CGRect(origin: .zero, size: geo.size)
                        ZStack(alignment: .topLeading) {
                            dimOverlay(size: geo.size, displayed: displayed)
                            cropBorder(displayed: displayed)
                            resizeHandle(displayed: displayed)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            actionButtons
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
    }

    private var cropHeader: some View {
        VStack(spacing: 4) {
            Text("حدّد المنتج")
                .font(.title3.bold())
                .foregroundColor(.white)
            Text("اسحب الإطار لتحريكه، واسحب الزاوية لتغيير حجمه")
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.7))
        }
        .padding(.top, 12)
    }

    private func dimOverlay(size: CGSize, displayed: CGRect) -> some View {
        // Dim everything outside the crop rectangle.
        Path { path in
            path.addRect(CGRect(origin: .zero, size: size))
            path.addRect(cropRect(in: displayed))
        }
        .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
        .allowsHitTesting(false)
    }

    private var actionButtons: some View {
        HStack(spacing: 12) {
            CropActionButton(title: "إلغاء", isPrimary: false) {
                onCancel()
            }
            CropActionButton(title: "الصورة كاملة", isPrimary: false) {
                onUseFullImage()
            }
            CropActionButton(title: "قص وابحث", isPrimary: true) {
                Haptics.success()
                onConfirm(croppedImage())
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }

    private func displayedRect(in size: CGSize) -> CGRect {
        let imageAspect = image.size.width / max(image.size.height, 1)
        let containerAspect = size.width / max(size.height, 1)
        if imageAspect > containerAspect {
            let height = size.width / imageAspect
            return CGRect(x: 0, y: (size.height - height) / 2, width: size.width, height: height)
        } else {
            let width = size.height * imageAspect
            return CGRect(x: (size.width - width) / 2, y: 0, width: width, height: size.height)
        }
    }

    private func cropRect(in displayed: CGRect) -> CGRect {
        CGRect(x: displayed.minX + crop.minX * displayed.width,
               y: displayed.minY + crop.minY * displayed.height,
               width: crop.width * displayed.width,
               height: crop.height * displayed.height)
    }

    private func cropBorder(displayed: CGRect) -> some View {
        let rect = cropRect(in: displayed)
        return RoundedRectangle(cornerRadius: 6)
            .stroke(Color.white, lineWidth: 2.5)
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
            .gesture(
                DragGesture()
                    .onChanged { value in
                        if dragStart == nil { dragStart = crop }
                        guard let start = dragStart else { return }
                        let dx = value.translation.width / displayed.width
                        let dy = value.translation.height / displayed.height
                        crop.origin.x = min(max(start.origin.x + dx, 0), 1 - crop.width)
                        crop.origin.y = min(max(start.origin.y + dy, 0), 1 - crop.height)
                    }
                    .onEnded { _ in dragStart = nil }
            )
    }

    private func resizeHandle(displayed: CGRect) -> some View {
        let rect = cropRect(in: displayed)
        return Circle()
            .fill(Theme.pink)
            .overlay(Circle().stroke(Color.white, lineWidth: 2.5))
            .frame(width: 34, height: 34)
            .position(x: rect.maxX, y: rect.maxY)
            .gesture(
                DragGesture()
                    .onChanged { value in
                        if resizeStart == nil { resizeStart = crop }
                        guard let start = resizeStart else { return }
                        let dw = value.translation.width / displayed.width
                        let dh = value.translation.height / displayed.height
                        crop.size.width = min(max(start.width + dw, 0.15), 1 - crop.minX)
                        crop.size.height = min(max(start.height + dh, 0.15), 1 - crop.minY)
                    }
                    .onEnded { _ in resizeStart = nil }
            )
    }

    private func croppedImage() -> UIImage {
        // Redraw upright first so orientation is baked in.
        let upright: UIImage
        if image.imageOrientation == .up {
            upright = image
        } else {
            let renderer = UIGraphicsImageRenderer(size: image.size)
            upright = renderer.image { _ in
                image.draw(in: CGRect(origin: .zero, size: image.size))
            }
        }
        guard let cgImage = upright.cgImage else { return upright }
        let pixelWidth = CGFloat(cgImage.width)
        let pixelHeight = CGFloat(cgImage.height)
        let pixelRect = CGRect(x: crop.minX * pixelWidth,
                               y: crop.minY * pixelHeight,
                               width: crop.width * pixelWidth,
                               height: crop.height * pixelHeight)
        guard let cropped = cgImage.cropping(to: pixelRect) else { return upright }
        return UIImage(cgImage: cropped, scale: upright.scale, orientation: .up)
    }
}

private struct CropActionButton: View {
    let title: String
    let isPrimary: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            label
        }
    }

    @ViewBuilder
    private var label: some View {
        let text = Text(title)
            .font(.headline)
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        if isPrimary {
            text.background(Theme.brandGradient, in: RoundedRectangle(cornerRadius: 14))
        } else {
            text.background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

/// Identifiable wrapper so the crop cover is item-driven: the cover can
/// never present with a missing image (which showed a black screen).
struct PendingImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

// MARK: - Tab 1: Lens search

struct LensSearchView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var saved: SavedStore
    @EnvironmentObject private var history: HistoryStore

    @StateObject private var camera = CameraManager()
    @StateObject private var session = SearchSession()

    @State private var showPicker = false
    @State private var pendingImage: PendingImage?
    @State private var showResults = false
    @State private var manualQuery = ""

    /// Bake orientation in and downscale so the crop screen never has to
    /// render a full-resolution capture.
    static func normalized(_ image: UIImage) -> UIImage {
        let maxDimension: CGFloat = 1600
        let longest = max(image.size.width, image.size.height)
        let scale = longest > maxDimension ? maxDimension / longest : 1
        let target = CGSize(width: image.size.width * scale,
                            height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: target)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    var body: some View {
        Group {
            if let pendingImage {
                CropView(image: pendingImage.image,
                         onConfirm: { cropped in
                             self.pendingImage = nil
                             startSearch(image: cropped, barcode: nil, text: nil)
                         },
                         onUseFullImage: {
                             let full = pendingImage.image
                             self.pendingImage = nil
                             startSearch(image: full, barcode: nil, text: nil)
                         },
                         onCancel: {
                             self.pendingImage = nil
                             camera.start()
                         })
            } else {
                cameraScreen
            }
        }
        .onAppear {
            camera.onPhoto = { image in
                // Go straight to search with the full photo. The crop
                // screen rendered black on device across three layouts,
                // so it is bypassed until it can be debugged on hardware.
                startSearch(image: image, barcode: nil, text: nil)
            }
            camera.onBarcode = { code in
                guard !showResults, pendingImage == nil else { return }
                startSearch(image: nil, barcode: code, text: nil)
            }
            camera.start()
        }
        .onDisappear { camera.stop() }
        .sheet(isPresented: $showPicker, onDismiss: { camera.start() }) {
            PhotoPicker { image in
                startSearch(image: image, barcode: nil, text: nil)
            }
        }
        .sheet(isPresented: $showResults, onDismiss: { camera.start() }) {
            ResultsView(session: session)
                .environmentObject(settings)
                .environmentObject(saved)
                .environmentObject(history)
        }
    }

    private var cameraScreen: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if camera.permissionDenied {
                deniedState
            } else if !camera.hasCamera {
                noCameraState
            } else {
                CameraPreview(session: camera.session)
                    .ignoresSafeArea()
                viewfinderFrame
            }

            VStack {
                topBar
                Spacer()
                bottomControls
            }
        }
    }

    private var topBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("لقطة")
                    .font(.largeTitle.bold())
                    .foregroundColor(.white)
                Text("صوّر أي منتج وقارن سعره")
                    .font(.subheadline)
                    .foregroundColor(.white.opacity(0.8))
            }
            Spacer()
            if settings.demoMode { DemoBadge() }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }

    private var viewfinderFrame: some View {
        RoundedRectangle(cornerRadius: 24)
            .stroke(Color.white.opacity(0.85), lineWidth: 2)
            .frame(width: 260, height: 260)
            .overlay(alignment: .bottom) {
                Text("وجّه الكاميرا لمنتج أو باركود")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.45), in: Capsule())
                    .offset(y: 44)
            }
            .allowsHitTesting(false)
    }

    private var bottomControls: some View {
        VStack(spacing: 16) {
            ManualSearchBar(query: $manualQuery, onSubmit: submitManual)
            captureRow
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 24)
    }

    private var captureRow: some View {
        HStack(spacing: 36) {
            CameraControlButton(icon: "photo.on.rectangle", label: "المكتبة") {
                Haptics.tap()
                showPicker = true
            }
            CaptureButton(enabled: camera.hasCamera && !camera.permissionDenied) {
                camera.capturePhoto()
            }
            CameraControlButton(icon: camera.torchOn ? "bolt.fill" : "bolt.slash.fill",
                                label: "الفلاش") {
                camera.toggleTorch()
            }
        }
    }

    private var deniedState: some View {
        CameraMessageView(
            icon: "camera.fill.badge.ellipsis",
            title: "الكاميرا غير مفعّلة",
            message: "فعّل إذن الكاميرا من الإعدادات لتصوير المنتجات ومسح الباركود، أو استخدم البحث بالاسم أو مكتبة الصور.",
            buttonTitle: "فتح الإعدادات"
        ) {
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        }
    }

    private var noCameraState: some View {
        CameraMessageView(
            icon: "camera.viewfinder",
            title: "لا توجد كاميرا متاحة",
            message: "اختر صورة من المكتبة أو ابحث بالاسم لمقارنة الأسعار.",
            buttonTitle: nil,
            buttonAction: nil
        )
    }

    private func submitManual() {
        let query = manualQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        Haptics.tap()
        startSearch(image: nil, barcode: nil, text: query)
    }

    private func startSearch(image: UIImage?, barcode: String?, text: String?) {
        session.start(image: image, barcode: barcode, textQuery: text,
                      config: settings.makeConfig(), history: history)
        showResults = true
    }
}

// MARK: - Lens search components

private struct ManualSearchBar: View {
    @Binding var query: String
    var onSubmit: () -> Void

    private var isEmpty: Bool {
        query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        HStack(spacing: 10) {
            TextField("أو ابحث بالاسم… مثال: Sony WH-1000XM5", text: $query)
                .textFieldStyle(.plain)
                .foregroundColor(.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                .submitLabel(.search)
                .onSubmit(onSubmit)
            searchButton
        }
    }

    private var searchButton: some View {
        Button(action: onSubmit) {
            Image(systemName: "magnifyingglass")
                .font(.headline)
                .foregroundColor(.white)
                .frame(width: 48, height: 48)
                .background(Theme.brandGradient, in: RoundedRectangle(cornerRadius: 14))
        }
        .disabled(isEmpty)
        .opacity(isEmpty ? 0.5 : 1)
    }
}

private struct CaptureButton: View {
    let enabled: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().stroke(Color.white, lineWidth: 4).frame(width: 78, height: 78)
                Circle().fill(Theme.brandGradient).frame(width: 64, height: 64)
                Image(systemName: "camera.fill")
                    .font(.title3)
                    .foregroundColor(.white)
            }
        }
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }
}

private struct CameraControlButton: View {
    let icon: String
    let label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundColor(.white)
                    .frame(width: 54, height: 54)
                    .background(Color.white.opacity(0.18), in: Circle())
                Text(label)
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(.white.opacity(0.9))
            }
        }
    }
}

private struct CameraMessageView: View {
    let icon: String
    let title: String
    let message: String
    let buttonTitle: String?
    var buttonAction: (() -> Void)?

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 52))
                .foregroundColor(.white.opacity(0.85))
            Text(title)
                .font(.title3.bold())
                .foregroundColor(.white)
            Text(message)
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundColor(.white.opacity(0.75))
                .padding(.horizontal, 36)
            actionButton
        }
        .padding(.bottom, 140)
    }

    @ViewBuilder
    private var actionButton: some View {
        if let buttonTitle, let buttonAction {
            Button(action: buttonAction) {
                Text(buttonTitle)
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding(.horizontal, 26)
                    .padding(.vertical, 12)
                    .background(Theme.brandGradient, in: Capsule())
            }
        }
    }
}
