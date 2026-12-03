import SwiftUI
import PhotosUI
import Vision
import UIKit

@main
struct PortraitAnimatorApp: App {
    var body: some Scene {
        WindowGroup { ContentView().preferredColorScheme(.dark) }
    }
}

struct EyeData {
    var points: [CGPoint]
    var rect: CGRect
    var skin: Color
}

enum FaceAnalyzer {
    static func analyze(_ image: UIImage) async -> [EyeData] {
        guard let cg = image.cgImage else { return [] }
        return await Task.detached(priority: .userInitiated) {
            let request = VNDetectFaceLandmarksRequest()
            try? VNImageRequestHandler(cgImage: cg).perform([request])
            guard let face = request.results?.max(by: {
                $0.boundingBox.width < $1.boundingBox.width
            }) else { return [] }

            let width = CGFloat(cg.width)
            let height = CGFloat(cg.height)
            var output: [EyeData] = []
            for eye in [face.landmarks?.leftEye, face.landmarks?.rightEye] {
                guard let eye else { continue }
                let bounds = face.boundingBox
                let points = eye.normalizedPoints.map {
                    CGPoint(x: bounds.minX + $0.x * bounds.width,
                            y: 1 - (bounds.minY + $0.y * bounds.height))
                }
                guard let minX = points.map(\.x).min(),
                      let maxX = points.map(\.x).max(),
                      let minY = points.map(\.y).min(),
                      let maxY = points.map(\.y).max() else { continue }
                let rect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
                let sampleX = rect.midX * width
                let sampleY = min(height - 3, (rect.maxY + rect.height * 0.9) * height)
                output.append(EyeData(points: points, rect: rect,
                                      skin: averageColor(cg, x: sampleX, y: sampleY)))
            }
            return output
        }.value
    }

    private static func averageColor(_ cg: CGImage, x: CGFloat, y: CGFloat) -> Color {
        let cropRect = CGRect(x: max(0, x - 4), y: max(0, y - 4), width: 8, height: 8)
            .intersection(CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        guard !cropRect.isNull, let crop = cg.cropping(to: cropRect) else {
            return Color(red: 0.85, green: 0.7, blue: 0.6)
        }
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: 1, height: 1,
                bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            context.interpolationQuality = .medium
            context.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return Color(red: Double(pixel[0]) / 255, green: Double(pixel[1]) / 255,
                     blue: Double(pixel[2]) / 255)
    }
}

@MainActor
final class AnimationEngine: ObservableObject {
    @Published var yaw: Double = 0
    @Published var pitch: Double = 0
    @Published var blink: Double = 0
    @Published var isPlaying = false
    private var task: Task<Void, Never>?

    func toggle() { isPlaying ? stop() : start() }
    func start() {
        guard !isPlaying else { return }
        isPlaying = true
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.cycle()
            }
        }
    }
    func stop() {
        task?.cancel()
        task = nil
        isPlaying = false
        withAnimation(.easeInOut(duration: 0.6)) { yaw = 0; pitch = 0; blink = 0 }
    }
    private func move(yaw newYaw: Double? = nil, pitch newPitch: Double? = nil,
                      duration: Double) async {
        withAnimation(.easeInOut(duration: duration)) {
            if let newYaw { yaw = newYaw }
            if let newPitch { pitch = newPitch }
        }
        try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
    }
    private func blinkSequence() async {
        for _ in 0..<Int.random(in: 8...10) {
            if Task.isCancelled { return }
            withAnimation(.easeInOut(duration: 0.18)) { blink = 1 }
            try? await Task.sleep(nanoseconds: 180_000_000)
            withAnimation(.easeInOut(duration: 0.2)) { blink = 0 }
            try? await Task.sleep(nanoseconds: 900_000_000)
        }
    }
    private func cycle() async {
        await move(yaw: -22, duration: 2.5)
        await move(yaw: 0, duration: 2.5)
        await blinkSequence()
        if Task.isCancelled { return }
        await move(yaw: 22, duration: 2.5)
        await move(yaw: 0, duration: 2.5)
        await blinkSequence()
        if Task.isCancelled { return }
        await move(pitch: 14, duration: 2.0)
        await move(pitch: 0, duration: 2.0)
        if Task.isCancelled { return }
        await move(pitch: -14, duration: 2.0)
        await move(pitch: 0, duration: 2.0)
    }
}

