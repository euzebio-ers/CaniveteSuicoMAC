import SwiftUI

/// Estado da tela de Preferências que não mora no UserDefaults:
/// módulos ligados/desligados, "Abrir no login" e a permissão de Acessibilidade.
///
/// As configurações simples (sliders, opções) usam `@AppStorage` direto nas
/// views, com as mesmas chaves de `Settings`; os módulos leem esses valores na
/// hora de usar, então tudo vale na hora.
final class PreferencesModel: ObservableObject {

    let modules: [FeatureModule]

    @Published private(set) var hasAccessibility = PermissionsManager.hasAccessibility
    @Published private(set) var loginEnabled = LoginItemManager.isEnabled
    @Published private(set) var loginNeedsApproval = LoginItemManager.needsApproval

    init(modules: [FeatureModule]) {
        self.modules = modules
        // Um módulo mudou de estado (ex.: pelo menu da barra): redesenha.
        NotificationCenter.default.addObserver(self, selector: #selector(moduleChanged),
                                               name: FeatureModule.stateDidChange, object: nil)
    }

    @objc private func moduleChanged() {
        objectWillChange.send()
    }

    /// Relê o que pode ter mudado fora do app (permissão, item de login).
    func refresh() {
        hasAccessibility = PermissionsManager.hasAccessibility
        loginEnabled = LoginItemManager.isEnabled
        loginNeedsApproval = LoginItemManager.needsApproval
    }

    /// Módulos que aparecem como liga/desliga na aba Geral.
    var toggleableModules: [FeatureModule] {
        modules.filter(\.isUserToggleable)
    }

    func binding(for module: FeatureModule) -> Binding<Bool> {
        Binding(get: { module.isEnabled },
                set: { module.setEnabled($0) })
    }

    var loginBinding: Binding<Bool> {
        Binding(get: { [weak self] in self?.loginEnabled ?? false },
                set: { [weak self] in
                    LoginItemManager.setEnabled($0)
                    self?.refresh()
                })
    }

    func openAccessibilitySettings() {
        PermissionsManager.requestAccessibility()
        PermissionsManager.openSettings(.accessibility)
    }
}

/// Tela de Preferências, com quatro abas.
struct PreferencesView: View {
    @ObservedObject var model: PreferencesModel

    var body: some View {
        TabView {
            GeneralTab(model: model)
                .tabItem { Label("Geral", systemImage: "gearshape") }
            CleaningTab()
                .tabItem { Label("Modo limpeza", systemImage: "keyboard") }
            SwitcherTab()
                .tabItem { Label("Alternador", systemImage: "square.on.square") }
            AwakeBrightnessTab(brightnessAvailable: model.modules.contains { $0 is KeyboardBrightnessModule && $0.isAvailable })
                .tabItem { Label("Não dormir e Brilho", systemImage: "sun.max") }
        }
        // Tamanho fixo: um Form agrupado dentro de TabView não tem altura
        // própria, e sem isto a janela encolhia até sobrar só a barra de abas.
        .frame(width: 520, height: 380)
        .padding(20)
    }
}

// MARK: - Geral

private struct GeneralTab: View {
    @ObservedObject var model: PreferencesModel

    var body: some View {
        Form {
            Section {
                ForEach(model.toggleableModules, id: \.id) { module in
                    Toggle(module.isAvailable ? module.title : "\(module.title) (indisponível)",
                           isOn: model.binding(for: module))
                        .disabled(!module.isAvailable)
                }
            } header: {
                Text("Funções")
            } footer: {
                Text("\"Não dormir\" e \"Modo limpeza\" são ligados pelo menu da barra.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Sistema") {
                Toggle("Abrir no login", isOn: model.loginBinding)
                if model.loginNeedsApproval {
                    Text("Aprove o Canivete em Ajustes do Sistema > Geral > Itens de Início.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Label(model.hasAccessibility ? "Acessibilidade: concedida" : "Acessibilidade: não concedida",
                          systemImage: model.hasAccessibility ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(model.hasAccessibility ? Color.green : Color.orange)
                    Spacer()
                    Button("Abrir Ajustes…") { model.openAccessibilitySettings() }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Modo limpeza

private struct CleaningTab: View {
    @AppStorage(Settings.Key.cleaningDimOpacity) private var dimOpacity = Settings.Default.cleaningDimOpacity
    @AppStorage(Settings.Key.cleaningHoldDuration) private var holdDuration = Settings.Default.cleaningHoldDuration

    var body: some View {
        Form {
            Section {
                LabeledSlider(title: "Escurecimento da tela", value: $dimOpacity, range: 0.2...0.8, step: 0.05) {
                    "\(Int(($0 * 100).rounded())) %"
                }
                LabeledSlider(title: "Tempo para desbloquear", value: $holdDuration, range: 0.5...3.0, step: 0.25) {
                    seconds($0)
                }
            } footer: {
                Text("Vale a partir da próxima vez que o modo limpeza for ligado.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Alternador

private struct SwitcherTab: View {
    @AppStorage(Settings.Key.switcherIncludeMinimized) private var includeMinimized = Settings.Default.switcherIncludeMinimized
    @AppStorage(Settings.Key.switcherShowDelay) private var showDelay = Settings.Default.switcherShowDelay

    var body: some View {
        Form {
            Section {
                Toggle("Mostrar janelas minimizadas", isOn: $includeMinimized)
                LabeledSlider(title: "Atraso para mostrar o painel", value: $showDelay, range: 0...0.4, step: 0.05) {
                    $0 == 0 ? "sem atraso" : "\(Int(($0 * 1000).rounded())) ms"
                }
            } footer: {
                Text("Com atraso, um ⌘Tab rápido troca de janela sem o painel piscar. Apps ocultos (⌘H) e janelas em outros Spaces não aparecem.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Não dormir e Brilho

private struct AwakeBrightnessTab: View {
    let brightnessAvailable: Bool

    @AppStorage(Settings.Key.keepAwakeDisplayOn) private var keepDisplayOn = Settings.Default.keepAwakeDisplayOn
    @AppStorage(Settings.Key.brightnessSteps) private var brightnessSteps = Settings.Default.brightnessSteps

    var body: some View {
        Form {
            Section("Não dormir") {
                Toggle("Manter a tela ligada também", isOn: $keepDisplayOn)
            }
            Section {
                Picker("Níveis de brilho", selection: $brightnessSteps) {
                    Text("16 (como o sistema)").tag(16)
                    Text("32 (ajuste mais fino)").tag(32)
                }
                .disabled(!brightnessAvailable)
            } header: {
                Text("Brilho do teclado")
            } footer: {
                if !brightnessAvailable {
                    Text("Indisponível neste Mac.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Auxiliares

/// Slider com título à esquerda e o valor formatado à direita.
private struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String

    init(title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double,
         format: @escaping (Double) -> String) {
        self.title = title
        self._value = value
        self.range = range
        self.step = step
        self.format = format
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(format(value)).monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: $value, in: range, step: step)
        }
    }
}

/// Ex.: 1 → "1 s", 1.25 → "1,25 s".
private func seconds(_ value: Double) -> String {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "pt_BR")
    formatter.maximumFractionDigits = 2
    return "\(formatter.string(from: NSNumber(value: value)) ?? "\(value)") s"
}
