import Foundation

/// Embrulho seguro em volta da classe PRIVADA `KeyboardBrightnessClient`
/// (CoreBrightness.framework). ⚠️ API privada: pode mudar em atualizações do macOS.
///
/// Tudo é conferido antes de usar:
/// 1. o framework carrega com `dlopen`;
/// 2. a classe existe (`NSClassFromString`);
/// 3. o objeto responde a cada método que usamos (`responds(to:)`);
/// 4. existe pelo menos um teclado com luz de fundo.
/// Se algo falhar, `KeyboardBrightnessClient.make()` devolve `nil` e o módulo
/// aparece como indisponível. Nunca chamamos um método que não exista
/// (isso derrubaria o app com "unrecognized selector").
final class KeyboardBrightnessClient {

    private static let frameworkPath =
        "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"

    private static let requiredSelectors = [
        "copyKeyboardBacklightIDs",
        "brightnessForKeyboard:",
        "setBrightness:forKeyboard:",
        "isKeyboardBuiltIn:",
    ]

    private let client: CNVKeyboardBrightnessClient
    /// Teclado que controlamos (o embutido, se houver).
    private let keyboardID: UInt64

    private init(client: CNVKeyboardBrightnessClient, keyboardID: UInt64) {
        self.client = client
        self.keyboardID = keyboardID
    }

    /// Cria o cliente, ou devolve `nil` se a API privada não estiver disponível.
    static func make() -> KeyboardBrightnessClient? {
        guard dlopen(frameworkPath, RTLD_NOW) != nil else {
            Log.modules.error("CoreBrightness: falha no dlopen.")
            return nil
        }
        guard let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else {
            Log.modules.error("CoreBrightness: classe KeyboardBrightnessClient não encontrada.")
            return nil
        }
        let object = cls.init()
        for name in requiredSelectors where !object.responds(to: NSSelectorFromString(name)) {
            Log.modules.error("CoreBrightness: método \(name, privacy: .public) não existe mais.")
            return nil
        }

        // O objeto não declara conformidade ao nosso protocolo, mas já conferimos
        // que ele tem todos os métodos. Para protocolos @objc, a referência é um
        // simples ponteiro de objeto, então o cast direto é seguro aqui.
        let client = unsafeBitCast(object, to: CNVKeyboardBrightnessClient.self)

        let ids = (client.copyKeyboardBacklightIDs() ?? []).map(\.uint64Value)
        guard !ids.isEmpty else {
            Log.modules.error("CoreBrightness: nenhum teclado com luz de fundo encontrado.")
            return nil
        }
        // Prefere o teclado embutido; senão, o primeiro da lista.
        let chosen = ids.first(where: { client.isKeyboardBuiltIn($0) }) ?? ids[0]
        Log.modules.info("CoreBrightness: usando teclado \(chosen, privacy: .public) (de \(ids.count, privacy: .public)).")
        return KeyboardBrightnessClient(client: client, keyboardID: chosen)
    }

    /// Brilho atual (0.0 a 1.0).
    var brightness: Float {
        client.brightness(forKeyboard: keyboardID)
    }

    /// Define o brilho (limitado a 0.0...1.0). Devolve `true` se deu certo.
    @discardableResult
    func setBrightness(_ value: Float) -> Bool {
        let clamped = min(max(value, 0), 1)
        return client.setBrightness(clamped, forKeyboard: keyboardID)
    }
}