struct PortraitView: View {
    let image: UIImage
    let eyes: [EyeData]
    @ObservedObject var engine: AnimationEngine
    var body: some View {
        Image(uiImage: image)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .overlay {
                GeometryReader { geometry in
                    let size = geometry.size
                    ForEach(eyes.indices, id: \.self) { index in
                        let eye = eyes[index]
                        Path { path in
                            for (pointIndex, point) in eye.points.enumerated() {
                                let mapped = CGPoint(x: point.x * size.width, y: point.y * size.height)
                                if pointIndex == 0 { path.move(to: mapped) }
                                else { path.addLine(to: mapped) }
                            }
                            path.closeSubpath()
                        }
                        .fill(eye.skin)
                        .mask {
                            Path { path in
                                path.addRect(CGRect(
                                    x: (eye.rect.minX - 0.01) * size.width,
                                    y: (eye.rect.minY - 0.01) * size.height,
                                    width: (eye.rect.width + 0.02) * size.width,
                                    height: (eye.rect.height + 0.02) * size.height * engine.blink
                                ))
                            }
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .shadow(color: .black.opacity(0.35), radius: 18 + abs(engine.yaw) * 0.4,
                    x: -engine.yaw * 0.8, y: 10 + engine.pitch * -0.5)
            .rotation3DEffect(.degrees(engine.yaw), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .rotation3DEffect(.degrees(-engine.pitch), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
            .offset(x: engine.yaw * 0.6, y: -engine.pitch * 0.6)
    }
}

struct ContentView: View {
    @StateObject private var engine = AnimationEngine()
    @State private var pickerItem: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var eyes: [EyeData] = []
    @State private var noFace = false
    @State private var isAnalyzing = false

    var body: some View {
        VStack(spacing: 22) {
            VStack(spacing: 6) {
                Image(systemName: "face.smiling")
                    .font(.system(size: 34, weight: .light)).foregroundStyle(.cyan)
                Text("Portrait Animator").font(.title2.weight(.semibold))
                Text("আপনার ছবিকে প্রাণবন্ত করুন")
                    .font(.subheadline).foregroundStyle(.secondary)
            }.padding(.top, 24)

            Spacer(minLength: 8)
            if let image {
                PortraitView(image: image, eyes: eyes, engine: engine)
                    .padding(.horizontal, 22).frame(maxHeight: 470)
                if noFace {
                    Text("ছবিতে মুখ শনাক্ত হয়নি — চোখের পলক কাজ করবে না")
                        .font(.footnote).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).padding(.horizontal)
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 46, weight: .light))
                        .foregroundStyle(.secondary)
                    Text("একটি ছবি বাছুন")
                        .font(.headline)
                    Text("আপনার Photos থেকে একটি মুখের ছবি নির্বাচন করুন")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(28)
            }
            if isAnalyzing { ProgressView("মুখ শনাক্ত করা হচ্ছে…").tint(.cyan) }
            Spacer(minLength: 8)

            HStack(spacing: 14) {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label("ছবি বাছুন", systemImage: "photo")
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(.white.opacity(0.10), in: Capsule())
                }
                Button { engine.toggle() } label: {
                    Label(engine.isPlaying ? "বন্ধ" : "চালু",
                          systemImage: engine.isPlaying ? "pause.fill" : "play.fill")
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(Color.cyan, in: Capsule()).foregroundStyle(.black)
                }
                .disabled(image == nil || noFace)
                .opacity(image == nil || noFace ? 0.45 : 1)
            }.padding(.horizontal, 22).padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.055, green: 0.075, blue: 0.11))
        .onChange(of: pickerItem) { item in
            guard let item else { return }
            Task {
                isAnalyzing = true
                defer { isAnalyzing = false }
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let selectedImage = UIImage(data: data) else { return }
                engine.stop()
                let normalized = selectedImage.normalizedOrientation()
                image = normalized
                eyes = await FaceAnalyzer.analyze(normalized)
                noFace = eyes.isEmpty
                if !noFace { engine.start() }
            }
        }
        .onDisappear { engine.stop() }
    }
}

extension UIImage {
    func normalizedOrientation() -> UIImage {
        guard imageOrientation != .up else { return self }
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in draw(in: CGRect(origin: .zero, size: size)) }
    }
}
