APP := dist/ClipboardDeck.app

.PHONY: build test app install run

build:
	swift build

# Runs the history, search, and shortcut checks. Uses a plain executable
# because the Command Line Tools ship neither XCTest nor swift-testing.
test:
	swift run ClipboardDeckChecks

app: test
	./scripts/build-app.sh

install: app
	ditto "$(APP)" "/Applications/ClipboardDeck.app"
	open "/Applications/ClipboardDeck.app"

# Opens the popup with a throwaway history in .build/dev-data.
run: app
	CLIPBOARD_DECK_DATA_DIR="$(CURDIR)/.build/dev-data" "$(APP)/Contents/MacOS/ClipboardDeck" --open
