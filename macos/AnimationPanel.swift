import AppKit

// MARK: - Painel das animações (abre ao clicar na orelha esquerda, a sem brinco)

final class AnimationPanelController: NSViewController {
    weak var app: AppDelegate?

    private let master = NSSwitch()
    private let walking = NSButton(checkboxWithTitle: "Passear pela tela", target: nil, action: nil)
    private let attention = NSButton(checkboxWithTitle: "Chamar atenção de vez em quando", target: nil, action: nil)
    private let mouse = NSButton(checkboxWithTitle: "Reagir ao mouse (susto, cócegas, tontura)", target: nil, action: nil)
    private let away = NSButton(checkboxWithTitle: "Cochilar quando eu sair e comemorar na volta", target: nil, action: nil)
    private let water = NSButton(checkboxWithTitle: "Lembrete de água", target: nil, action: nil)
    private let waterMinutes = NSPopUpButton()
    private let waterChoices = [30, 45, 60, 90]
    private let stretch = NSButton(checkboxWithTitle: "Levantar e alongar", target: nil, action: nil)
    private let stretchMinutes = NSPopUpButton()
    private let stretchChoices = [30, 45, 50, 60]
    private let focusButton = NSButton(title: "Começar foco (25 min)", target: nil, action: nil)
    private let moodLabel = NSTextField(labelWithString: "")
    private let friendshipLabel = NSTextField(wrappingLabelWithString: "")
    private let accessoryPopup = NSPopUpButton()
    private let schedule = NSButton(checkboxWithTitle: "Animações por horário (café, almoço, lanche, sol)",
                                    target: nil, action: nil)
    private let sizeControl = NSSegmentedControl(labels: OwlSize.allCases.map { $0.title },
                                                 trackingMode: .selectOne, target: nil, action: nil)
    private let playPopup = NSPopUpButton(frame: .zero, pullsDown: true)

    /// Animações que dá para ver na hora, pelo menu "Ver agora".
    private let playable: [(String, Activity)] = [
        ("Carinha de filhote", .puppy), ("Piar", .hoot), ("Bater asas", .flap), ("Pulinho", .hop),
        ("Olhar em volta", .lookAround), ("Bocejar", .yawn), ("Descansar no ninho", .nest),
        ("Passear", .walking), ("Café", .coffee), ("Almoço", .lunch), ("Lanche", .snack),
        ("Festa de sexta", .party), ("Nascer do sol", .sunrise), ("Pôr do sol", .dusk),
        ("Susto", .startle), ("Cafuné", .headPat), ("Cócegas", .tickle), ("Tontura", .dizzy),
        ("Cochilo", .doze), ("Você voltou", .welcomeBack), ("Pedir água", .water),
        ("Levantar e alongar", .stretch), ("Comemorar", .celebrate),
    ]

