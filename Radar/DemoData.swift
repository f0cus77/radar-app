import Foundation
import UIKit

/// Ukázka pro screenshoty ze simulátoru (`-demo`): pár skutečných rolí z JOB, bez sítě a bez přihlášení.
enum DemoData {
    static let opportunities: [Opportunity] = {
        let json = """
        [
        {"id":"0B8E7B52-6E10-4C1E-9B7A-1A2B3C4D5E01","kind":"prace","status":"zajimave","company":"Groupon","company_url":"https://www.grouponcareers.com/en/","title":"AI Builder for Groupon","url":"https://www.startupjobs.cz/nabidka/109069/ai-builder-for-groupon","portal":"startupjobs.cz","location":"Praha","work_mode":"hybrid","salary":"neuvedeno","summary":"Vlastníš byznysovou oblast, se sponzorem vybereš problém, necháš agenty postavit software, ověříš, nasadíš a ukážeš posunutou metriku.","requirements":["denně stavíš s AI agenty a umíš to ukázat","funkční výsledek zhruba každé dva týdny","místo CV 2–3 odkazy na projekty"],"stack":["Claude Code","Codex","AI agenti"],"watch":["Štítky Medior/Senior, text říká, že roky praxe nejsou podmínka."],"fit":{"ico":1,"vs":1,"jr":null,"js":null},"pay":{"v":"nad","range":"90–150 tis.","kind":"odhad","conf":"nízká","hi":150000},"starred":true,"hidden":false},
        {"id":"0B8E7B52-6E10-4C1E-9B7A-1A2B3C4D5E02","kind":"prace","status":"nove","company":"primehammer","title":"Product Engineer / AI Builder | Full Remote","url":"https://www.startupjobs.cz/nabidka/109795","portal":"startupjobs.cz","location":"Full remote","work_mode":"remote","summary":"Product engineering pro globální e-commerce platformu v AI transformaci.","stack":["Claude Code","TypeScript","React","Next.js"],"watch":[],"fit":{"ico":1,"vs":null,"jr":1,"js":1},"pay":{"v":"nad","range":"80–120 tis.","kind":"odhad","conf":"nízká","hi":120000},"starred":false,"hidden":false},
        {"id":"0B8E7B52-6E10-4C1E-9B7A-1A2B3C4D5E03","kind":"prace","status":"nove","company":"Renturi","title":"AI & Automatizace Specialista","url":"https://beta.jobs.cz/nabidka/0e97022e-ded0-4b37-a526-425a1a7a70c0/","portal":"jobs.cz","location":"Praha nebo Ostrava","work_mode":"neuvedeno","salary":"80 000 – 100 000 Kč/měs.","summary":"Zavádět AI do firemních procesů a automatizovat rutinu přes API, Make, Zapier nebo vlastní skripty.","stack":["Make","Zapier","API"],"watch":["Smluvní vztah „jiné“ neříká, jestli jde IČO."],"fit":{"ico":null,"vs":1,"jr":1,"js":1},"pay":{"v":"nad","range":"80–100 tis.","kind":"uvedeno","hi":100000},"starred":false,"hidden":false},
        {"id":"0B8E7B52-6E10-4C1E-9B7A-1A2B3C4D5E04","kind":"prace","status":"nove","company":"Anchorlight AI s.r.o.","title":"Forward Deployed Engineer - AI Cost Optimisation","url":"https://www.startupjobs.cz/nabidka/109259","portal":"startupjobs.cz","location":"Praha","work_mode":"hybrid","summary":"Měření a optimalizace nákladů AI agentů u zákazníků.","stack":["Python","LLM","AWS"],"watch":["Chtějí asi 1–3 roky Pythonu."],"fit":{"ico":1,"vs":null,"jr":1,"js":0},"pay":{"v":"hranicni","range":"60–100 tis.","kind":"uvedeno","hi":100000},"starred":false,"hidden":false},
        {"id":"0B8E7B52-6E10-4C1E-9B7A-1A2B3C4D5E05","kind":"prace","status":"nove","company":"Cod8 s.r.o.","title":"AI Fullstack Engineer (TypeScript, React, Node.js)","url":"https://www.startupjobs.cz/nabidka/109571","portal":"startupjobs.cz","location":"Full remote","work_mode":"remote","summary":"Autonomní systémy agentů, které píšou a kontrolují kód přes noc.","stack":["TypeScript","React","Node.js"],"watch":["Senior, aspoň 4 roky."],"fit":{"ico":1,"vs":null,"jr":0,"js":1},"pay":{"v":"nad","range":"100–160 tis.","kind":"uvedeno","hi":160000},"starred":false,"hidden":false},
        {"id":"0B8E7B52-6E10-4C1E-9B7A-1A2B3C4D5E06","kind":"prace","status":"nove","company":"Circulos Group","title":"AI & Automation Specialist","url":"https://beta.jobs.cz/nabidka/66c55ed2-51dd-4675-a29c-e8ef6fa66b21/","portal":"jobs.cz","location":"Praha 9","work_mode":"neuvedeno","summary":"AI automatizace v celé skupině souběžně se zaváděním Dynamics 365.","stack":["Power Platform","Copilot Studio"],"watch":["Microsoft stack, ne tvůj."],"fit":{"ico":0,"vs":0,"jr":1,"js":0},"pay":{"v":"hranicni","range":"50–75 tis.","kind":"odhad","conf":"nízká","hi":75000},"starred":false,"hidden":false}
        ]
        """
        return (try? JSONDecoder().decode([Opportunity].self, from: Data(json.utf8))) ?? []
    }()

