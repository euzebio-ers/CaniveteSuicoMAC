# Atalhos para compilar e rodar o Canivete sem abrir o Xcode.
# A pasta de build termina em ".noindex" para o Spotlight não listar cópias do app.
# Uso: make run      (ou: make run SIGN=-  para assinatura ad-hoc)

PROJECT   := Canivete.xcodeproj
SCHEME    := Canivete
DERIVED   := build/DerivedData.noindex
APP       := $(DERIVED)/Build/Products/Debug/Canivete.app
BUNDLE_ID := com.euzebio.canivete

# Identidade de assinatura. Padrão: o certificado local "Canivete Dev".
SIGN ?=
SIGN_FLAG := $(if $(SIGN),CODE_SIGN_IDENTITY="$(SIGN)",)

RELEASE_APP := $(DERIVED)/Build/Products/Release/Canivete.app
INSTALL_DIR := /Applications

.PHONY: project build run install logs clean

## Gera o Canivete.xcodeproj a partir do project.yml (XcodeGen).
project:
	xcodegen generate

## Compila em Debug.
build: project
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration Debug \
		-derivedDataPath $(DERIVED) $(SIGN_FLAG) build | grep -E "error:|warning:|BUILD" || true
	@test -d "$(APP)"

## Compila, fecha a instância antiga (só pode haver uma) e abre o app.
run: build
	-@osascript -e 'quit app id "$(BUNDLE_ID)"' 2>/dev/null
	-@sleep 1; pkill -x Canivete || true
	open "$(APP)"

## Compila em Release e instala em /Applications (versão do dia a dia).
install: project
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration Release \
		-derivedDataPath $(DERIVED) $(SIGN_FLAG) build | grep -E "error:|BUILD" || true
	@test -d "$(RELEASE_APP)"
	-@osascript -e 'quit app id "$(BUNDLE_ID)"' 2>/dev/null
	-@sleep 1; pkill -x Canivete || true
	rm -rf "$(INSTALL_DIR)/Canivete.app"
	ditto "$(RELEASE_APP)" "$(INSTALL_DIR)/Canivete.app"
	open "$(INSTALL_DIR)/Canivete.app"

## Logs do app em tempo real (inclusive debug).
logs:
	/usr/bin/log stream --predicate 'subsystem == "$(BUNDLE_ID)"' --level debug --style compact

## Apaga os arquivos de build.
clean:
	rm -rf build
