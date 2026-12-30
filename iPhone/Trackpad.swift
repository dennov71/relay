import SwiftUI
import UIKit

struct Trackpad: UIViewRepresentable {
    var sensitivity: Double
    var send: (Message) -> Void
    func makeUIView(context: Context) -> PadView { PadView() }
    func updateUIView(_ view: PadView, context: Context) {
        view.send = send
        view.sensitivity = sensitivity
    }
}
final class PadView: UIView {
    var send: ((Message) -> Void)?
    var sensitivity = 1.6
    private var active: Set<UITouch> = []
    private var previous: CGPoint?
    private var began = Date()
    private var moved: CGFloat = 0
    private var fingers = 0
    private var multi = false
    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        accessibilityLabel = "Трекпад"
    }
    required init?(coder: NSCoder) { fatalError() }
    private func center() -> CGPoint? {
        guard !active.isEmpty else { return nil }
        let points = active.map { $0.location(in: self) }
        return CGPoint(x: points.map(\.x).reduce(0,+)/CGFloat(points.count),
                       y: points.map(\.y).reduce(0,+)/CGFloat(points.count))
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if active.isEmpty { began = Date(); moved = 0; fingers = 0; multi = false }
        active.formUnion(touches)
        fingers = max(fingers, active.count)
        multi = multi || active.count >= 2
        previous = center()
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let now = center(), let old = previous else { return }
        previous = now
        let dx = now.x-old.x, dy = now.y-old.y
        moved += hypot(dx,dy)
        if active.count == 1 && !multi {
            send?(Message(kind: .move, x: Double(dx)*sensitivity, y: Double(dy)*sensitivity))
        } else if active.count == 2 {
            send?(Message(kind: .scroll, x: Double(dx)*1.8, y: Double(dy)*1.8))
        }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        active.subtract(touches)
        if active.isEmpty, moved < 10, Date().timeIntervalSince(began) < 0.32, fingers <= 2 {
            send?(Message(kind: .click, value: fingers == 2 ? "right" : "left"))
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        previous = center()
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        active.subtract(touches); previous = center(); moved = 100
    }
}

struct LiveKeyboard: UIViewRepresentable {
    var send: (Message) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(send: send) }
    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.placeholder = "Коснись, чтобы печатать"
        field.textColor = .white
        field.tintColor = .systemMint
        field.font = .systemFont(ofSize: 17)
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.spellCheckingType = .no
        field.smartQuotesType = .no
        field.smartDashesType = .no
        field.returnKeyType = .default
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        let pad = UIView(frame: CGRect(x: 0,y: 0,width: 12,height: 1))
        field.leftView = pad; field.leftViewMode = .always
        return field
    }
    func updateUIView(_ uiView: UITextField, context: Context) { context.coordinator.send = send }
    final class Coordinator: NSObject, UITextFieldDelegate {
        var send: (Message) -> Void
        var previous = ""
        init(send: @escaping (Message) -> Void) { self.send = send }
        @objc func changed(_ field: UITextField) {
            guard field.markedTextRange == nil else { return }
            let now = field.text ?? ""
            let prefix = zip(previous, now).prefix { $0.0 == $0.1 }.count
            let removed = previous.count-prefix
            if removed > 0 { send(Message(kind: .key, value: "delete", count: removed)) }
            let added = String(now.dropFirst(prefix))
            if !added.isEmpty { send(Message(kind: .text, value: added)) }
            previous = now
            // Always keep insertion at the tail; remote document editing uses the trackpad.
            field.selectedTextRange = field.textRange(from: field.endOfDocument, to: field.endOfDocument)
        }
        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            send(Message(kind: .key, value: "return"))
            previous = ""; textField.text = ""
            return false
        }
    }
}
