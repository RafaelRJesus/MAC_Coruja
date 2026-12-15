import AppKit

// MARK: - O que a coruja está fazendo

enum Activity: Equatable {
    case idle, sleeping                       // estados de base
    case sunrise, sunset, dusk                // sol
    case walking                              // passeio pela tela
    case puppy                                // carinha de filhote (chamar atenção)
    case petted                               // carinho na barriga
    case hoot, flap, yawn, lookAround, hop    // aleatórias
    case nest                                 // descansar no ninho
    case coffee, lunch, snack, party          // por horário
    case startle, headPat, tickle, dizzy      // reações a você
    case doze, welcomeBack                    // você saiu / voltou
    case water, drink                         // lembrete de água
    case stretch                              // levantar e alongar
    case celebrate                            // fim do foco ou presente novo
}

/// Animação de horário: toca uma vez por dia, num minuto sorteado dentro da janela.
struct ScheduledAnimation {
    let key: String
    let activity: Activity
    let start: Int          // minutos desde a meia-noite
    let end: Int
    let weekday: Int?       // 1 = domingo ... 6 = sexta (nil = todo dia)
    var fireAt = 0
}

// MARK: - Funções de suavização

private func clamp01(_ x: CGFloat) -> CGFloat { max(0, min(1, x)) }

/// Sobe suave de 0 a 1 entre a e b.
private func smooth(_ a: CGFloat, _ b: CGFloat, _ x: CGFloat) -> CGFloat {
    let t = clamp01((x - a) / (b - a))
    return t * t * (3 - 2 * t)
}

