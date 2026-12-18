VERSION := $(strip $(shell cat VERSION 2>/dev/null || echo 0.1.0))
CC ?= cc
CFLAGS ?= -O2 -std=c99 -Wall -Wextra -Werror
ASAN_CFLAGS ?= -O1 -g -std=c99 -Wall -Wextra -Werror -fsanitize=address,undefined -fno-omit-frame-pointer
CPPFLAGS += -DHERDR_NAV_VERSION=\"$(VERSION)\"
REQUIRE_SHELLCHECK ?= 0
TARGET := bin/herdr-nav
SRC_C := native/herdr_nav.c
FALLBACK_SH := bin/herdr-nav.sh
DESKTOP_SETUP_SH := bin/herdr-desktop-setup.sh

.PHONY: all build build-sh lint check-version test test-asan test-sh-mode test-e2e install-desktop install-desktop-prefix uninstall-desktop clean

all: build

build:
	@mkdir -p bin
	@if command -v "$(CC)" >/dev/null 2>&1 && "$(CC)" $(CPPFLAGS) $(CFLAGS) "$(SRC_C)" -o "$(TARGET)"; then \
		chmod +x "$(TARGET)"; \
		echo "[build] Compiled native C99 router -> $(TARGET)"; \
	else \
		echo "[build] C compiler '$(CC)' unavailable or build failed; falling back to POSIX sh router" >&2; \
		cp "$(FALLBACK_SH)" "$(TARGET)"; \
		chmod +x "$(TARGET)"; \
	fi

build-sh:
	@mkdir -p bin
	@cp "$(FALLBACK_SH)" "$(TARGET)"
	@chmod +x "$(TARGET)"
	@echo "[build-sh] Installed POSIX sh router -> $(TARGET)"

lint:
	@sh -n "$(FALLBACK_SH)"
	@sh -n "$(DESKTOP_SETUP_SH)"
	@for f in tests/*.sh; do [ -f "$$f" ] || continue; sh -n "$$f"; done
	@if command -v shellcheck >/dev/null 2>&1; then \
		shellcheck "$(FALLBACK_SH)" "$(DESKTOP_SETUP_SH)" tests/*.sh; \
	elif [ "$(REQUIRE_SHELLCHECK)" = "1" ]; then \
		echo "[lint] ERROR: shellcheck is required (REQUIRE_SHELLCHECK=1) but not installed" >&2; \
		exit 1; \
	else \
		echo "[lint] shellcheck not installed; skipped (sh -n passed)"; \
	fi
	@echo "[lint] OK"

check-version:
	@if [ ! -f VERSION ]; then \
		echo "[version] VERSION file is missing" >&2; \
		exit 1; \
	fi; \
	expected=$$(tr -d ' \t\r\n' < VERSION); \
	[ -n "$$expected" ] || { echo "[version] VERSION file is empty" >&2; exit 1; }; \
	if [ -n "$${TAG:-}" ] && [ "$${TAG:-}" != "v$$expected" ]; then \
		printf "[version] Tag '%s' does not match VERSION 'v%s'\n" "$${TAG}" "$$expected" >&2; \
		exit 1; \
	fi; \
	grep -Fxq "version = \"$$expected\"" herdr-plugin.toml || { printf '[version] herdr-plugin.toml mismatch (expected %s)\n' "$$expected" >&2; exit 1; }; \
	grep -Fxq "#define HERDR_NAV_VERSION \"$$expected\"" "$(SRC_C)" || { printf '[version] %s mismatch (expected %s)\n' "$(SRC_C)" "$$expected" >&2; exit 1; }; \
	grep -Fxq "HERDR_NAV_VERSION=\"$$expected\"" "$(FALLBACK_SH)" || { printf '[version] %s mismatch (expected %s)\n' "$(FALLBACK_SH)" "$$expected" >&2; exit 1; }; \
	printf '[version] OK (%s)\n' "$$expected"

test: build
	@sh tests/test_scaffold.sh
	@if [ -f tests/test_c_router.py ]; then python3 tests/test_c_router.py; fi
	@if [ -f tests/test_sh_fallback.sh ]; then sh tests/test_sh_fallback.sh; fi
	@if [ -f tests/test_desktop_setup.sh ]; then sh tests/test_desktop_setup.sh; fi
	@if [ -f tests/test_nvim.lua ] && command -v nvim >/dev/null 2>&1; then \
		nvim --headless -u NONE -l tests/test_nvim.lua; \
	fi
	@if [ -f tests/test_vim.vim ] && command -v vim >/dev/null 2>&1; then \
		vim -Nu NONE --not-a-term -es -S tests/test_vim.vim; \
	fi
	@if [ -f tests/test_vim_socket.py ] && command -v vim >/dev/null 2>&1; then \
		python3 tests/test_vim_socket.py; \
	fi

test-asan:
	@mkdir -p bin
	@"$(CC)" $(CPPFLAGS) $(ASAN_CFLAGS) "$(SRC_C)" -o "$(TARGET)"
	@chmod +x "$(TARGET)"
	@echo "[test-asan] Running C99 router suite under ASan + UBSan..."
	@ASAN_OPTIONS="halt_on_error=1:abort_on_error=1" UBSAN_OPTIONS="print_stacktrace=1:halt_on_error=1" \
		python3 tests/test_c_router.py; \
		rc=$$?; \
		rm -rf "$(TARGET).dSYM"; \
		$(MAKE) -s build >/dev/null || { brc=$$?; [ "$$rc" -eq 0 ] && rc=$$brc; }; \
		exit $$rc

test-sh-mode: build-sh
	@echo "[test-sh-mode] Running test suite with forced POSIX sh router..."
	@( \
		sh tests/test_sh_fallback.sh && \
		if command -v nvim >/dev/null 2>&1; then nvim --headless -u NONE -l tests/test_nvim.lua; fi && \
		if command -v vim >/dev/null 2>&1; then vim -Nu NONE --not-a-term -es -S tests/test_vim.vim && python3 tests/test_vim_socket.py; fi \
	); \
	rc=$$?; \
	$(MAKE) -s build >/dev/null || { brc=$$?; [ "$$rc" -eq 0 ] && rc=$$brc; }; \
	exit $$rc

test-e2e: build
	@python3 tests/test_e2e_herdr.py

install-desktop:
	@sh "$(DESKTOP_SETUP_SH)"

install-desktop-prefix:
	@sh "$(DESKTOP_SETUP_SH)" --with-prefix

uninstall-desktop:
	@sh "$(DESKTOP_SETUP_SH)" --uninstall --with-prefix

clean:
	@rm -rf "$(TARGET)" "$(TARGET).dSYM" *.o
