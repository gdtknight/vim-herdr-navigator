#define _POSIX_C_SOURCE 200809L
#ifdef __APPLE__
#define _DARWIN_C_SOURCE
#endif

#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define HERDR_NAV_VERSION "0.1.0-dev"

static bool is_valid_direction(const char *dir) {
    return strcmp(dir, "left") == 0 ||
           strcmp(dir, "down") == 0 ||
           strcmp(dir, "up") == 0 ||
           strcmp(dir, "right") == 0;
}

static bool is_valid_zoom(const char *zoom) {
    return strcmp(zoom, "preserve") == 0 ||
           strcmp(zoom, "disable") == 0 ||
           strcmp(zoom, "unzoom") == 0;
}

static void print_usage(FILE *out) {
    fprintf(out,
            "Usage: herdr-nav [--focus-only] [--key <key>] "
            "[--zoom <preserve|disable|unzoom>] <left|down|up|right>\n");
}

int main(int argc, char **argv) {
    signal(SIGPIPE, SIG_IGN);

    bool focus_only = false;
    const char *key_override = NULL;
    const char *zoom_mode = getenv("HERDR_NAV_ZOOM_BEHAVIOR");
    if (zoom_mode == NULL || zoom_mode[0] == '\0') {
        zoom_mode = "preserve";
    }
    const char *direction = NULL;

    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--version") == 0 || strcmp(argv[i], "-V") == 0) {
            printf("herdr-nav %s (c99)\n", HERDR_NAV_VERSION);
            return 0;
        }
        if (strcmp(argv[i], "--help") == 0 || strcmp(argv[i], "-h") == 0) {
            print_usage(stdout);
            return 0;
        }
        if (strcmp(argv[i], "--focus-only") == 0) {
            focus_only = true;
            continue;
        }
        if (strcmp(argv[i], "--key") == 0) {
            if (i + 1 >= argc || argv[i + 1][0] == '\0') {
                fprintf(stderr, "herdr-nav: --key requires a non-empty value\n");
                return 2;
            }
            key_override = argv[++i];
            continue;
        }
        if (strcmp(argv[i], "--zoom") == 0) {
            if (i + 1 >= argc) {
                fprintf(stderr, "herdr-nav: --zoom requires a value\n");
                return 2;
            }
            zoom_mode = argv[++i];
            continue;
        }
        if (argv[i][0] == '-') {
            fprintf(stderr, "herdr-nav: unknown option: %s\n", argv[i]);
            return 2;
        }
        if (direction != NULL) {
            fprintf(stderr, "herdr-nav: unexpected extra argument: %s\n", argv[i]);
            return 2;
        }
        direction = argv[i];
    }

    if (direction == NULL || !is_valid_direction(direction)) {
        fprintf(stderr, "herdr-nav: invalid or missing direction\n");
        print_usage(stderr);
        return 2;
    }
    if (!is_valid_zoom(zoom_mode)) {
        fprintf(stderr, "herdr-nav: invalid zoom mode: %s\n", zoom_mode);
        return 2;
    }

    (void)focus_only;
    (void)key_override;
    fprintf(stderr, "herdr-nav: socket router not yet implemented (scaffolding stub)\n");
    return 1;
}