/// Sobe e desce (0 → 1 → 0) entre a e b.
private func bump(_ x: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat {
    guard x > a, x < b else { return 0 }
    return sin((x - a) / (b - a) * .pi)
}

// MARK: - Animador

/// Calcula cada quadro: pose, posição, sol, ninho, objetos e partículas.
/// Não desenha nada; a OwlView lê o estado e desenha.
final class OwlAnimator {
    // Saída (lida pela view)
    private(set) var pose = Pose.asleep
    private(set) var offset = CGPoint.zero          // em unidades da coruja
    private(set) var tilt: CGFloat = 0              // graus
    private(set) var squash: CGFloat = 1            // escala vertical
    private(set) var sun: (pos: CGFloat, alpha: CGFloat)?
    private(set) var sunSpin: CGFloat = 0
    private(set) var nest: CGFloat = 1
    private(set) var prop: Prop?
    private(set) var propPhase: CGFloat = 0
    private(set) var particles: [Particle] = []
    private(set) var activity: Activity = .sleeping
    private(set) var dizzyStars: CGFloat = 0       // estrelinhas girando (0...1)
    private(set) var starAngle: CGFloat = 0
    private(set) var mood: Mood = .animada
    private(set) var lastGift: Accessory = .none    // último presente ganho
    var wearing: Accessory { Settings.accessory }
    var focusing: Bool { focusEnd != nil }
    private(set) var focusEnd: Date?
    private(set) var breakEnd: Date?

    // Entrada (preenchida pelo app)
    var awake = false
    var mouseLook = CGPoint.zero
    var dragging = false
    var moveWindow: ((CGFloat) -> Bool)?            // move a janela; false = bateu na borda
    var canWalk: (() -> Bool)?
    var cursorDistance: CGFloat = 99                // distância do mouse até a coruja, em "corujas"
    var cursorSpeed: CGFloat = 0                    // velocidade do mouse, em "corujas" por segundo
    var userIdleSeconds: Double = 0                 // há quanto tempo você não mexe no computador
    var clock: () -> Date = { Date() }              // relógio (trocável nos testes)

    // Foco (pomodoro), alongar e amizade
    static let focusMinutes: Double = 25
    static let breakMinutes: Double = 5
    static let stretchResetSeconds: Double = 5 * 60   // saiu por 5 min: já descansou, zera o alongar
    private var stretchActive: Double = 0
    private var nextFriend: Double = 0
    private var pendingCelebrate = false

    // Reações (ajustáveis depois dos testes)
    static let startleSpeed: CGFloat = 18           // corujas por segundo
    static let startleDistance: CGFloat = 1.3       // corujas
    static let awaySeconds: Double = 10 * 60        // sem atividade para ela cochilar
    private var nextStartle: Double = 0
    private var nextTickle: Double = 0
    private var nextDizzy: Double = 0
    private var clicks: [Double] = []
    private var bellyTurns: [Double] = []
    private var lastBellyX: CGFloat?
    private var bellyDir = 0
    private var dozeFromAway = false
    private var activeSeconds: Double = 0           // tempo com você ativo, para o lembrete de água

    // Relógio interno
    private var time: Double = 0
    private var started: Double = 0
    private var duration: Double = 0
    private var fired = Set<String>()
    private var nextBlink: Double = 2
    private var blinkEnd: Double = 0
    private var nextRandom: Double = 40
    private var nextAttention: Double
    private var lastRandom: Activity?
    private var nextParticle: Double = 0
    private var lastCycle = -1
    private var walkDir: CGFloat = 1

    // Horários
    private var clockCheck: Double = 0
    private var evening = Settings.isEvening()
    private var schedule: [ScheduledAnimation] = []
    private var scheduleDay = -1

    init() {
        nextAttention = Double.random(in: 15 * 60...30 * 60)
        refreshMood(Date())
    }

    /// Quadros por segundo de que precisa agora. Parada = poucos quadros (leve).
    var desiredFPS: Double {
        if dragging { return 30 }
        switch activity {
        case .idle: return particles.isEmpty ? 12 : 20
        case .sleeping: return 8
        case .nest: return 10
        case .doze: return 8
        default: return 30
        }
    }

    // MARK: Comandos

    func wake() {
        awake = true
        play(.sunrise)
    }

    func sleep() {
        awake = false
        play(.sunset)
    }

    func pet() {
        if awake {
            play(.petted)
            addFriendship(1)
        } else {
            spawnHeart()   // dormindo: só um coraçãozinho, sem acordar
        }
    }

    // MARK: Foco (pomodoro)

    /// Começa um foco: faixa na testa e nada de animações sorteadas, passeios ou lembretes.
    func startFocus(minutes: Double = OwlAnimator.focusMinutes) {
        focusEnd = clock().addingTimeInterval(minutes * 60)
        breakEnd = nil
        if interruptible && activity != .idle && activity != .doze { finish() }
    }

    func stopFocus() {
        focusEnd = nil
        breakEnd = nil
    }

    // MARK: Amizade

    /// Soma pontos de amizade (no máximo uma vez a cada 20 s, para não virar "farm" de cliques).
    /// Ao passar de 10, 30, 60 e 100 pontos ela ganha um presente, veste e comemora.
    func addFriendship(_ points: Int, always: Bool = false) {
        if !always && time < nextFriend { return }
        nextFriend = time + 20
        let before = Settings.friendship
        Settings.friendship = before + points
        let gift = Accessory.newGift(before: before, after: before + points)
        if gift != .none {
            Settings.accessory = gift
            lastGift = gift
            if activity == .idle { play(.celebrate) } else { pendingCelebrate = true }
        }
    }

    /// Clique durante o lembrete de alongar: "fiz!". Devolve true se o clique foi usado.
    func stretchClick() -> Bool {
        guard activity == .stretch, once("fiz", true) else { return false }
        spawnHeart()
        addFriendship(1, always: true)
        return true
    }

    /// Cafuné: clique entre as orelhas.
    func headPat() {
        if !awake {
            spawnHeart()
        } else if interruptible {
            play(.headPat)
            addFriendship(1)
        }
    }

    /// Clique no corpo ou na barriga. Muitos cliques seguidos deixam a coruja tonta.
    /// Devolve true se ela ficou tonta (o clique não deve fazer mais nada).
    @discardableResult
    func registerClick() -> Bool {
        clicks.append(time)
        clicks.removeAll { time - $0 > 1.5 }
        guard awake, Settings.reactToMouse, clicks.count >= 5, time >= nextDizzy else { return false }
        clicks.removeAll()
        nextDizzy = time + 30
        play(.dizzy)
        return true
    }

    /// Mouse passando sobre a barriga sem clicar (x de 0 a 1). Vai e volta = cócegas.
    func bellyHover(_ x: CGFloat) {
        guard awake, Settings.reactToMouse else { return }
        if let last = lastBellyX, abs(x - last) > 0.02 {
            let dir = x > last ? 1 : -1
            if bellyDir != 0 && dir != bellyDir { bellyTurns.append(time) }
            bellyDir = dir
        }
        lastBellyX = x
        bellyTurns.removeAll { time - $0 > 1.5 }
        if bellyTurns.count >= 3 && time >= nextTickle && interruptible && activity != .tickle {
            bellyTurns.removeAll()
            nextTickle = time + 10
            play(.tickle)
            addFriendship(1)
        }
    }

    func bellyLeave() {
        lastBellyX = nil
        bellyDir = 0
    }

    /// Clique enquanto ela pede água: bebe junto. Devolve true se o clique foi usado.
    func waterClick() -> Bool {
        guard activity == .water else { return false }
        play(.drink)
        addFriendship(2, always: true)
        return true
    }

    /// Animações que um carinho ou um susto podem interromper (as de horário, não).
    private var interruptible: Bool {
        switch activity {
        case .idle, .hoot, .flap, .lookAround, .hop, .yawn, .nest, .puppy, .walking,
             .petted, .headPat, .tickle, .startle, .doze, .welcomeBack:
            return true
        default:
            return false
        }
    }

    func play(_ a: Activity, duration d: Double? = nil) {
        if a == .doze && d == nil { dozeFromAway = false }   // pelo menu: cochilo curto
        activity = a
        started = time
        fired.removeAll()
        lastCycle = -1
        duration = d ?? defaultDuration(a)
        if a == .walking {
            walkDir = Bool.random() ? 1 : -1
            if canWalk?() == false { finish() }
        }
    }

    /// Quadro parado (usado quando as animações estão desligadas).
    func staticFrame() {
        activity = awake ? .idle : .sleeping
        pose = awake ? Pose(lid: evening ? 0.3 : 0) : .asleep
        offset = CGPoint(x: 0, y: awake ? 0 : -0.05)
        tilt = 0; squash = 1; sun = nil; prop = nil
        nest = awake ? 0 : 1
        particles.removeAll()
    }

    private func defaultDuration(_ a: Activity) -> Double {
        switch a {
        case .idle, .sleeping: return 0
        case .sunrise, .sunset: return 4.5
        case .dusk: return 5
        case .walking: return Double.random(in: 3...8)
        case .puppy: return 4.5
        case .petted: return 1.8
        case .hoot: return 2
        case .flap: return 1.4
        case .yawn: return 2.6
        case .lookAround: return 3
        case .hop: return 1.2
        case .nest: return Double.random(in: 60...150)
        case .coffee: return 8
        case .lunch: return 9
        case .snack: return 8
        case .party: return 6
        case .startle: return 1.6
        case .headPat: return 1.6
        case .tickle: return 1.8
        case .dizzy: return 3
        case .doze: return 6
        case .welcomeBack: return 2.2
        case .water: return 20
        case .drink: return 2.6
        case .stretch: return 9
        case .celebrate: return 3
        }
    }

    private func finish() {
        if awake && pendingCelebrate {
            pendingCelebrate = false
            play(.celebrate)
            return
        }
        // pausa do foco: descansa no ninho até o fim da pausa
        let now = clock()
        if awake, let b = breakEnd, now < b, activity != .nest {
            play(.nest, duration: b.timeIntervalSince(now))
            return
        }
        if awake {
            activity = .idle
            switch mood {
            case .animada: nextRandom = time + Double.random(in: 12...45)
            case .preguicosa: nextRandom = time + Double.random(in: 40...120)
            case .curiosa: nextRandom = time + Double.random(in: 20...70)
            }
        } else {
            activity = .sleeping
        }
        started = time
        duration = 0
    }

    // MARK: Quadro a quadro

    func update(_ dt: Double) {
        time += dt
        checkClock()
        checkInteractions(dt)
        if awake && activity == .idle && time >= nextRandom && !focusing { pickRandom() }

        let current = activity
        let t = time - started
        let p = duration > 0 ? CGFloat(min(1, t / duration)) : 0
        let baseLid: CGFloat = (evening ? 0.3 : 0) + (mood == .preguicosa ? 0.12 : 0)

        var pose = Pose()
        pose.lid = awake ? baseLid : 1
        pose.look = awake ? mouseLook : .zero
        var off = CGPoint.zero
        var tilt: CGFloat = 0
        var squash = 1 + 0.012 * CGFloat(sin(time * 2.0))      // respiração
        var sun: (pos: CGFloat, alpha: CGFloat)?
        var nestTarget: CGFloat = awake ? 0 : 1
        var prop: Prop?
        var propPhase: CGFloat = 0
        var stars: CGFloat = 0

        switch activity {
        case .idle:
            break

        case .sleeping:
            pose.lid = 1
            nestTarget = 1
            off.y = -0.05
            squash = 1 + 0.025 * CGFloat(sin(time * 1.2))
            every(1.7) {
                spawn(.zzz, at: CGPoint(x: 0.70, y: 0.82), vel: CGVector(dx: 0.06, dy: 0.10),
                      life: 2.8, size: 0.10 + CGFloat.random(in: 0...0.04))
            }

        case .sunrise:
            // sol nasce atrás e a coruja se espreguiça
            sun = (smooth(0, 0.7, p), 1 - smooth(0.8, 1, p))
            pose.lid = 1 - smooth(0.25, 0.6, p) * (1 - baseLid)
            let stretch = bump(p, 0.35, 0.9)
            squash += 0.12 * stretch
            pose.wing = stretch
            pose.beakOpen = 0.8 * bump(p, 0.4, 0.75)
            nestTarget = 1 - smooth(0.6, 0.95, p)
            off.y = -0.05 * nestTarget

        case .sunset:
            // sol se põe, os olhos vão fechando e ela se aninha
            sun = (1 - smooth(0.1, 1, p), smooth(0, 0.15, p) * (1 - smooth(0.85, 1, p)))
            pose.lid = baseLid + (1 - baseLid) * smooth(0.3, 0.95, p)
            nestTarget = smooth(0.45, 0.9, p)
            off.y = -0.05 * nestTarget

        case .dusk:
            // anoitecer com ela acordada: sol baixando e olhos um pouco mais baixos
            sun = (1 - smooth(0.1, 1, p), smooth(0, 0.15, p) * (1 - smooth(0.85, 1, p)))
            pose.lid = 0.3 * smooth(0.3, 1, p)

        case .walking:
            let phase = time * 9
            tilt = 7 * CGFloat(sin(phase))
            off.y = 0.03 * abs(CGFloat(sin(phase)))
            pose.step = CGFloat(sin(phase))
            pose.look = CGPoint(x: walkDir * 0.7, y: -0.1)
            if moveWindow?(walkDir * 28 * CGFloat(dt)) == false { duration = t }

        case .puppy:
            // olhos grandes e brilhantes, cabeça inclinada, pulinhos e corações
            let k = smooth(0, 0.12, p) * (1 - smooth(0.85, 1, p))
            pose.puppy = k
            pose.lid = 0
            pose.look = CGPoint(x: 0, y: 0.45 * k)
            tilt = 10 * k
            squash += 0.03 * k
            if p < 0.3 { off.y = 0.07 * abs(sin(p / 0.3 * 2 * .pi)) }
            if once("heart", p > 0.35) { spawnHeart() }
            every(0.45) { if k > 0.5 { spawnSparkle() } }

        case .petted:
            pose.happy = true
            off.y = 0.04 * abs(sin(p * 2 * .pi))
            for (i, at) in [0.1, 0.4, 0.7].enumerated() where once("h\(i)", p > CGFloat(at)) { spawnHeart() }

        case .hoot:
            pose.beakOpen = bump(p, 0.1, 0.5) + bump(p, 0.5, 0.9)
            squash += 0.05 * pose.beakOpen
            for (i, at) in [0.2, 0.6].enumerated() where once("n\(i)", p > CGFloat(at)) {
                spawn(.note, at: CGPoint(x: 0.62, y: 0.55), vel: CGVector(dx: 0.14, dy: 0.18), life: 1.6, size: 0.15)
            }

        case .flap:
            pose.wing = abs(sin(p * .pi * 4)) * (1 - smooth(0.85, 1, p))
            off.y = 0.03 * pose.wing

        case .yawn:
            let b = bump(p, 0.1, 0.85)
            pose.beakOpen = b
            pose.lid = max(baseLid, 0.75 * b)
            squash += 0.06 * b
            tilt = -4 * b

        case .lookAround:
            pose.look = CGPoint(x: 0.9 * sin(p * 2 * .pi), y: 0.2 * sin(p * 4 * .pi))
            tilt = 6 * sin(p * 2 * .pi)

        case .hop:
            off.y = 0.08 * abs(sin(p * 2 * .pi))
            squash -= 0.05 * bump(p, 0.45, 0.55) + 0.05 * bump(p, 0.9, 1)

        case .nest:
            nestTarget = 1 - smooth(0.95, 1, p)
            pose.lid = max(baseLid, 0.5)
            off.y = -0.05 * nest

        case .coffee:
            prop = .mug
            let c = cycle(2.5, t)
            propPhase = bump(c.x, 0.3, 0.8)
            pose.lid = max(baseLid, 0.6 * propPhase)          // fecha os olhos no gole
            every(0.5) {
                spawn(.steam, at: CGPoint(x: 0.17 + CGFloat.random(in: -0.02...0.02), y: 0.40 + propPhase * 0.08),
                      vel: CGVector(dx: 0.01, dy: 0.12), life: 1.2, size: 0.04)
            }

        case .lunch:
            prop = .bowl
            let c = cycle(0.8, t)
            let peck = bump(c.x, 0, 1)
            off.y = -0.06 * peck
            pose.look = CGPoint(x: 0, y: -0.7)
            pose.beakOpen = peck > 0.6 ? 0.5 : 0
            if c.new && t > 0.5 { spawnCrumbs(at: CGPoint(x: 0.5, y: 0.14)) }
            if p > 0.9 { pose.happy = true }

        case .snack:
            prop = .cookie
            propPhase = p
            let c = cycle(1.2, t)
            pose.beakOpen = 0.6 * bump(c.x, 0.2, 0.6)
            pose.look = CGPoint(x: 0.7, y: -0.3)
            if c.new && t > 0.8 { spawnCrumbs(at: CGPoint(x: 0.80, y: 0.26)) }

        case .party:
            prop = .partyHat
            pose.happy = p > 0.2 && p < 0.8
            off.y = 0.06 * abs(sin(p * 4 * .pi))
            pose.wing = 0.5 * abs(sin(p * 4 * .pi))
            every(0.12) { if p < 0.8 { spawnConfetti() } }

        case .startle:   // susto: olhos arregalados, penas arrepiadas, pulinho e "!"
            let k = 1 - smooth(0.5, 1, p)
            pose.wide = k
            pose.fluff = k
            pose.lid = 0
            if p < 0.25 { off.y = 0.08 * sin(p / 0.25 * .pi) }
            squash += 0.06 * bump(p, 0, 0.25)
            if once("!", true) {
                spawn(.exclaim, at: CGPoint(x: 0.80, y: 0.95), vel: CGVector(dx: 0, dy: 0.15), life: 1.0, size: 0.18)
            }

        case .headPat:   // cafuné: fecha os olhos e inclina a cabeça
            pose.happy = true
            tilt = 8 * smooth(0, 0.2, p) * (1 - smooth(0.8, 1, p))
            squash -= 0.05 * bump(p, 0, 0.5)
            if once("h", p > 0.3) { spawnHeart() }

        case .tickle:    // cócegas: se contorce rindo
            let fade = 1 - smooth(0.8, 1, p)
            let wiggle = CGFloat(sin(time * 22))
            let flutter = CGFloat(abs(sin(time * 11)))
            pose.happy = true
            tilt = 9 * wiggle * fade
            off.y = 0.02 * abs(wiggle) * fade
            pose.wing = 0.3 * flutter * fade
            pose.beakOpen = 0.5 * flutter * fade
            if once("h", p > 0.5) { spawnHeart() }

        case .dizzy:     // tontura: olhos em espiral, balança e estrelinhas
            let k = smooth(0, 0.1, p) * (1 - smooth(0.85, 1, p))
            let sway = CGFloat(sin(time * 3))
            pose.dizzy = k
            pose.spin = CGFloat(time * 8)
            tilt = 10 * k * sway
            off.x = 0.03 * k * sway
            stars = k

        case .doze:      // você saiu: cochila sentada, a cabeça cai devagar
            pose.lid = 0.88
            tilt = 7 * CGFloat(sin(time * 0.8))
            off.y = -0.02
            squash = 1 + 0.02 * CGFloat(sin(time * 1.2))
            every(3) {
                spawn(.zzz, at: CGPoint(x: 0.68, y: 0.80), vel: CGVector(dx: 0.05, dy: 0.08), life: 2.4, size: 0.07)
            }
            if dozeFromAway ? (userIdleSeconds < 2) : (p >= 1) {
                play(.welcomeBack)
                if dozeFromAway { addFriendship(1, always: true) }   // ela gosta que você voltou
            }

        case .welcomeBack:   // você voltou: acorda assustada e comemora
            pose.wide = 1 - smooth(0, 0.2, p)
            pose.lid = 0
            pose.happy = p > 0.25
            off.y = 0.07 * abs(sin(smooth(0.25, 1, p) * 2 * .pi))
            pose.wing = 0.6 * bump(p, 0.25, 0.9)
            if once("piu", p > 0.3) {
                spawn(.note, at: CGPoint(x: 0.62, y: 0.55), vel: CGVector(dx: 0.14, dy: 0.18), life: 1.6, size: 0.15)
            }

        case .water:     // lembrete: segura o copinho e pula pedindo atenção
            prop = .water
            pose.look = CGPoint(x: 0, y: 0.3)
            pose.puppy = 0.4
            let c4 = t.truncatingRemainder(dividingBy: 4)
            if c4 < 1.2 { off.y = 0.05 * CGFloat(abs(sin(c4 / 1.2 * 2 * .pi))) }
            every(1.2) {
                spawn(.drop, at: CGPoint(x: 0.18, y: 0.50), vel: CGVector(dx: 0, dy: 0.10), life: 1.0, size: 0.05)
            }
            // ignorou: pergunta de novo em 15 minutos
            if p >= 1 { activeSeconds = max(0, Double(max(5, Settings.waterMinutes)) * 60 - 15 * 60) }

        case .stretch:   // levantar e alongar
            if p < 0.3 {
                // primeiro chama: pula olhando para você, com setinhas para cima ("levanta!")
                off.y = 0.06 * abs(sin(p / 0.3 * 3 * .pi))
                pose.look = CGPoint(x: 0, y: 0.5)
                pose.wide = 0.3
                every(0.35) {
                    spawn(.arrow, at: CGPoint(x: CGFloat.random(in: 0.25...0.75), y: 0.95),
                          vel: CGVector(dx: 0, dy: 0.3), life: 0.9, size: 0.12)
                }
            } else {
                // depois alonga: asas para cima, estica o corpo e balança de um lado para o outro
                let k = smooth(0.3, 0.4, p) * (1 - smooth(0.92, 1, p))
                pose.wing = k
                squash += 0.14 * k
                tilt = 10 * k * sin((p - 0.3) / 0.7 * 4 * .pi)
                pose.lid = max(baseLid, 0.6 * k)
                pose.beakOpen = 0.4 * bump(p, 0.35, 0.55)
                if p > 0.92 { pose.happy = true }
            }

        case .celebrate:   // fim do foco ou presente novo
            pose.happy = true
            off.y = 0.07 * abs(sin(p * 3 * .pi))
            pose.wing = 0.6 * abs(sin(p * 3 * .pi))
            every(0.1) { if p < 0.7 { spawnConfetti() } }
            if once("s", p > 0.2) {
                spawnSparkle()
                spawnSparkle()
                spawnHeart()
            }

        case .drink:     // bebe junto
            prop = .water
            propPhase = smooth(0, 0.3, p) * (1 - smooth(0.8, 1, p))
            pose.lid = max(baseLid, 0.7 * propPhase)
            pose.happy = p > 0.85
            if once("h", p > 0.8) { spawnHeart() }
        }

        // piscadas (às vezes duplas)
        if awake && !pose.happy && pose.lid < 0.9 && pose.wide < 0.3 && pose.dizzy < 0.1 {
            if time >= nextBlink {
                blinkEnd = time + 0.13
                nextBlink = time + (Double.random(in: 0...1) < 0.15 ? 0.35 : Double.random(in: 2.5...6.5))
            }
            if time < blinkEnd { pose.lid = 1 }
        }

        // sendo arrastada: bate as asas
        if dragging {
            pose.wing = max(pose.wing, 0.4 + 0.4 * abs(CGFloat(sin(time * 16))))
        }

        // só termina se a animação não trocou neste quadro (ex.: cochilo virou "você voltou")
        if activity == current && duration > 0 && t >= duration { finish() }

        nest += (nestTarget - nest) * CGFloat(min(1, dt * 4))
        sunSpin += CGFloat(dt) * 0.4
        self.pose = pose
        self.offset = off
        self.dizzyStars = stars
        self.starAngle = CGFloat(time * 3)
        self.tilt = tilt
        self.squash = squash
        self.sun = sun
        self.prop = prop
        self.propPhase = propPhase
        updateParticles(CGFloat(dt))
    }

    // MARK: Reações a você (conferidas a cada quadro, são só comparações)

    private func checkInteractions(_ dt: Double) {
        let now = clock()
        // foco terminou: comemora, ganha amizade e começa a pausa
        if let fe = focusEnd, now >= fe {
            focusEnd = nil
            breakEnd = now.addingTimeInterval(OwlAnimator.breakMinutes * 60)
            addFriendship(3, always: true)
            if awake { play(.celebrate) }
            return
        }
        if let be = breakEnd, now >= be { breakEnd = nil }

        guard awake else { return }

        // levantar e alongar: conta o tempo de atividade; se você saiu por 5 min, já descansou
        if userIdleSeconds >= OwlAnimator.stretchResetSeconds {
            stretchActive = 0
        } else if userIdleSeconds < 60 {
            stretchActive += dt
        }
        if Settings.stretchOn && !focusing && activity == .idle
            && stretchActive >= Double(max(5, Settings.stretchMinutes)) * 60 {
            stretchActive = 0
            play(.stretch)
            return
        }

        // lembrete de água: conta só o tempo em que você está mexendo no computador
        if userIdleSeconds < 60 { activeSeconds += dt }
        if Settings.waterOn && !focusing && activity == .idle && activeSeconds >= Double(max(5, Settings.waterMinutes)) * 60 {
            activeSeconds = 0
            play(.water)
            return
        }

        // você saiu: cochila (e comemora quando você voltar)
        if Settings.noticeAway && userIdleSeconds >= OwlAnimator.awaySeconds && (activity == .idle || activity == .nest) {
            dozeFromAway = true
            play(.doze, duration: 0)
            return
        }

        // susto: mouse passou rápido bem perto
        if Settings.reactToMouse && time >= nextStartle && cursorSpeed > OwlAnimator.startleSpeed
            && cursorDistance < OwlAnimator.startleDistance && interruptible
            && activity != .startle && activity != .doze {
            nextStartle = time + 120
            play(.startle)
        }
    }

    // MARK: Escolha aleatória (imprevisível, sem repetir a última)

    private func pickRandom() {
        if Settings.attentionOn && time >= nextAttention {
            nextAttention = time + Double.random(in: 20 * 60...45 * 60)
            play(.puppy)
            return
        }
        // o humor do dia muda o peso de cada animação
        let weights: (Double, Double, Double)
        switch mood {
        case .animada: weights = (2.0, 0.6, 1.0)
        case .preguicosa: weights = (0.6, 3.0, 0.8)
        case .curiosa: weights = (1.0, 1.0, 2.5)
        }
        let (energy, lazy, curious) = weights
        var options: [(Activity, Double)] = [
            (.lookAround, 3 * curious), (.hoot, 2 * energy), (.flap, 2 * energy), (.hop, 1.5 * energy),
            (.nest, 1 * lazy), (.yawn, (evening ? 2 : 0.3) * lazy),
        ]
        if Settings.walkingOn && canWalk?() == true { options.append((.walking, 2.5 * max(energy, curious) / lazy)) }
        options.removeAll { $0.0 == lastRandom }

        let total = options.reduce(0) { $0 + $1.1 }
        var roll = Double.random(in: 0..<total)
        for (a, w) in options {
            roll -= w
            if roll < 0 {
                lastRandom = a
                play(a)
                return
            }
        }
        finish()
    }

    // MARK: Horários (verificados a cada 20 s, não a cada quadro)

    private func checkClock() {
        guard time >= clockCheck else { return }
        clockCheck = time + 20

        let now = Date()
        let day = Calendar.current.ordinality(of: .day, in: .era, for: now) ?? 0
        if day != scheduleDay {
            scheduleDay = day
            refreshMood(now)
            buildSchedule(weekday: Calendar.current.component(.weekday, from: now))
        }

        // pôr e nascer do sol com ela acordada
        let ev = Settings.isEvening(now)
        if ev != evening {
            evening = ev
            if Settings.scheduleOn && awake && (activity == .idle || activity == .nest) {
                play(ev ? .dusk : .sunrise)
            }
        }

        guard Settings.scheduleOn, awake, activity == .idle, !focusing else { return }
        let m = Settings.minutesNow(now)
        for item in schedule where m >= item.fireAt && m <= item.end && !Settings.playedToday(item.key) {
            Settings.markPlayedToday(item.key)
            play(item.activity)
            return
        }
    }

    private func buildSchedule(weekday: Int) {
        let all = [
            ScheduledAnimation(key: "cafe", activity: .coffee, start: 8 * 60 + 30, end: 10 * 60, weekday: nil),
            ScheduledAnimation(key: "almoco", activity: .lunch, start: 12 * 60, end: 13 * 60 + 30, weekday: nil),
            ScheduledAnimation(key: "lanche", activity: .snack, start: 15 * 60 + 30, end: 16 * 60 + 30, weekday: nil),
            ScheduledAnimation(key: "sextou", activity: .party, start: 17 * 60, end: 18 * 60, weekday: 6),
        ]
        schedule = all.filter { $0.weekday == nil || $0.weekday == weekday }.map {
            var item = $0
            item.fireAt = Int.random(in: item.start...max(item.start, item.end - 10))  // minuto sorteado
            return item
        }
    }

    /// Sorteia o humor uma vez por dia (fica salvo, então não muda ao reabrir o app).
    private func refreshMood(_ now: Date) {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: now)
        let day = "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
        if Settings.moodDay != day {
            Settings.mood = Int.random(in: 0...2)
            Settings.moodDay = day
        }
        mood = Mood(rawValue: Settings.mood) ?? .animada
    }

    // MARK: Utilitários de tempo

    /// Executa algo no máximo uma vez por animação, quando a condição ficar verdadeira.
    private func once(_ key: String, _ cond: Bool) -> Bool {
        guard cond, !fired.contains(key) else { return false }
        fired.insert(key)
        return true
    }

    /// Executa algo a cada `interval` segundos.
    private func every(_ interval: Double, _ body: () -> Void) {
        if time >= nextParticle {
            nextParticle = time + interval
            body()
        }
    }

    /// Posição (0...1) dentro de um ciclo repetido e se acabou de começar um ciclo novo.
    private func cycle(_ period: Double, _ t: Double) -> (x: CGFloat, new: Bool) {
        let n = Int(t / period)
        let isNew = n != lastCycle
        lastCycle = n
        return (CGFloat(t.truncatingRemainder(dividingBy: period) / period), isNew)
    }

    // MARK: Partículas

    private func spawn(_ kind: ParticleKind, at: CGPoint, vel: CGVector, life: CGFloat, size: CGFloat, hue: CGFloat = 0) {
        guard particles.count < 40 else { return }       // limite para ficar leve
        particles.append(Particle(kind: kind, pos: at, vel: vel, life: life, size: size, hue: hue))
    }

    private func spawnHeart() {
        spawn(.heart, at: CGPoint(x: CGFloat.random(in: 0.35...0.65), y: 0.92),
              vel: CGVector(dx: CGFloat.random(in: -0.05...0.05), dy: 0.22), life: 1.6, size: 0.12)
    }

    private func spawnSparkle() {
        let x: CGFloat = Bool.random() ? CGFloat.random(in: 0.15...0.30) : CGFloat.random(in: 0.70...0.85)
        spawn(.sparkle, at: CGPoint(x: x, y: CGFloat.random(in: 0.55...0.85)),
              vel: CGVector(dx: 0, dy: 0.03), life: 0.7, size: 0.08)
    }

    private func spawnCrumbs(at p: CGPoint) {
        for _ in 0..<3 {
            spawn(.crumb, at: p, vel: CGVector(dx: CGFloat.random(in: -0.15...0.15), dy: CGFloat.random(in: 0.05...0.15)),
                  life: 0.6, size: 0.025)
        }
    }

    private func spawnConfetti() {
        spawn(.confetti, at: CGPoint(x: CGFloat.random(in: 0.1...0.9), y: 1.1),
              vel: CGVector(dx: CGFloat.random(in: -0.08...0.08), dy: -0.35), life: 1.8, size: 0.04,
              hue: CGFloat.random(in: 0...1))
    }

    private func updateParticles(_ dt: CGFloat) {
        guard !particles.isEmpty else { return }
        for i in particles.indices {
            particles[i].pos.x += particles[i].vel.dx * dt
            particles[i].pos.y += particles[i].vel.dy * dt
            particles[i].age += dt
            if particles[i].kind == .crumb { particles[i].vel.dy -= 0.6 * dt }   // migalha cai
        }
        particles.removeAll { $0.age >= $0.life }
    }
}
