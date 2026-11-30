import SwiftUI
import SafariServices

/// A URL to show in a sheet, for `.sheet(item:)`.
struct WebPage: Identifiable {
    let id = UUID()
    let url: URL
}

struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

enum LegalPage {
    static let terms = URL(string: "https://api.saayr.sa/api/v1/legal/terms-and-conditions")!
    static let privacy = URL(string: "https://api.saayr.sa/api/v1/legal/privacy-policy")!
}
