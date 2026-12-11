import UIKit
import SwiftUI

/// Vstup rozšíření Sdílet → Radar. UI je SwiftUI (ShareView), tady jen hostitel.
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let context = extensionContext
        let model = ShareModel(
            finish: { context?.completeRequest(returningItems: nil) },
            cancel: { context?.cancelRequest(withError: NSError(domain: "app.radar", code: 0)) }
        )
        let host = UIHostingController(rootView: ShareView(model: model).preferredColorScheme(.light).tint(Theme.accent))
        addChild(host)
        view.addSubview(host.view)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.didMove(toParent: self)
        Task { await model.extract(from: context?.inputItems as? [NSExtensionItem] ?? []) }
    }
}
