# Atalhos para compilar e rodar o Canivete sem abrir o Xcode.
# Uso: make run      (ou: make run SIGN=-  para assinatura ad-hoc)

PROJECT   := Canivete.xcodeproj
SCHEME    := Canivete
DERIVED   := build/DerivedData
APP       := $(DERIVED)/Build/Products/Debug/Canivete.app
BUNDLE_ID := com.euzebio.canivete

# Identidade de assinatura. Padrão: o certificado local "Canivete Dev".
SIGN ?=
SIGN_FLAG := $(if $(SIGN),CODE_SIGN_IDENTITY="$(SIGN)",)

.PHONY: project build run logs clean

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

## Logs do app em tempo real (inclusive debug).
logs:
	/usr/bin/log stream --predicate 'subsystem == "$(BUNDLE_ID)"' --level debug --style compact

## Apaga os arquivos de build.
clean:
	rm -rf build
