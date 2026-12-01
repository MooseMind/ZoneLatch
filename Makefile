.PHONY: build test install uninstall package status list-layouts logs

build:
	swift build -c release

test:
	swift test

install:
	bash scripts/install.sh

uninstall:
	bash scripts/uninstall.sh

package:
	bash scripts/package-release.sh

status:
	~/Applications/ZoneLatch.app/Contents/MacOS/ZoneLatch --status

list-layouts:
	~/Applications/ZoneLatch.app/Contents/MacOS/ZoneLatch --list-layouts

logs:
	tail -n 50 ~/Library/Logs/ZoneLatch.log
