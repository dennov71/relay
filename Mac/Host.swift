import AppKit
import SwiftUI
import Combine
import MultipeerConnectivity
import ApplicationServices

final class Host: NSObject, ObservableObject, MCSessionDelegate, MCNearbyServiceAdvertiserDelegate {
    @Published var code = String(format: "%06d", Int.random(in: 0...999999))
    @Published var connected = false
    @Published var accessible = AXIsProcessTrusted()
    @Published var status = "Ожидание iPhone"
    @Published var pendingName: String?
    private let peer = MCPeerID(displayName: Host.currentName)
    private var session: MCSession!
    private var advertiser: MCNearbyServiceAdvertiser!
    private var approved: MCPeerID?
    private var pending: (MCPeerID, (Bool, MCSession?) -> Void)?
    private var drag = false
    private var lastClick = Date.distantPast
    private var lastClickPoint = CGPoint.zero
    private var clickCount: Int64 = 1
    static var currentName: String { HostName() }
    override init() {
        super.init()
        session = makeSession(peer, delegate: self)
        advertiser = MCNearbyServiceAdvertiser(peer: peer, discoveryInfo: nil, serviceType: serviceType)
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
    }
    func checkPermission(prompt: Bool = false) {
        if prompt {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            accessible = AXIsProcessTrustedWithOptions(options)
        } else { accessible = AXIsProcessTrusted() }
    }
    func newCode() { guard !connected, pending == nil, approved == nil else { return }; code = String(format: "%06d", Int.random(in: 0...999999)) }
    func decide(_ accept: Bool) {
        guard let pending else { return }
        self.pending = nil; pendingName = nil
        if accept {
            approved = pending.0; status = "Подключение…"; pending.1(true, session)
            DispatchQueue.main.asyncAfter(deadline: .now()+35) {
                if self.approved == pending.0 && !self.connected { self.disconnect() }
            }
        }
        else { pending.1(false, nil); status = "Запрос отклонён" }
        code = String(format: "%06d", Int.random(in: 0...999999))
    }
    func disconnect() {
        releaseDrag()
        if pending != nil { decide(false) }
        approved = nil
        session.disconnect()
        connected = false
        status = "Ожидание iPhone"
        newCode()
    }
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        DispatchQueue.main.async {
            guard self.approved == nil, self.pending == nil, !self.connected,
                  let context, String(data: context, encoding: .utf8) == self.code else {
                invitationHandler(false, nil); return
            }
            self.pending = (peerID, invitationHandler)
            self.pendingName = peerID.displayName
            DispatchQueue.main.asyncAfter(deadline: .now()+25) {
                if self.pending?.0 == peerID { self.decide(false) }
            }
        }
    }
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        DispatchQueue.main.async { self.status = "Ошибка сети: \(error.localizedDescription)" }
    }
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            guard self.approved == peerID else { return }
            self.connected = state == .connected
            if state == .connected {
                self.checkPermission()
                self.status = peerID.displayName
                self.reply(self.accessible ? "Подключено: \(Host.currentName)" : "Разреши универсальный доступ на Mac", to: peerID)
            } else if state == .notConnected {
                self.releaseDrag(); self.approved = nil; self.status = "Связь прервана"; self.newCode()
            }
        }
    }
    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard data.count < 131072, let message = try? JSONDecoder().decode(Message.self, from: data) else { return }
        DispatchQueue.main.async {
            guard self.connected, self.approved == peerID else { return }
            if !AXIsProcessTrusted() {
                self.accessible = false
                self.reply("Разреши универсальный доступ на Mac", to: peerID)
                return
            }
            self.perform(message)
        }
    }
    func reply(_ text: String, to peer: MCPeerID) {
        if let data = try? JSONEncoder().encode(Message(kind: .status, value: text)) {
            try? session.send(data, toPeers: [peer], with: .reliable)
        }
    }
    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
    private var location: CGPoint { CGEvent(source: nil)?.location ?? .zero }
    private func mouse(_ type: CGEventType, point: CGPoint, button: CGMouseButton = .left, clicks: Int64 = 1) {
        let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: button)
        event?.setIntegerValueField(.mouseEventClickState, value: clicks)
        event?.post(tap: .cghidEventTap)
    }
    private func releaseDrag() {
        if drag { mouse(.leftMouseUp, point: location); drag = false }
    }
    private func key(_ code: CGKeyCode, flags: CGEventFlags = []) {
        for down in [true, false] {
            let ev = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
            ev?.flags = flags; ev?.post(tap: .cghidEventTap)
        }
    }
    private func text(_ string: String) {
        // Unicode events do not alter the system clipboard or keyboard layout.
        for character in string.prefix(16000) {
            if character == "\n" || character == "\r" || character == "\r\n" { key(36); continue }
            if character == "\t" { key(48); continue }
            let units = Array(String(character).utf16)
            units.withUnsafeBufferPointer { buffer in
                for down in [true, false] {
                    let ev = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
                    ev?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: buffer.baseAddress)
                    ev?.post(tap: .cghidEventTap)
                }
            }
        }
    }
    private func media(_ type: Int32) {
        for down in [true,false] {
            let event = NSEvent.otherEvent(with: .systemDefined, location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00), timestamp: 0,
                windowNumber: 0, context: nil, subtype: 8,
                data1: Int((type << 16) | ((down ? 0xa : 0xb) << 8)), data2: -1)
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
    private func perform(_ m: Message) {
        let dx = max(-1500, min(1500, m.x ?? 0)), dy = max(-1500, min(1500, m.y ?? 0))
        guard dx.isFinite, dy.isFinite else { return }
        switch m.kind {
        case .move:
            let point = CGPoint(x: location.x+dx, y: location.y+dy)
            mouse(drag ? .leftMouseDragged : .mouseMoved, point: point)
        case .scroll:
            CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                    wheel1: Int32(dy.rounded()), wheel2: Int32(dx.rounded()), wheel3: 0)?.post(tap: .cghidEventTap)
        case .click:
            if drag { releaseDrag(); return }
            let right = m.value == "right", point = location
            if !right && Date().timeIntervalSince(lastClick) < NSEvent.doubleClickInterval && hypot(point.x-lastClickPoint.x,point.y-lastClickPoint.y) < 12 {
                clickCount = min(clickCount+1,3)
            } else { clickCount = 1 }
            lastClick = right ? .distantPast : Date()
            lastClickPoint = point
            mouse(right ? .rightMouseDown : .leftMouseDown, point: point, button: right ? .right : .left, clicks: clickCount)
            mouse(right ? .rightMouseUp : .leftMouseUp, point: point, button: right ? .right : .left, clicks: clickCount)
        case .drag:
            if m.flag == true && !drag { mouse(.leftMouseDown, point: location); drag = true }
            else { releaseDrag() }
        case .text:
            if let value = m.value { text(value) }
        case .key:
            switch m.value {
            case "copy": key(8, flags: .maskCommand)
            case "paste": key(9, flags: .maskCommand)
            case "undo": key(6, flags: .maskCommand)
            case "mission": key(126, flags: .maskControl)
            case "spotlight": key(49, flags: .maskCommand)
            case "screenshot": key(21, flags: [.maskCommand, .maskShift])
            case "escape": key(53)
            case "tab": key(48)
            case "return": key(36)
            case "delete": for _ in 0..<max(1,min(m.count ?? 1,16000)) { key(51) }
            default: break
            }
        case .volume:
            switch m.value { case "up": media(0); case "down": media(1); case "mute": media(7); default: break }
        case .app:
            let allowed = ["com.apple.Safari","com.apple.finder","com.apple.Notes","com.apple.dt.Xcode","com.apple.Music","com.apple.iCal"]
            if let value = m.value, allowed.contains(value), let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: value) {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            }
        case .status: break
        }
    }
}
private func HostName() -> String { Foundation.Host.current().localizedName ?? "Mac" }

