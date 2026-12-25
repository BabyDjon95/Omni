import SwiftUI
import AppKit

/// Нативный NSTextView с точным внутренним отступом: каретка и placeholder
/// начинаются с одной точки, без скачков и кривых полей.
struct StudioTextEditor: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var fontSize: CGFloat = 15

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = NSTextView()
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.backgroundColor = .clear
        textView.font = NSFont.systemFont(ofSize: fontSize)
        textView.textColor = Design.nsText
        textView.insertionPointColor = Design.nsText
        textView.textContainerInset = NSSize(width: 0, height: 4)
        textView.textContainer?.lineFragmentPadding = 0
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.string = text
        textView.delegate = context.coordinator

        scrollView.documentView = textView
        context.coordinator.textView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView else { return }
        if textView.string != text {
            textView.string = text
        }
        textView.font = NSFont.systemFont(ofSize: fontSize)
        textView.textColor = Design.nsText
        textView.insertionPointColor = Design.nsText
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: StudioTextEditor
        weak var textView: NSTextView?

        init(_ parent: StudioTextEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
        }
    }
}

/// Поле с placeholder, выровненным по каретке.
struct StudioTextArea: View {
    @Binding var text: String
    var placeholder: String
    var minHeight: CGFloat = 150

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .font(.system(size: 15))
                    .foregroundStyle(Design.textFaint)
                    .padding(.top, 4)
                    .padding(.leading, 0)
                    .allowsHitTesting(false)
            }
            StudioTextEditor(text: $text, placeholder: placeholder)
                .frame(minHeight: minHeight)
        }
        .frame(minHeight: minHeight)
    }
}
