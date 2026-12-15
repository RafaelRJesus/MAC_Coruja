import AppKit
import IOKit.pwr_mgt

// MARK: - Mantém o Mac acordado

final class KeepAwake {
    private var assertionID: IOPMAssertionID = 0
    private var timer: Timer?
    private(set) var active = false
    /// Quando a coruja apertou F15 pela última vez (tempo desde que o Mac ligou).
    private(set) var lastPing: TimeInterval?

    func start() {
        guard !active else { return }
        active = true
        IOPMAssertionCreateWithName("PreventUserIdleDisplaySleep" as CFString,
                                    IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                    "Coruja acordada" as CFString,
                                    &assertionID)
        ping()
        // A cada 4 minutos (o Teams marca "Ausente" após ~5 min sem atividade)
        timer = Timer.scheduledTimer(withTimeInterval: 240, repeats: true) { [weak self] _ in
            self?.ping()
        }
    }

    func stop() {
        guard active else { return }
        active = false
        timer?.invalidate()
        timer = nil
        if assertionID != 0 {
            IOPMAssertionRelease(assertionID)
            assertionID = 0
        }
    }

    private func ping() {
        lastPing = ProcessInfo.processInfo.systemUptime
        var uid: IOPMAssertionID = 0
        IOPMAssertionDeclareUserActivity("Coruja" as CFString, kIOPMUserActiveLocal, &uid)
        // Tecla F15 (não existe no teclado e não faz nada) para zerar o tempo ocioso
        let src = CGEventSource(stateID: .hidSystemState)
        CGEvent(keyboardEventSource: src, virtualKey: 113, keyDown: true)?.post(tap: .cghidEventTap)
        CGEvent(keyboardEventSource: src, virtualKey: 113, keyDown: false)?.post(tap: .cghidEventTap)
    }
}

// MARK: - Tempo sem atividade

/// Mede há quanto tempo você não mexe no computador.
///
/// O macOS informa há quantos segundos foi a última tecla ou movimento do mouse, mas a
/// própria coruja aperta F15 a cada 4 minutos para manter o Mac acordado, e isso também
/// conta. Esta classe ignora a atividade que acontece logo depois da tecla da coruja,
/// para ela conseguir perceber quando você saiu.
final class IdleTracker {
    static let pingWindow: TimeInterval = 0.5

    private var seenInput: TimeInterval?
    private var lastRealInput: TimeInterval = 0

    /// Segundos sem atividade sua, com tudo medido no relógio "tempo desde que o Mac ligou".
    func update(lastInput: TimeInterval, lastPing: TimeInterval?, now: TimeInterval) -> TimeInterval {
        if let seen = seenInput {
            if abs(lastInput - seen) > 0.05 {
                seenInput = lastInput
                let fromOwl = lastPing.map { lastInput - $0 > -0.05 && lastInput - $0 <= IdleTracker.pingWindow } ?? false
                if !fromOwl { lastRealInput = lastInput }
            }
        } else {
            seenInput = lastInput
            lastRealInput = lastInput
        }
        return max(0, now - lastRealInput)
    }

    /// Lê do sistema há quantos segundos houve a última tecla ou movimento do mouse.
    static func secondsSinceLastInput() -> TimeInterval {
        let anyInput = CGEventType(rawValue: ~0)!   // kCGAnyInputEventType
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }
}
