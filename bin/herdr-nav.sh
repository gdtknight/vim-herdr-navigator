#!/bin/sh
set -eu

HERDR_NAV_VERSION="0.1.0-dev"
FOCUS_ONLY=0
KEY_OVERRIDE=""
ZOOM_MODE="${HERDR_NAV_ZOOM_BEHAVIOR:-preserve}"
DIRECTION=""

usage() {
  printf 'Usage: herdr-nav [--focus-only] [--key <key>] [--zoom <preserve|disable|unzoom>] <left|down|up|right>\n'
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --version|-V)
      printf 'herdr-nav %s (sh)\n' "$HERDR_NAV_VERSION"
      exit 0
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    --focus-only)
      FOCUS_ONLY=1
      shift
      ;;
    --key)
      if [ "$#" -lt 2 ] || [ -z "$2" ]; then
        printf 'herdr-nav: --key requires a non-empty value\n' >&2
        exit 2
      fi
      KEY_OVERRIDE="$2"
      shift 2
      ;;
    --zoom)
      if [ "$#" -lt 2 ]; then
        printf 'herdr-nav: --zoom requires a value\n' >&2
        exit 2
      fi
      ZOOM_MODE="$2"
      shift 2
      ;;
    -*)
      printf 'herdr-nav: unknown option: %s\n' "$1" >&2
      exit 2
      ;;
    *)
      if [ -n "$DIRECTION" ]; then
        printf 'herdr-nav: unexpected extra argument: %s\n' "$1" >&2
        exit 2
      fi
      DIRECTION="$1"
      shift
      ;;
  esac
done

case "$DIRECTION" in
  left|down|up|right) ;;
  *)
    printf 'herdr-nav: invalid or missing direction\n' >&2
    usage >&2
    exit 2
    ;;
esac

case "$ZOOM_MODE" in
  preserve|disable|unzoom) ;;
  *)
    printf 'herdr-nav: invalid zoom mode: %s\n' "$ZOOM_MODE" >&2
    exit 2
    ;;
esac

: "$FOCUS_ONLY" "$KEY_OVERRIDE"
printf 'herdr-nav: POSIX sh router not yet implemented (scaffolding stub)\n' >&2
exit 1