    static let journal: [JournalEntry] = [
        JournalEntry(id: UUID(), opportunity_id: nil, text: "Kavárna na Letné má objednávky jen přes telefon, Instagram plný dotazů na rozvoz.", link: "https://instagram.com", ai_status: "ceka", created_at: Date().addingTimeInterval(-3600)),
        JournalEntry(id: UUID(), opportunity_id: UUID(uuidString: "0B8E7B52-6E10-4C1E-9B7A-1A2B3C4D5E01"), text: "Chtějí místo CV odkazy na projekty a walkthrough.", link: nil, ai_status: "hotovo", ai_summary: "Hodí se: Eternity a Deck jako ukázky, natočit 2min walkthrough. Další krok: poslat přihlášku do pátku.", created_at: Date().addingTimeInterval(-86400))
    ]

    static let inboxExtra: [JournalEntry] = [
        JournalEntry(id: UUID(), opportunity_id: nil, text: "Studio jógy v Karlíně, rezervace přes formulář a e-mail.", link: "https://example.com", ai_status: "zpracovava", created_at: Date().addingTimeInterval(-600)),
        JournalEntry(id: UUID(), opportunity_id: nil, text: nil, link: "https://www.startupjobs.cz", ai_status: "chyba", ai_summary: "Odkaz nešel otevřít (stránka vyžaduje přihlášení).", created_at: Date().addingTimeInterval(-7200))
    ]

    /// Náhled okna Sdílet (screenshot ze simulátoru): odkaz, poznámka a jeden vykreslený „screenshot“.
    @MainActor static func shareModel() -> ShareModel {
        let m = ShareModel(finish: {}, cancel: {})
        m.demo = true
        m.reading = false
        m.signedIn = true
        m.link = "https://www.startupjobs.cz/nabidka/109069/ai-builder-for-groupon"
        m.text = "Chtějí místo CV odkazy na projekty. Eternity a Deck by sedly."
        let shot = UIGraphicsImageRenderer(size: CGSize(width: 390, height: 600)).image { ctx in
            UIColor(red: 0.09, green: 0.09, blue: 0.11, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 390, height: 600))
            UIColor(red: 0.44, green: 0.56, blue: 1, alpha: 1).setFill()
            ctx.fill(CGRect(x: 24, y: 60, width: 220, height: 26))
            UIColor(white: 1, alpha: 0.18).setFill()
            for i in 0..<9 { ctx.fill(CGRect(x: 24, y: 120 + i * 44, width: [320, 280, 300, 240, 330, 200, 310, 260, 180][i], height: 14)) }
        }
        if let data = shot.jpegData(compressionQuality: 0.8) { m.images = [data] }
        return m
    }
}
