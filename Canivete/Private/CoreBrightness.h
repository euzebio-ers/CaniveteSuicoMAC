// ⚠️ API PRIVADA da Apple — CoreBrightness.framework
//
// Não existe API pública para o brilho do teclado. Aqui declaramos, como um
// @protocol, os métodos da classe privada `KeyboardBrightnessClient` que usamos.
//
// Por que um @protocol e não um @interface?
// Declarar a classe com @interface faria o Swift precisar do símbolo da classe
// na hora de linkar, e não linkamos o CoreBrightness. Com um protocolo, a classe
// é obtida em tempo de execução (`dlopen` + `NSClassFromString`) e, antes de usar
// cada método, conferimos com `respondsToSelector:`. Se a Apple mudar algo numa
// atualização, a função apenas fica indisponível; o app não trava.
//
// Assinaturas conferidas no macOS 27.2 (keyboardID é um uint64).

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@protocol CNVKeyboardBrightnessClient <NSObject>

/// IDs dos teclados com luz de fundo (o embutido costuma ser o único).
/// Começa com "copy": devolve objeto retido (o ARC/Swift cuida disso).
- (nullable NSArray<NSNumber *> *)copyKeyboardBacklightIDs
    NS_SWIFT_NAME(copyKeyboardBacklightIDs());

/// Brilho atual, de 0.0 a 1.0.
- (float)brightnessForKeyboard:(unsigned long long)keyboardID
    NS_SWIFT_NAME(brightness(forKeyboard:));

/// Define o brilho (0.0 a 1.0). Devolve YES se deu certo.
- (BOOL)setBrightness:(float)brightness forKeyboard:(unsigned long long)keyboardID
    NS_SWIFT_NAME(setBrightness(_:forKeyboard:));

/// Se é o teclado embutido do Mac.
- (BOOL)isKeyboardBuiltIn:(unsigned long long)keyboardID
    NS_SWIFT_NAME(isKeyboardBuiltIn(_:));

@end

NS_ASSUME_NONNULL_END
