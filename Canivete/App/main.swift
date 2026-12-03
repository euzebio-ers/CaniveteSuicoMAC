import Cocoa

// Ponto de entrada do app.
// Não usamos storyboard/xib: criamos o NSApplication e o delegate à mão.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // reforça o LSUIElement: sem Dock, sem menu de app
app.run()
