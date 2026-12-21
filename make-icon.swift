import SwiftUI
import AppKit

/// Rounded isometric diamond / card shape with smooth quadratic corners
struct IsometricCard: Shape {
    var cornerRadius: CGFloat = 28

    func path(in rect: CGRect) -> Path {
        let top = CGPoint(x: rect.midX, y: rect.minY)
        let right = CGPoint(x: rect.maxX, y: rect.midY)
        let bottom = CGPoint(x: rect.midX, y: rect.maxY)
        let left = CGPoint(x: rect.minX, y: rect.midY)
        let pts = [top, right, bottom, left]

        var path = Path()
        for i in 0..<4 {
            let prev = pts[(i + 3) % 4]
            let curr = pts[i]
            let next = pts[(i + 1) % 4]

            let v1 = CGPoint(x: prev.x - curr.x, y: prev.y - curr.y)
            let v2 = CGPoint(x: next.x - curr.x, y: next.y - curr.y)
            let len1 = hypot(v1.x, v1.y)
            let len2 = hypot(v2.x, v2.y)
            let r = min(cornerRadius, min(len1, len2) * 0.35)

            let p1 = CGPoint(x: curr.x + (v1.x / len1) * r, y: curr.y + (v1.y / len1) * r)
            let p2 = CGPoint(x: curr.x + (v2.x / len2) * r, y: curr.y + (v2.y / len2) * r)

            if i == 0 {
                path.move(to: p1)
            } else {
                path.addLine(to: p1)
            }
            path.addQuadCurve(to: p2, control: curr)
        }
        path.closeSubpath()
        return path
    }
}

struct SkillHubIconView: View {
    let size: CGFloat = 1024

    var body: some View {
        let bodySize: CGFloat = 824
        let corner: CGFloat = 185

        // Bold Dock-scale dimensions (~66% of squircle width)
        let cardW: CGFloat = 548
        let cardH: CGFloat = 316

        ZStack {
            Color.clear

            ZStack {
                // Deep obsidian carbon base (high contrast against bright gold foreground)
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.07, green: 0.07, blue: 0.09),
                                Color(red: 0.11, green: 0.11, blue: 0.13),
                                Color(red: 0.15, green: 0.12, blue: 0.09)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                // Warm golden center backlight so the mark pops in the Dock
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(red: 1.0, green: 0.72, blue: 0.22).opacity(0.26),
                                Color.clear
                            ],
                            center: UnitPoint(x: 0.5, y: 0.52),
                            startRadius: 30,
                            endRadius: 390
                        )
                    )

                // Bottom layer (Burnished Amber-Copper)
                IsometricCard(cornerRadius: 42)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.88, green: 0.48, blue: 0.10),
                                Color(red: 0.60, green: 0.28, blue: 0.05)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: cardW, height: cardH)
                    .shadow(color: Color.black.opacity(0.55), radius: 24, x: 0, y: 18)
                    .offset(y: 126)

                // Middle layer (Rich Warm Gold)
                IsometricCard(cornerRadius: 42)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 1.00, green: 0.78, blue: 0.24),
                                Color(red: 0.88, green: 0.50, blue: 0.10)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        IsometricCard(cornerRadius: 42)
                            .stroke(Color(red: 1.0, green: 0.90, blue: 0.58).opacity(0.35), lineWidth: 2.5)
                    )
                    .frame(width: cardW, height: cardH)
                    .shadow(color: Color.black.opacity(0.68), radius: 18, x: 0, y: 18)
                    .offset(y: 22)

                // Top layer (Brilliant Champagne Ivory-Gold + bold hub link mark)
                ZStack {
                    IsometricCard(cornerRadius: 42)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 1.00, green: 0.97, blue: 0.84),
                                    Color(red: 1.00, green: 0.84, blue: 0.40),
                                    Color(red: 0.95, green: 0.63, blue: 0.16)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            IsometricCard(cornerRadius: 42)
                                .stroke(Color.white.opacity(0.70), lineWidth: 3)
                        )

                    // Bold dark-obsidian symlink mark on top face
                    Image(systemName: "link")
                        .font(.system(size: 132, weight: .black))
                        .foregroundStyle(Color(red: 0.10, green: 0.08, blue: 0.06).opacity(0.88))
                        .scaleEffect(x: 1.05, y: 0.70)
                        .rotationEffect(.degrees(-6))
                }
                .frame(width: cardW, height: cardH)
                .shadow(color: Color.black.opacity(0.68), radius: 18, x: 0, y: 18)
                .offset(y: -82)

                // Crisp metallic gold rim around outer squircle
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color(red: 1.0, green: 0.86, blue: 0.54).opacity(0.55),
                                Color.white.opacity(0.12),
                                Color.white.opacity(0.05),
                                Color(red: 0.95, green: 0.65, blue: 0.25).opacity(0.32)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 4
                    )
            }
            .frame(width: bodySize, height: bodySize)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .shadow(color: Color.black.opacity(0.38), radius: 22, x: 0, y: 12)
        }
        .frame(width: size, height: size)
    }
}

@MainActor
func generateIconset(outputDir: String) throws {
    let fm = FileManager.default
    let iconsetURL = URL(fileURLWithPath: outputDir, isDirectory: true)
    try? fm.removeItem(at: iconsetURL)
    try fm.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

    let renderer = ImageRenderer(content: SkillHubIconView())
    renderer.scale = 1.0
    guard let cgImage = renderer.cgImage else {
        throw NSError(domain: "IconGen", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to render CGImage"])
    }

    let specs: [(String, Int)] = [
        ("icon_16x16.png", 16),
        ("icon_16x16@2x.png", 32),
        ("icon_32x32.png", 32),
        ("icon_32x32@2x.png", 64),
        ("icon_128x128.png", 128),
        ("icon_128x128@2x.png", 256),
        ("icon_256x256.png", 256),
        ("icon_256x256@2x.png", 512),
        ("icon_512x512.png", 512),
        ("icon_512x512@2x.png", 1024)
    ]

    for (filename, px) in specs {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: px,
            pixelsHigh: px,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { continue }

        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep: rep)
        ctx?.imageInterpolation = .high
        NSGraphicsContext.current = ctx
        ctx?.cgContext.draw(cgImage, in: CGRect(x: 0, y: 0, width: px, height: px))
        NSGraphicsContext.restoreGraphicsState()

        if let png = rep.representation(using: .png, properties: [:]) {
            try png.write(to: iconsetURL.appendingPathComponent(filename))
        }
    }
}

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build/AppIconGoldV2.iconset"
MainActor.assumeIsolated {
    do {
        try generateIconset(outputDir: outPath)
        print("Generated iconset at \(outPath)")
    } catch {
        fputs("Error: \(error)\n", stderr)
        exit(1)
    }
}
