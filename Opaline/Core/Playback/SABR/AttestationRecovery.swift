import Foundation

/// Replaces a television token the stream server has stopped honouring.
///
/// The provider caches what it mints, so asking again after a refusal used to
/// return the very token that had just been refused, and every rebuild of the
/// stream failed the same way. The first refusal asks for a re-mint past that
/// cache; later ones also change the living-room id the token binds to, which
/// no cache can answer.
final class AttestationRecovery {
    static let shared = AttestationRecovery()

    /// Enough for a re-mint and two new ids, few enough not to hammer the
    /// provider when every token it makes is refused.
    private static let maxRefusals = 3
    private static let window: TimeInterval = 10 * 60

    private let lock = NSLock()
    private var refusals: [Date] = []
    private var hasFreshToken = false

    /// Called once per SABR session, when the server answers without media
    /// while protection is still pending.
    func tokenRefused(by client: PlaybackClient, status: Int, tokenBytes: Int) {
        guard let binding = client.attestationBinding else {
            return
        }
        lock.lock()
        refusals.removeAll { Date().timeIntervalSince($0) > Self.window }
        let isSpent = refusals.count >= Self.maxRefusals
        if !isSpent {
            refusals.append(Date())
            hasFreshToken = true
        }
        let count = refusals.count
        lock.unlock()
        guard !isSpent else {
            AppLog.poToken("refused again (status \(status), \(tokenBytes)B): retries spent")
            return
        }
        AppLog.poToken(
            "refused (status \(status), \(tokenBytes)B): dropping token,"
                + " try \(count) of \(Self.maxRefusals)"
        )
        RemotePoTokenService.shared.invalidateToken(identifier: binding, client: client.name)
        if count > 1 {
            TVDeviceIdentity.rotate()
            AppLog.poToken("new living-room id for the next token")
        }
    }

    /// Whether a refused token was dropped since the last time anyone asked —
    /// the same source is then worth another go before the chain moves on.
    func takeFreshTokenRetry() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let result = hasFreshToken
        hasFreshToken = false
        return result
    }
}
