import AppKit
import SwiftUI

enum AgentBrandKind: String, CaseIterable, Codable, Hashable {
    case antigravity
    case cursor
    case claude
    case codex
    case gemini
    case opencode
    case deepseek
    case workbuddy
    case workbuddyAI
    case pi
    case windsurf
    case trae
    case copilot
    case cline
    case goose

    var resourceName: String {
        switch self {
        case .antigravity: "brand-antigravity"
        case .cursor: "brand-cursor"
        case .claude: "brand-claude"
        case .codex: "brand-codex"
        case .gemini: "brand-gemini"
        case .opencode: "brand-opencode"
        case .deepseek: "brand-deepseek"
        case .workbuddy, .workbuddyAI: "brand-workbuddy"
        case .pi: "brand-pi"
        case .windsurf: "brand-windsurf"
        case .trae: "brand-trae"
        case .copilot: "brand-copilot"
        case .cline: "brand-cline"
        case .goose: "brand-goose"
        }
    }

    /// Monochrome brand glyphs adapt cleanly to Light & Dark appearances.
    var usesTemplateTint: Bool {
        switch self {
        case .cursor, .opencode, .pi, .windsurf, .copilot, .cline, .goose:
            true
        case .antigravity, .claude, .codex, .gemini, .deepseek, .workbuddy, .workbuddyAI, .trae:
            false
        }
    }
}

@MainActor
private enum BrandImageCache {
    static var cache: [String: NSImage] = [:]

    static func image(named name: String) -> NSImage? {
        if let cached = cache[name] {
            return cached
        }
        if let url = Bundle.main.url(forResource: name, withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            cache[name] = img
            return img
        }
        if let img = NSImage(named: name) {
            cache[name] = img
            return img
        }
        return nil
    }
}

struct TargetIconView: View {
    let target: SkillTarget
    var size: CGFloat = 20
    var dimmed: Bool = false

    var body: some View {
        Group {
            if let brand = target.brand,
               let nsImg = BrandImageCache.image(named: brand.resourceName) {
                if brand.usesTemplateTint {
                    Image(nsImage: nsImg)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(dimmed ? Color.secondary : Color.primary)
                } else {
                    Image(nsImage: nsImg)
                        .renderingMode(.original)
                        .resizable()
                        .scaledToFit()
                        .opacity(dimmed ? 0.55 : 1.0)
                }
            } else {
                Image(systemName: target.icon)
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.08)
                    .foregroundStyle(dimmed ? Color.secondary : Color.accentColor)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct BrandBadgeIcon: View {
    let brand: AgentBrandKind?
    var fallbackSymbol: String = "folder.badge.gearshape"
    var size: CGFloat = 14

    var body: some View {
        Group {
            if let brand, let nsImg = BrandImageCache.image(named: brand.resourceName) {
                if brand.usesTemplateTint {
                    Image(nsImage: nsImg)
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(Color.primary)
                } else {
                    Image(nsImage: nsImg)
                        .renderingMode(.original)
                        .resizable()
                        .scaledToFit()
                }
            } else {
                Image(systemName: fallbackSymbol)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
    }
}
