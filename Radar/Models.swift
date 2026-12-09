import Foundation
import UIKit

/// Políčka z JOB: 1 = splňuje, 0 = nesplňuje, nil = inzerát neuvádí.
struct Fit: Codable, Hashable {
    var ico: Int?
    var vs: Int?
    var jr: Int?
    var js: Int?
}

/// Plat: v = "nad" (70k+), "hranicni", "pod", "nelze"; kind = "uvedeno" / "odhad" / "prepocet" / "nelze".
struct Pay: Codable, Hashable {
    var v: String?
    var range: String?
    var kind: String?
    var conf: String?
    var hi: Double?
}

struct Opportunity: Codable, Identifiable, Hashable {
    let id: UUID
    var kind: String
    var status: String
    var group_key: String?
    var company: String?
    var company_url: String?
    var title: String
    var url: String?
    var portal: String?
    var location: String?
    var work_mode: String?
    var contract: [String]?
    var salary: String?
    var seniority: String?
    var summary: String?
    var requirements: [String]?
    var stack: [String]?
    var watch: [String]?
    var fit: Fit?
    var pay: Pay?
    var starred: Bool
    var hidden: Bool
    var note: String?
    var ai_status: String?
    var ai_summary: String?
    var ai_next: String?
    var created_at: Date?

    /// Kolik políček sedí (70k+ počítá jako jedno políčko) – řazení „Sedí“.
    var fitScore: Int {
        var score = [fit?.ico, fit?.vs, fit?.jr, fit?.js].reduce(0) { $0 + (($1 ?? 0) == 1 ? 1 : 0) }
        if pay?.v == "nad" { score += 1 }
        return score
    }

    var payHigh: Double { pay?.hi ?? 0 }

    var workModeLabel: String? {
        if let loc = location?.lowercased(), let mode = work_mode, loc.contains(mode) { return nil }
        switch work_mode {
        case "remote": return "remote"
        case "hybrid": return "hybrid"
        case "onsite": return "v kanceláři"
        default: return nil
        }
    }
}

enum OpportunityStatus: String, CaseIterable, Identifiable {
    case nove, zajimave, osloveno, odpovedeli, pohovor, nabidka, vyhrano, zamitnuto, archiv
    var id: String { rawValue }
    var label: String {
        switch self {
        case .nove: return "Nové"
        case .zajimave: return "Zajímavé"
        case .osloveno: return "Ozval jsem se"
        case .odpovedeli: return "Odpověděli"
        case .pohovor: return "Pohovor"
        case .nabidka: return "Nabídka"
        case .vyhrano: return "Mám to"
        case .zamitnuto: return "Nevyšlo"
        case .archiv: return "Archiv"
        }
    }
}

struct JournalEntry: Codable, Identifiable, Hashable {
    let id: UUID
    var opportunity_id: UUID?
    var text: String?
    var link: String?
    var images: [String]?
    var ai_status: String?
    var ai_summary: String?
    var created_at: Date?
}

enum ImageTools {
    /// JPEG zmenšený na delší stranu maxSide (screenshot z iPhonu má ~2600 px, to je na deník zbytečně).
    static func jpeg(_ data: Data, maxSide: CGFloat) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let longest = max(image.size.width, image.size.height)
        let scale = min(1, maxSide / max(longest, 1))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        return resized.jpegData(compressionQuality: 0.72)
    }
}
