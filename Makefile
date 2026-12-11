VERSION := $(strip $(shell cat VERSION 2>/dev/null || echo 0.1.0))
CC ?= cc
CFLAGS ?= -O2 -std=c99 -Wall -Wextra -Werror
CPPFLAGS += -DHERDR_NAV_VERSION=\"$(VERSION)\"
TARGET := bin/herdr-nav
SRC_C := native/herdr_nav.c
FALLBACK_SH := bin/herdr-nav.sh

.PHONY: all build build-sh lint test test-e2e clean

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
	@for f in tests/*.sh; do [ -f "$$f" ] && sh -n "$$f"; done
	@if command -v shellcheck >/dev/null 2>&1; then \
		shellcheck "$(FALLBACK_SH)" tests/*.sh; \
	else \
		echo "[lint] shellcheck not installed; skipped (sh -n passed)"; \
	fi
	@echo "[lint] OK"

test: build
	@sh tests/test_scaffold.sh
	@if [ -f tests/test_c_router.py ]; then python3 tests/test_c_router.py; fi
	@if [ -f tests/test_sh_fallback.sh ]; then sh tests/test_sh_fallback.sh; fi
	@if [ -f tests/test_nvim.lua ] && command -v nvim >/dev/null 2>&1; then \
		nvim --headless -u NONE -l tests/test_nvim.lua; \
	fi
	@if [ -f tests/test_vim.vim ] && command -v vim >/dev/null 2>&1; then \
		vim -Nu NONE --not-a-term -es -S tests/test_vim.vim; \
	fi
	@if [ -f tests/test_vim_socket.py ] && command -v vim >/dev/null 2>&1; then \
		python3 tests/test_vim_socket.py; \
	fi

test-e2e: build
	@python3 tests/test_e2e_herdr.py

clean:
	@rm -f "$(TARGET)" *.o
