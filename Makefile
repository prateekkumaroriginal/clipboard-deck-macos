APP := dist/ClipboardDeck.app

.PHONY: build test app install

build:
	swift build

test:
	swift test

app:
	./scripts/build-app.sh

install: app
	ditto "$(APP)" "/Applications/ClipboardDeck.app"
	open "/Applications/ClipboardDeck.app"
