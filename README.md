<div align="center">

<img src="Design/LogoQuadrado.png" width="128" alt="Ícone do Canivete">

# Canivete

**Um canivete suíço na barra de menus do macOS.**
Brilho do teclado no fn+F1/F2, modo "não dormir", modo limpeza e um ⌘Tab que alterna entre *janelas*, tudo num app leve e nativo.

![macOS 13+](https://img.shields.io/badge/macOS-13%2B-000000?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![AppKit + SwiftUI](https://img.shields.io/badge/UI-AppKit%20%2B%20SwiftUI-1575F9)
![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-nativo-3B4DB3)
![Licença MIT](https://img.shields.io/badge/licen%C3%A7a-MIT-green)

</div>

<p align="center">
  <img src="docs/images/alternador.png" width="760" alt="Alternador de janelas no ⌘Tab, com um ícone por janela">
</p>

---

## ✨ Funções

| | Função | Como usar |
|---|---|---|
| 💡 | **Brilho do teclado** | `fn+F1` diminui e `fn+F2` aumenta o brilho da luz do teclado. O HUD aparece no alto da tela, abaixo do notch, igual ao do brilho da tela; com o mouse em cima ele vira um slider para ajuste fino. 16 ou 32 níveis. |
| ☕ | **Não dormir** | Pelo menu: indefinidamente, 30 min, 1 h, 2 h ou 4 h. Opcionalmente mantém a tela ligada. O ícone da barra vira uma xícara enquanto está ativo. **Atalho:** clique direito no ícone liga sem limite e com a tela ligada; outro clique direito desliga tudo. |
| 🧽 | **Modo limpeza** | Bloqueia o teclado (inclusive teclas de mídia) e escurece as telas para limpar sem apertar nada sem querer. O trackpad continua livre: para sair, clique e segure o cadeado. |
| 🪟 | **Alternador de janelas** | Substitui o `⌘Tab` nativo com o mesmo visual, mas com **um ícone por janela**, na ordem de uso recente (inclusive minimizadas e janelas do mesmo app). Painel no monitor onde está o mouse. |
| ⚙️ | **Preferências** | `⌘,` no menu: liga/desliga as funções, abrir no login, intensidade do escurecimento, tempo do cadeado, atraso do painel e mais. |

### Atalhos do alternador

| Tecla | Ação |
|---|---|
| `⌘Tab` | Abre o painel e avança |
| `⌘⇧Tab` · `` ⌘` `` · `←` | Volta |
| `→` | Avança |
| Soltar `⌘` · `Return` | Foca a janela escolhida |
| `Esc` | Cancela |
| Mouse | Passe por cima e clique num ícone |

Um `⌘Tab` rápido (apertar e soltar) volta para a janela anterior sem mostrar o painel. Desligar o alternador devolve o `⌘Tab` do macOS.

---

## 📸 Capturas

<table>
  <tr>
    <td align="center" width="50%"><img src="docs/images/menu.png" width="360" alt="Menu da barra"><br><sub>Menu na barra de menus</sub></td>
    <td align="center" width="50%"><img src="docs/images/preferencias.png" width="400" alt="Preferências"><br><sub>Preferências (⌘,)</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/modo-limpeza.png" width="400" alt="Modo limpeza"><br><sub>Modo limpeza: segure o cadeado para sair</sub></td>
    <td align="center"><img src="docs/images/brilho-hud.png" width="300" alt="HUD do brilho do teclado"><br><img src="docs/images/brilho-hud-slider.png" width="300" alt="HUD do brilho com o mouse em cima"><br><sub>HUD do brilho do teclado: níveis e, com o mouse em cima, slider</sub></td>
  </tr>
</table>

---

## 📦 Requisitos

- macOS 13 Ventura ou mais novo (testado no macOS 27)
- Xcode 26+ (usa o SDK do macOS 26 para o efeito de vidro) e [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- Permissão de **Acessibilidade** (pedida no primeiro uso)

## 🚀 Compilar e rodar

```bash
git clone https://github.com/euzebio-ers/canivete-macos.git
cd canivete-macos
make run
```

O `make` gera o projeto do Xcode a partir do `project.yml`, compila e abre o app (uma instância só). Outros comandos:

| Comando | O que faz |
|---|---|
| `make project` | Gera o `Canivete.xcodeproj` (ele não vai para o git) |
| `make build` | Compila em Debug |
| `make run` | Compila, fecha a instância antiga e abre o app |
| `make install` | Compila em Release e instala em `/Applications` (versão do dia a dia) |
| `make logs` | Mostra os logs do app em tempo real |
| `make clean` | Apaga a pasta `build/` |

### Assinatura

O projeto assina com um certificado local autoassinado chamado **"Canivete Dev"**. Assim a assinatura não muda entre builds e o macOS **não pede a permissão de Acessibilidade de novo** a cada compilação.

Para criar o seu: *Acesso às Chaves → Assistente de Certificado → Criar um Certificado…*, nome `Canivete Dev`, tipo **Assinatura de Código**.

Sem o certificado, dá para compilar com assinatura ad-hoc (aí a permissão precisa ser dada de novo a cada build):

```bash
make run SIGN=-
```

Se a permissão "travar" depois de trocar de certificado:

```bash
tccutil reset Accessibility com.euzebio.canivete
```

---

## 🔐 Permissões e APIs privadas

| Item | Para quê |
|---|---|
| **Acessibilidade** | Event tap de teclado (atalhos, bloqueio do modo limpeza) e para listar e focar janelas de outros apps. |
| ⚠️ **CoreBrightness** (privada) | `KeyboardBrightnessClient` para ler e mudar o brilho do teclado. Carregada em tempo de execução: se sumir numa versão do macOS, a função aparece como indisponível em vez de travar o app. |
| ⚠️ **`_AXUIElementGetWindow`** (privada) | Liga uma janela da Acessibilidade ao seu número de janela, para ordenar por uso recente. |

O app roda **sem App Sandbox** (o event tap e a Acessibilidade não funcionam dentro dele) e por isso não é distribuível pela App Store.

---

## 🏗️ Arquitetura

- **Um único event tap** (`EventTapManager`) recebe o teclado e repassa os eventos aos módulos ligados, em ordem. O primeiro que "engolir" o evento encerra a cadeia. O tap se religa sozinho se o sistema o desligar.
- **Cada função é um módulo** (`FeatureModule`) independente, com seu próprio item de menu, estado salvo e tratamento de teclado.
- O trabalho pesado (Acessibilidade, CoreBrightness) roda **fora do callback do tap**, em filas próprias, para nunca atrasar o teclado.

```
Canivete/
├── App/            ciclo de vida, menu da barra, Info.plist
├── Core/           event tap, módulo base, permissões, login, configurações, logs
├── Modules/
│   ├── KeyboardBrightness/   brilho do teclado + HUD
│   ├── KeepAwake/            não dormir (IOKit power assertions)
│   ├── CleaningMode/         overlay + cadeado de desbloqueio
│   ├── WindowSwitcher/       ⌘Tab: lista, painel, foco e ordem de uso
│   └── EventLogger/          diagnóstico de teclas (só no build Debug)
├── Preferences/    janela de Preferências (SwiftUI)
├── Private/        declarações de APIs privadas
└── Resources/      ícone do app e da barra de menus
Design/             artes do logo (SVG e PNG)
docs/images/        capturas usadas neste README
project.yml         definição do projeto (XcodeGen)
```

Os logs usam o subsistema `com.euzebio.canivete`:

```bash
/usr/bin/log stream --predicate 'subsystem == "com.euzebio.canivete"' --level debug
```

---

## ⚠️ Limitações conhecidas

- O alternador não mostra janelas em **outros Spaces** (a API pública de Acessibilidade não as enxerga) nem apps ocultos com `⌘H`.
- Com "Usar F1, F2 etc. como teclas de função padrão" ligado, `F1`/`F2` sozinhos também mexem no brilho enquanto o módulo estiver ligado.
- O modo limpeza não bloqueia o teclado quando há um campo de senha ativo (entrada segura do macOS); nesse caso ele avisa e não liga.
- "Não dormir" não mantém o Mac acordado com a tampa fechada.

---

## 🗺️ Histórico

- [x] **Fase 1** — base: barra de menus, event tap central, permissões, abrir no login
- [x] **Fase 2** — brilho do teclado com `fn+F1` / `fn+F2`
- [x] **Fase 3** — modo "não dormir"
- [x] **Fase 4** — modo limpeza
- [x] **Fase 5** — alternador de janelas no `⌘Tab`
- [x] **Fase 6** — Preferências, ordem de uso recente, vários monitores

---

## 📄 Licença

[MIT](LICENSE) © 2026 Euzébio Souza
