import Foundation
import MultipeerConnectivity

let serviceType = "remote-deck"
struct Message: Codable {
    enum Kind: String, Codable { case move, scroll, click, drag, text, key, app, volume, status }
    let kind: Kind
    var x: Double? = nil
    var y: Double? = nil
    var value: String? = nil
    var flag: Bool? = nil
    var count: Int? = nil
}
func makeSession(_ peer: MCPeerID, delegate: MCSessionDelegate) -> MCSession {
    let session = MCSession(peer: peer, securityIdentity: nil, encryptionPreference: .required)
    session.delegate = delegate
    return session
}
