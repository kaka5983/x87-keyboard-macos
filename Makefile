.PHONY: all test release

all: test release

test:
	@bash scripts/test.sh

release:
	@bash scripts/build.sh
