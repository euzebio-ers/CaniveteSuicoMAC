import Foundation

/// Configurações do app (tela de Preferências), guardadas no UserDefaults.
///
/// Os módulos leem os valores na hora de usar, então mudanças nas
/// Preferências valem imediatamente, sem reiniciar o app.
/// A tela de Preferências (SwiftUI) usa as mesmas chaves via `@AppStorage`.
enum Settings {

    enum Key {
        static let cleaningDimOpacity = "cleaning.dimOpacity"
        static let cleaningHoldDuration = "cleaning.holdDuration"
        static let switcherIncludeMinimized = "switcher.includeMinimized"
        static let switcherShowDelay = "switcher.showDelay"
        static let keepAwakeDisplayOn = "keepAwake.keepDisplayOn"
        static let brightnessSteps = "brightness.steps"
    }

    /// Valores padrão (os mesmos que o app usava antes das Preferências).
    enum Default {
        static let cleaningDimOpacity = 0.45
        static let cleaningHoldDuration = 1.0
        static let switcherIncludeMinimized = true
        static let switcherShowDelay = 0.1
        static let keepAwakeDisplayOn = false
        static let brightnessSteps = 16
    }

    private static var defaults: UserDefaults { .standard }

    /// Registra os padrões (chamar no início do app).
    static func registerDefaults() {
        defaults.register(defaults: [
            Key.cleaningDimOpacity: Default.cleaningDimOpacity,
            Key.cleaningHoldDuration: Default.cleaningHoldDuration,
            Key.switcherIncludeMinimized: Default.switcherIncludeMinimized,
            Key.switcherShowDelay: Default.switcherShowDelay,
            Key.keepAwakeDisplayOn: Default.keepAwakeDisplayOn,
            Key.brightnessSteps: Default.brightnessSteps,
        ])
    }

    // MARK: - Modo limpeza

    /// Escurecimento do overlay (0,2 a 0,8).
    static var cleaningDimOpacity: Double {
        min(max(defaults.double(forKey: Key.cleaningDimOpacity), 0.2), 0.8)
    }

    /// Tempo de segurar o cadeado para desbloquear (0,5 a 3 s).
    static var cleaningHoldDuration: Double {
        min(max(defaults.double(forKey: Key.cleaningHoldDuration), 0.5), 3.0)
    }

    // MARK: - Alternador

    static var switcherIncludeMinimized: Bool {
        defaults.bool(forKey: Key.switcherIncludeMinimized)
    }

    /// Atraso antes de o painel aparecer (0 a 0,4 s).
    static var switcherShowDelay: Double {
        min(max(defaults.double(forKey: Key.switcherShowDelay), 0), 0.4)
    }

    // MARK: - Não dormir

    static var keepAwakeDisplayOn: Bool {
        get { defaults.bool(forKey: Key.keepAwakeDisplayOn) }
        set { defaults.set(newValue, forKey: Key.keepAwakeDisplayOn) }
    }

    // MARK: - Brilho do teclado

    /// Quantidade de níveis do brilho (16 ou 32).
    static var brightnessSteps: Int {
        defaults.integer(forKey: Key.brightnessSteps) == 32 ? 32 : 16
    }
}
