import Photos
import PhotosUI
import SharpSpatialDemoSupport
import SharpSpatialSDK
import SwiftUI

@main
struct SpatialPolaroidApp: App {
    var body: some Scene {
        WindowGroup { PolaroidView() }
    }
}

struct PolaroidView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var session = DemoSession()
    @State private var camera = Camera()
    @State private var cameraReady = false
    @State private var usingFrontCamera = false
    @State private var switchingCamera = false
    @State private var photoSelection: PhotosPickerItem?
    @State private var importing = false
    @State private var imported = false
    @State private var cameraIssue: String?
    @State private var taking = false
    @State private var exporting = false
    @State private var captured: Data?
    @State private var video: URL?
    @State private var saved = false
    @State private var playerReady = false
    @State private var generationStarted = Date()
    private let ink = PolaroidStyle.ink

    var body: some View {
        GeometryReader { geometry in
            let width = min(max(44, geometry.size.width-40), 460)
            VStack(spacing: 12) {
                HStack {
                    Text("空间拍立得").font(.system(.title, design: .serif, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button { session.showSetup = true } label: {
                        Group {
                            if session.installing {
                                ProgressView().tint(ink)
                            } else {
                                Image(systemName: session.pipelineReady ? "checkmark" : "arrow.down")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(session.pipelineReady ? PolaroidStyle.success : ink)
                            }
                        }
                        .frame(width: 44, height: 44)
                        .background(PolaroidStyle.paper, in: Circle())
                        .overlay { Circle().strokeBorder(PolaroidStyle.hairline) }
                    }.accessibilityLabel("空间模型")
                }
                Spacer(minLength: 0)
                ZStack {
                    if captured == nil {
                        let height = min((width-24)*4/3+24, geometry.size.height*0.64)
                        VStack(spacing: 14) {
                            finder(width: width, height: height)
                            Text(cameraStatus).font(.subheadline)
                                .foregroundStyle(PolaroidStyle.muted)
                                .multilineTextAlignment(.center)
                                .lineLimit(2, reservesSpace: true)
                        }
                        .transition(.opacity)
                    } else {
                        printView(width: width, maxHeight: geometry.size.height*0.63)
                            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                                                            removal: .opacity))
                    }
                }
                Spacer(minLength: 0)
                if let message = session.message, !session.showSetup {
                    HStack(spacing: 8) {
                        Label(message, systemImage: "exclamationmark.circle").font(.subheadline)
                        Spacer(minLength: 0)
                        Button { session.message = nil } label: {
                            Image(systemName: "xmark").frame(width: 44, height: 44)
                        }.accessibilityLabel("关闭提示")
                    }
                    .padding(.leading, 12)
                    .foregroundStyle(PolaroidStyle.error)
                    .background(PolaroidStyle.errorSurface, in: RoundedRectangle(cornerRadius: 12))
                }
                controls
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .background(PolaroidStyle.shell.ignoresSafeArea())
        .foregroundStyle(ink)
        .tint(ink)
        .preferredColorScheme(.light)
        .sharpDemoOverlays(session, inlineErrors: true)
        .task(id: wantsCamera) {
            if wantsCamera {
                await startCamera()
            } else {
                camera.stop()
                cameraReady = false
            }
        }
        .onChange(of: photoSelection) { _, item in
            guard let item, captured == nil, !busy else { return }
            importing = true
            Task { await importPhoto(item) }
        }
        .onChange(of: session.pipelineReady) { _, ready in
            guard ready, let captured, imported, session.photo == nil else { return }
            Task { await session.generate(captured) }
        }
        .onChange(of: session.generating) { _, active in
            if active { generationStarted = Date() }
        }
        .onDisappear { camera.stop() }
    }

    private var wantsCamera: Bool { scenePhase == .active && captured == nil }
    private var busy: Bool { taking || switchingCamera || importing }

    private var cameraStatus: String {
        if importing { return "正在读取照片" }
        if session.installing { return "正在准备空间模型" }
        if !session.pipelineReady { return "拍摄前先安装空间模型" }
        return cameraIssue == nil ? "对准主体，按下快门" : "也可以从相册选一张照片"
    }

    private func finder(width: CGFloat, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            ZStack {
                CameraPreview(session: camera.session, mirrored: usingFrontCamera)
                if let cameraIssue {
                    VStack(spacing: 12) {
                        Image(systemName: "camera.slash").font(.title)
                        Text(cameraIssue).font(.callout).multilineTextAlignment(.center)
                        if cameraAccessDenied {
                            Button("打开设置") {
                                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                            }.buttonStyle(PolaroidButtonStyle())
                        }
                    }.foregroundStyle(.white).padding(16)
                } else if !cameraReady {
                    ProgressView().tint(.white)
                }
            }
            .frame(width: width-24, height: height-24)
            .background(.black)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .padding(12)
        .background(ink, in: RoundedRectangle(cornerRadius: 18))
        .overlay(alignment: .bottom) {
            Capsule().fill(.black.opacity(0.45)).frame(width: width*0.74, height: 3).padding(.bottom, 4)
        }
    }

    private var cameraAccessDenied: Bool { cameraIssue == CameraError.denied.localizedDescription }

    private func printView(width: CGFloat, maxHeight: CGFloat) -> some View {
        let run = session.currentRun
        let paper = PolaroidStyle.paper
        return VStack(alignment: .leading, spacing: 13) {
            if let photo = session.photo {
                let aspect = CGFloat(photo.image.width)/CGFloat(photo.image.height)
                let imageWidth = min(width-24, maxHeight*aspect)
                ZStack {
                    if let result = session.result {
                        SpatialPlayer(scene: result.scene, playIntroduction: !reduceMotion, onInteractionReady: {
                            if session.currentRun == run { playerReady = true }
                        }) { timestamp, fps in
                            session.presented(timestamp, fps: fps, for: run)
                        }.transition(.opacity)
                    } else {
                        Image(decorative: photo.image, scale: 1).resizable()
                            .opacity(session.generating ? 0.55 : 1)
                            .saturation(session.generating ? 0.4 : 1)
                        if session.generating && !reduceMotion { CaptureScan() }
                    }
                }
                .frame(width: imageWidth, height: imageWidth/aspect)
                .background(paper)
                .clipped()
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: session.result != nil)
            } else {
                Rectangle().fill(Color(red: 0.84, green: 0.80, blue: 0.71))
                    .frame(width: min(width-24, maxHeight), height: min(width-24, maxHeight))
            }
            if session.generating {
                TimelineView(.periodic(from: generationStarted, by: 1)) { context in
                    VStack(alignment: .leading, spacing: 6) {
                        let stages: [SharpStage] = [.loading, .inference, .baking]
                        let current = stages.firstIndex { $0 == session.stage }
                        HStack(spacing: 5) {
                            ForEach(stages.indices, id: \.self) { index in
                                Capsule()
                                    .fill(current.map { index <= $0 } == true ? PolaroidStyle.shutter : PolaroidStyle.hairline)
                                    .frame(width: 15, height: 3)
                            }
                        }.accessibilityHidden(true)
                        let elapsed = max(0, Int(context.date.timeIntervalSince(generationStarted)))
                        Text("\(generationPhase) · \(elapsed) 秒")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(PolaroidStyle.muted)
            } else if session.result != nil {
                Text(playerReady || reduceMotion ? "倾斜手机或拖动相纸" : "正在展示空间视角")
                    .font(.system(.subheadline, design: .serif))
                    .foregroundStyle(PolaroidStyle.muted)
            } else {
                Text(session.pipelineReady ? "相纸正在显影" : "先安装空间模型")
                    .font(.system(.subheadline, design: .serif))
                    .foregroundStyle(PolaroidStyle.muted)
            }
        }
        .padding(12)
        .padding(.bottom, 10)
        .background(paper, in: RoundedRectangle(cornerRadius: 14))
        .shadow(color: .black.opacity(0.18), radius: 16, x: 0, y: 9)
    }

    private var generationPhase: String {
        switch session.stage {
        case .loading: "载入空间模型"
        case .inference: "生成空间结构"
        case .baking: "烘焙 16 个深度层"
        default: "相纸正在显影"
        }
    }

    @ViewBuilder private var controls: some View {
        if captured == nil {
            HStack {
                PhotosPicker(selection: $photoSelection, matching: .images, preferredItemEncoding: .current) {
                    controlLabel("相册", icon: "photo.on.rectangle")
                }
                .accessibilityLabel("从相册选照片")
                .disabled(busy)
                .frame(maxWidth: .infinity)

                Button {
                    if session.pipelineReady {
                        Task { await shoot() }
                    } else {
                        session.showSetup = true
                    }
                } label: {
                    ZStack {
                        Circle().strokeBorder(ink, lineWidth: 2).frame(width: 76, height: 76)
                        Circle().fill(PolaroidStyle.shutter).frame(width: 62, height: 62)
                        if taking || importing || session.installing { ProgressView().tint(.white) }
                    }
                }
                .buttonStyle(ShutterStyle())
                .disabled(busy || (session.pipelineReady && !cameraReady))
                .accessibilityLabel(session.pipelineReady ? "快门" : "设置空间模型")

                Button { Task { await switchCamera() } } label: {
                    controlLabel("翻转", icon: "camera.rotate")
                }
                .accessibilityLabel(usingFrontCamera ? "切换到后置摄像头" : "切换到前置摄像头")
                .disabled(busy || !cameraReady || !camera.canSwitch)
                .frame(maxWidth: .infinity)
            }

        } else {
            HStack(spacing: 12) {
                Button(imported ? "返回取景" : "重拍") { retake() }.buttonStyle(PolaroidButtonStyle())
                Spacer()
                if let video, saved {
                    Text("已存入相册").font(.footnote).foregroundStyle(PolaroidStyle.success)
                    ShareLink(item: video) { Label("分享", systemImage: "square.and.arrow.up") }
                        .buttonStyle(PolaroidButtonStyle(primary: true))
                } else if session.result != nil {
                    Button(exporting ? "正在保存…" : imported ? "保存短片" : "保存原图和短片") { Task { await save() } }
                        .buttonStyle(PolaroidButtonStyle(primary: true))
                        .disabled(exporting)
                } else if !session.pipelineReady {
                    Button("设置空间模型") { session.showSetup = true }.buttonStyle(PolaroidButtonStyle(primary: true))
                } else if !session.generating, let captured {
                    Button("重新生成") { Task { await session.generate(captured) } }
                        .buttonStyle(PolaroidButtonStyle(primary: true))
                }
            }.disabled(taking || session.generating || exporting)
        }
    }

    private func controlLabel(_ title: String, icon: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: icon).font(.title2)
            Text(title).font(.caption)
        }
        .frame(minWidth: 64, minHeight: 64)
        .contentShape(Rectangle())
    }

    private func switchCamera() async {
        guard !busy, cameraReady else { return }
        switchingCamera = true
        defer { switchingCamera = false }
        do {
            usingFrontCamera = try await camera.flip()
        } catch {
            cameraReady = false
            if wantsCamera { await startCamera() }
            session.message = error.localizedDescription
        }
    }

    private func importPhoto(_ item: PhotosPickerItem) async {
        defer {
            photoSelection = nil
            importing = false
        }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { throw SharpError.image }
            presentPhoto(data, imported: true)
            if session.pipelineReady {
                await session.generate(data)
            } else {
                session.showSetup = true
            }
        } catch {
            session.message = error.localizedDescription
        }
    }

    private func presentPhoto(_ data: Data, imported: Bool) {
        self.imported = imported
        playerReady = false
        withAnimation(reduceMotion ? nil : .spring(response: 0.48, dampingFraction: 0.78)) { captured = data }
    }

    private func startCamera() async {
        cameraIssue = nil
        do {
            let front = try await camera.start()
            if !Task.isCancelled {
                usingFrontCamera = front
                cameraReady = true
            }
        } catch {
            if !Task.isCancelled { cameraIssue = error.localizedDescription }
        }
    }

    private func shoot() async {
        guard !busy, cameraReady else { return }
        taking = true
        defer { taking = false }
        do {
            let data = try await camera.capture()
            presentPhoto(data, imported: false)
            await session.generate(data)
        } catch {
            session.message = error.localizedDescription
        }
    }

    private func retake() {
        session.reset()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { captured = nil }
        saved = false
        playerReady = false
        if let video { try? FileManager.default.removeItem(at: video) }
        video = nil
    }

    private func save() async {
        guard !exporting, let scene = session.result?.scene, let captured else { return }
        exporting = true
        defer { exporting = false }
        do {
            let authorization = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard authorization == .authorized || authorization == .limited else {
                session.message = "请在设置中允许将照片和视频添加到相册。"
                return
            }
            let url: URL
            if let video {
                url = video
            } else {
                url = FileManager.default.temporaryDirectory.appendingPathComponent("Spatial-\(UUID().uuidString).mp4")
                try await SpatialVideo.export(scene, to: url, photo: session.photo)
                video = url
            }
            let originalToSave = imported ? nil : captured
            try await PHPhotoLibrary.shared().performChanges {
                if let originalToSave {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, data: originalToSave, options: nil)
                }
                PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: nil)
            }
            saved = true
        } catch {
            session.message = error.localizedDescription
        }
    }
}


private struct ShutterStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct CaptureScan: View {
    @State private var start = Date()

    var body: some View {
        GeometryReader { geometry in
            TimelineView(.animation) { context in
                let elapsed = max(0, context.date.timeIntervalSince(start))
                let phase = elapsed.truncatingRemainder(dividingBy: 1.25) / 1.25
                let width = max(26, geometry.size.width * 0.19)
                LinearGradient(colors: [.clear, .cyan.opacity(0.48), .white.opacity(0.78),
                                        .pink.opacity(0.5), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: width, height: geometry.size.height * 1.35)
                    .rotationEffect(.degrees(15))
                    .offset(x: (geometry.size.width + 3 * width) * phase - 1.5 * width,
                            y: -geometry.size.height * 0.175)
                    .blendMode(.screen)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