    override func loadView() {
        let title = NSTextField(labelWithString: "Animações")
        title.font = .boldSystemFont(ofSize: 13)
        master.target = self
        master.action = #selector(masterChanged)
        let header = NSStackView(views: [title, NSView(), master])
        header.distribution = .fill

        for box in [walking, attention, schedule, mouse, away, water] {
            box.target = self
            box.action = #selector(optionsChanged)
        }
        waterMinutes.addItems(withTitles: waterChoices.map { "a cada \($0) min" })
        waterMinutes.target = self
        waterMinutes.action = #selector(optionsChanged)
        let waterRow = NSStackView(views: [water, waterMinutes])
        stretch.target = self
        stretch.action = #selector(optionsChanged)
        stretchMinutes.addItems(withTitles: stretchChoices.map { "a cada \($0) min" })
        stretchMinutes.target = self
        stretchMinutes.action = #selector(optionsChanged)
        let stretchRow = NSStackView(views: [stretch, stretchMinutes])

        // foco (pomodoro), humor do dia e amizade
        focusButton.bezelStyle = .rounded
        focusButton.target = self
        focusButton.action = #selector(focusClicked)
        friendshipLabel.preferredMaxLayoutWidth = 300
        accessoryPopup.target = self
        accessoryPopup.action = #selector(accessoryChanged)
        let accessoryRow = NSStackView(views: [NSTextField(labelWithString: "Usando"), accessoryPopup])

        sizeControl.target = self
        sizeControl.action = #selector(sizeChanged)
        let sizeRow = NSStackView(views: [NSTextField(labelWithString: "Tamanho"), sizeControl])

        playPopup.addItem(withTitle: "Ver uma animação agora…")
        playPopup.addItems(withTitles: playable.map { $0.0 })
        playPopup.target = self
        playPopup.action = #selector(playChosen)

        let hint = NSTextField(wrappingLabelWithString:
            "Desligadas, a coruja fica parada e não usa processamento.")
        hint.textColor = .secondaryLabelColor
        hint.font = .systemFont(ofSize: 11)

        let stack = NSStackView(views: [header, walking, attention, schedule, mouse, away, waterRow, stretchRow,
                                        focusButton, moodLabel, friendshipLabel, accessoryRow,
                                        sizeRow, playPopup, hint])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        stack.widthAnchor.constraint(equalToConstant: 330).isActive = true
        header.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28).isActive = true
        view = stack
        loadValues()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        loadValues()
    }

    private func loadValues() {
        master.state = Settings.animationsOn ? .on : .off
        walking.state = Settings.walkingOn ? .on : .off
        attention.state = Settings.attentionOn ? .on : .off
        schedule.state = Settings.scheduleOn ? .on : .off
        mouse.state = Settings.reactToMouse ? .on : .off
        away.state = Settings.noticeAway ? .on : .off
        water.state = Settings.waterOn ? .on : .off
        waterMinutes.selectItem(at: waterChoices.firstIndex(of: Settings.waterMinutes) ?? 2)
        stretch.state = Settings.stretchOn ? .on : .off
        stretchMinutes.selectItem(at: stretchChoices.firstIndex(of: Settings.stretchMinutes) ?? 2)
        let focusing = app?.animator.focusing ?? false
        focusButton.title = focusing ? "Parar o foco" : "Começar foco (25 min)"
        moodLabel.stringValue = "Humor de hoje: \(app?.animator.mood.title ?? "")"
        let points = Settings.friendship
        if let (item, missing) = Accessory.next(points) {
            friendshipLabel.stringValue = "Amizade: \(points) ♥ · próximo presente: \(item.title) em \(missing)"
        } else {
            friendshipLabel.stringValue = "Amizade: \(points) ♥ · ganhou todos os presentes!"
        }
        let unlocked = Accessory.unlocked(points)
        accessoryPopup.removeAllItems()
        accessoryPopup.addItems(withTitles: [Accessory.none.title] + unlocked.map { $0.title })
        accessoryPopup.selectItem(at: (unlocked.firstIndex(of: Settings.accessory) ?? -1) + 1)
        sizeControl.selectedSegment = Settings.size.rawValue
        refreshEnabled()
    }

    private func refreshEnabled() {
        let on = master.state == .on
        for c in [walking, attention, schedule, mouse, away, water, waterMinutes, stretch, stretchMinutes,
                  focusButton] as [NSControl] { c.isEnabled = on }
        playPopup.isEnabled = on
        preferredContentSize = view.fittingSize
    }

    @objc private func masterChanged() {
        Settings.animationsOn = master.state == .on
        refreshEnabled()
        app?.applyAnimationSettings()
    }

    @objc private func optionsChanged() {
        Settings.walkingOn = walking.state == .on
        Settings.attentionOn = attention.state == .on
        Settings.scheduleOn = schedule.state == .on
        Settings.reactToMouse = mouse.state == .on
        Settings.noticeAway = away.state == .on
        Settings.waterOn = water.state == .on
        let wi = waterMinutes.indexOfSelectedItem
        if wi >= 0 && wi < waterChoices.count { Settings.waterMinutes = waterChoices[wi] }
        Settings.stretchOn = stretch.state == .on
        let si = stretchMinutes.indexOfSelectedItem
        if si >= 0 && si < stretchChoices.count { Settings.stretchMinutes = stretchChoices[si] }
    }

    @objc private func focusClicked() {
        app?.animationPopover.close()
        app?.toggleFocus()
    }

    /// Escolhe qual presente ela usa (só os já ganhos aparecem na lista).
    @objc private func accessoryChanged() {
        let i = accessoryPopup.indexOfSelectedItem
        let unlocked = Accessory.unlocked(Settings.friendship)
        Settings.accessory = (i <= 0 || i > unlocked.count) ? .none : unlocked[i - 1]
        app?.owl.needsDisplay = true
    }

    @objc private func sizeChanged() {
        Settings.size = OwlSize(rawValue: sizeControl.selectedSegment) ?? .small
        app?.applySize()
    }

    @objc private func playChosen() {
        let i = playPopup.indexOfSelectedItem - 1          // o item 0 é o título
        guard i >= 0, i < playable.count else { return }
        app?.animationPopover.close()          // fecha antes: com o painel aberto ela não passeia
        app?.playNow(playable[i].1)
    }
}
