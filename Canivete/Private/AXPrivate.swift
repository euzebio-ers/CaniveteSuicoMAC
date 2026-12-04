import ApplicationServices
import Darwin

/// ⚠️ API PRIVADA da Apple — `_AXUIElementGetWindow` (HIServices).
///
/// Dá o `CGWindowID` de uma janela de Acessibilidade (`AXUIElement`). É o que
/// liga a janela "AX" (que sabemos focar) à janela "CG" (que sabemos ordenar
/// pela posição na pilha de janelas).
///
/// A função é procurada em tempo de execução com `dlsym`, em vez de declarada
/// num header: se ela sumir numa atualização do macOS, o app continua abrindo
/// e só a ordenação das janelas fica menos precisa.
enum AXPrivate {

    private typealias GetWindowFunction =
        @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError

    /// RTLD_DEFAULT (procura em todas as bibliotecas já carregadas).
    private static let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)

    private static let getWindowFunction: GetWindowFunction? = {
        guard let symbol = dlsym(rtldDefault, "_AXUIElementGetWindow") else {
            Log.modules.error("API privada _AXUIElementGetWindow não encontrada.")
            return nil
        }
        return unsafeBitCast(symbol, to: GetWindowFunction.self)
    }()

    /// `CGWindowID` da janela, ou `nil` se não for possível obter.
    static func windowID(of element: AXUIElement) -> CGWindowID? {
        guard let function = getWindowFunction else { return nil }
        var id = CGWindowID(0)
        guard function(element, &id) == .success, id != 0 else { return nil }
        return id
    }
}
