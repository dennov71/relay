import Foundation
import UIKit
import Combine
import MultipeerConnectivity

final class Connection: NSObject, ObservableObject, MCSessionDelegate, MCNearbyServiceBrowserDelegate {
    @Published var peers: [MCPeerID] = []
    @Published var connected = false
    @Published var busy = false
    @Published var status = "Поиск Mac…"
    private let peer = MCPeerID(displayName: UIDevice.current.name)
    private var session: MCSession!
    private var browser: MCNearbyServiceBrowser!
    private var requested: MCPeerID?
    override init() {
        super.init()
        session = makeSession(peer, delegate: self)
        browser = MCNearbyServiceBrowser(peer: peer, serviceType: serviceType)
        browser.delegate = self
        browser.startBrowsingForPeers()
    }
    func refresh() {
        browser.stopBrowsingForPeers()
        peers = []
        browser.startBrowsingForPeers()
        status = "Поиск Mac…"
    }
    func connect(_ target: MCPeerID, code: String) {
        guard !busy, !connected, code.count == 6, code.allSatisfy(\.isNumber) else { return }
        requested = target
        busy = true
        status = "Подтверди подключение на Mac"
        browser.invitePeer(target, to: session, withContext: Data(code.utf8), timeout: 30)
        DispatchQueue.main.asyncAfter(deadline: .now() + 31) { [weak self] in
            guard let self, self.busy, !self.connected else { return }
            self.busy = false
            self.requested = nil
            self.session.disconnect()
            self.status = "Подключение не удалось. Проверь код."
        }
    }
    func disconnect() {
        requested = nil
        connected = false
        busy = false
        session.disconnect()
        status = "Отключено"
    }
    func send(_ message: Message) {
        guard connected, let target = requested, session.connectedPeers.contains(target),
              let data = try? JSONEncoder().encode(message) else { return }
        do {
            // Preserve relative movement: avoid losing deltas on an unreliable channel.
            try session.send(data, toPeers: [target], with: .reliable)
        } catch { status = "Ошибка отправки: \(error.localizedDescription)" }
    }
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String : String]?) {
        DispatchQueue.main.async { if !self.peers.contains(peerID) { self.peers.append(peerID) } }
    }
    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async { self.peers.removeAll { $0 == peerID } }
    }
    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        DispatchQueue.main.async { self.status = "Поиск недоступен: \(error.localizedDescription)" }
    }
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            guard self.requested == peerID else { return }
            self.connected = state == .connected
            self.busy = state == .connecting
            self.status = state == .connected ? peerID.displayName : state == .connecting ? "Подключение…" : "Связь прервана"
            if state == .notConnected { self.requested = nil }
        }
    }
    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let message = try? JSONDecoder().decode(Message.self, from: data), message.kind == .status else { return }
        DispatchQueue.main.async { if self.requested == peerID { self.status = message.value ?? peerID.displayName } }
    }
    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}