@main struct RelayHostApp: App {
    @StateObject var host = Host()
    var body: some Scene {
        WindowGroup("Relay Host") {
            HostView().environmentObject(host).frame(minWidth: 420, minHeight: 430)
        }.defaultSize(width: 470,height: 490)
        MenuBarExtra("Relay", systemImage: "cursorarrow.rays") {
            Text(host.status)
            Button("Отключить iPhone") { host.disconnect() }.disabled(!host.connected)
            Button("Выйти") { host.disconnect(); NSApp.terminate(nil) }
        }
    }
}
struct HostView: View {
    @EnvironmentObject var host: Host
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Image(systemName: "cursorarrow.rays").font(.system(size: 32)).foregroundStyle(.mint)
                Text("Relay Host").font(.largeTitle.bold())
                Spacer()
                Circle().fill(host.connected ? .green : .orange).frame(width: 10,height: 10)
            }
            Text(host.status).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 10) {
                Text("Код подключения").font(.headline)
                Text(host.connected ? "••••••" : host.code)
                    .font(.system(size: 48,weight: .semibold,design: .monospaced)).foregroundStyle(.mint)
                    .textSelection(.enabled)
                HStack {
                    Text("Введи этот код в Relay на iPhone.").foregroundStyle(.secondary)
                    Spacer()
                    Button("Новый код") { host.newCode() }.disabled(host.connected || host.pendingName != nil)
                }
            }.padding(18).frame(maxWidth: .infinity,alignment: .leading)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 18))
            Label(host.accessible ? "Управление Mac разрешено" : "Нужен универсальный доступ", systemImage: host.accessible ? "checkmark.shield" : "exclamationmark.shield")
                .foregroundStyle(host.accessible ? .green : .orange)
            if !host.accessible {
                Button("Разрешить управление") { host.checkPermission(prompt: true) }.controlSize(.large)
                Button("Проверить разрешение") { host.checkPermission() }
            }
            Spacer()
            if host.connected { Button("Отключить iPhone", role: .destructive) { host.disconnect() } }
            Text("Локальная связь • шифрование • ручное подтверждение").font(.caption).foregroundStyle(.secondary)
        }.padding(24)
        .onReceive(Timer.publish(every: 3, on: .main, in: .common).autoconnect()) { _ in host.checkPermission() }
        .alert("Разрешить управление Mac?", isPresented: Binding(get: { host.pendingName != nil }, set: { if !$0 && host.pendingName != nil { host.decide(false) } })) {
            Button("Разрешить") { host.decide(true) }
            Button("Отклонить", role: .cancel) { host.decide(false) }
        } message: { Text("\(host.pendingName ?? "iPhone") запрашивает доступ к мыши и клавиатуре.") }
    }
}
