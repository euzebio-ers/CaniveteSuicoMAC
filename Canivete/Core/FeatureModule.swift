import Cocoa

/// O que um módulo decide fazer com um evento de teclado recebido do event tap.
enum EventDisposition {
    /// Deixa o evento seguir normalmente para o sistema e os apps.
    case passThrough
    /// "Engole" o evento: ninguém mais o recebe.
    case consume
}

/// Classe base de toda funcionalidade do app (brilho, não dormir, limpeza, alternador...).
///
/// Cada módulo:
/// - tem um `id` (usado para salvar se está ligado) e um `title` (texto do menu);
/// - é ligado/desligado pelo menu da barra via `setEnabled(_:)`;
/// - se precisar de teclado, devolve `true` em `wantsKeyboardEvents` e trata os
///   eventos em `handle(_:type:)`. Esse método roda dentro do callback do event tap,
///   então PRECISA ser rápido (nada de trabalho pesado ou bloqueante).
class FeatureModule {
    let id: String
    let title: String

    /// Se o módulo está ligado agora.
    private(set) var isEnabled = false

    /// Sobrescreva com `true` se o módulo precisa receber eventos de teclado.
    var wantsKeyboardEvents: Bool { false }

    /// Sobrescreva com `false` quando o módulo não pode funcionar neste Mac
    /// (ex.: API privada ausente). O menu mostra o item desativado.
    var isAvailable: Bool { true }

    /// Sobrescreva com `true` se o módulo precisa de Acessibilidade para funcionar.
    var requiresAccessibility: Bool { wantsKeyboardEvents }

    private var defaultsKey: String { "module.\(id).enabled" }

    init(id: String, title: String) {
        self.id = id
        self.title = title
    }

    /// Religa o módulo se ele estava ligado na última vez que o app rodou.
    func restoreSavedState() {
        if isAvailable && UserDefaults.standard.bool(forKey: defaultsKey) {
            setEnabled(true)
        }
    }

    /// Liga ou desliga o módulo e salva a escolha.
    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        guard !enabled || isAvailable else {
            Log.modules.error("Módulo \(self.id, privacy: .public) indisponível neste Mac; não foi ligado.")
            return
        }
        isEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: defaultsKey)
        Log.modules.info("Módulo \(self.id, privacy: .public): \(enabled ? "ligado" : "desligado", privacy: .public)")
        if enabled { didEnable() } else { didDisable() }
    }

    /// Chamado ao ligar. Sobrescreva para iniciar recursos.
    func didEnable() {}

    /// Chamado ao desligar. Sobrescreva para liberar recursos.
    func didDisable() {}

    /// Chamado quando o app vai fechar. Por padrão só chama `didDisable()`
    /// (sem mudar a preferência salva, para o módulo voltar ligado depois).
    func shutdown() {
        if isEnabled { didDisable() }
    }

    /// Trata um evento de teclado. Só é chamado se o módulo está ligado
    /// e `wantsKeyboardEvents` é `true`.
    func handle(_ event: CGEvent, type: CGEventType) -> EventDisposition {
        .passThrough
    }
}
