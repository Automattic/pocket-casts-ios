import SwiftUI
@preconcurrency import WebKit

struct PodcastHeaderDescriptionView: UIViewRepresentable {
    @State var htmlDescription: String
    var linkColor: UIColor
    weak var delegate: ExpandableLabelDelegate?
    var heightChanged: (CGFloat) -> ()

    init(htmlDescription: String, linkColor: UIColor, delegate: ExpandableLabelDelegate?, heightChanged: @escaping (CGFloat) -> ()) {
        _htmlDescription = .init(initialValue: htmlDescription)
        self.linkColor = linkColor
        self.delegate = delegate
        self.heightChanged = heightChanged
    }

    func makeUIView(context: Context) -> RichExpandableLabel {
        let view = RichExpandableLabel()
        // we need this or else the webview will not expand to the width
        view.translatesAutoresizingMaskIntoConstraints = true
        view.delegate = self.delegate
        view.heightChanged = self.heightChanged
        view.linkColor = linkColor
        return view
    }

    func updateUIView(_ uiView: RichExpandableLabel, context: Context) {
        uiView.linkColor = linkColor
        if uiView.previousHTML != htmlDescription {
            uiView.setRichText(html: htmlDescription)
        }
    }
}
