#define _POSIX_C_SOURCE 200809L
#ifdef __APPLE__
#define _DARWIN_C_SOURCE
#include <mach-o/dyld.h>
#endif

#include <ctype.h>
#include <errno.h>
#include <limits.h>
#include <regex.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/un.h>
#include <unistd.h>

#ifndef HERDR_NAV_VERSION
#define HERDR_NAV_VERSION "0.1.0"
#endif
#define MAX_RESP_BYTES 65536
#define MAX_REQ_BYTES 2048
#define MAX_JSON_DEPTH 32
#define MAX_STR_TOKEN 512
#define MAX_LAYOUT_PANES 64
#define SOCK_TIMEOUT_US 200000

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

static const char *VIM_RE_PATTERN = "^g?(view|l?n?vim?x?)(diff)?$";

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

static bool is_valid_at_edge(const char *mode) {
    return strcmp(mode, "stop") == 0 ||
           strcmp(mode, "wrap") == 0;
}

static bool is_valid_action(const char *action) {
    return strcmp(action, "focus") == 0 ||
           strcmp(action, "resize") == 0 ||
           strcmp(action, "swap") == 0;
}

/* Strict RFC 8259 positive finite decimal string (0 < v <= 100). */
static bool is_valid_amount_str(const char *s) {
    if (s == NULL || s[0] == '\0') {
        return false;
    }
    size_t len = strlen(s);
    if (len > 32) {
        return false;
    }
    const char *p = s;
    if (*p == '0') {
        p++;
        if (*p != '.') {
            return false;
        }
    } else if (*p >= '1' && *p <= '9') {
        while (*p >= '0' && *p <= '9') {
            p++;
        }
    } else {
        return false;
    }
    if (*p == '.') {
        p++;
        if (*p < '0' || *p > '9') {
            return false;
        }
        while (*p >= '0' && *p <= '9') {
            p++;
        }
    }
    if (*p != '\0') {
        return false;
    }
    char *end = NULL;
    double v = strtod(s, &end);
    if (end != p || !(v > 0.0 && v <= 100.0)) {
        return false;
    }
    return true;
}

static const char *default_key_for_dir(const char *dir) {
    if (strcmp(dir, "left") == 0) return "ctrl+h";
    if (strcmp(dir, "down") == 0) return "ctrl+j";
    if (strcmp(dir, "up") == 0) return "ctrl+k";
    return "ctrl+l";
}

static void print_usage(FILE *out) {
    fprintf(out,
            "Usage: herdr-nav [--focus-only] [--action <focus|resize|swap>] "
            "[--amount <float>] [--key <key>] "
            "[--zoom <preserve|disable|unzoom>] [--at-edge <stop|wrap>] "
            "<left|down|up|right>\n");
}

/* ---------- Safe JSON String Escaping ---------- */

static bool append_raw(char *dst, size_t cap, size_t *pos, const char *s) {
    size_t len = strlen(s);
    if (*pos + len >= cap) {
        return false;
    }
    memcpy(dst + *pos, s, len);
    *pos += len;
    dst[*pos] = '\0';
    return true;
}

static bool append_json_string(char *dst, size_t cap, size_t *pos, const char *s) {
    if (!append_raw(dst, cap, pos, "\"")) {
        return false;
    }
    for (const unsigned char *p = (const unsigned char *)s; *p != '\0'; p++) {
        char esc[8];
        if (*p == '"') {
            if (!append_raw(dst, cap, pos, "\\\"")) return false;
        } else if (*p == '\\') {
            if (!append_raw(dst, cap, pos, "\\\\")) return false;
        } else if (*p == '\b') {
            if (!append_raw(dst, cap, pos, "\\b")) return false;
        } else if (*p == '\f') {
            if (!append_raw(dst, cap, pos, "\\f")) return false;
        } else if (*p == '\n') {
            if (!append_raw(dst, cap, pos, "\\n")) return false;
        } else if (*p == '\r') {
            if (!append_raw(dst, cap, pos, "\\r")) return false;
        } else if (*p == '\t') {
            if (!append_raw(dst, cap, pos, "\\t")) return false;
        } else if (*p < 0x20) {
            snprintf(esc, sizeof(esc), "\\u%04x", (unsigned int)*p);
            if (!append_raw(dst, cap, pos, esc)) return false;
        } else {
            if (*pos + 1 >= cap) return false;
            dst[(*pos)++] = (char)*p;
            dst[*pos] = '\0';
        }
    }
    return append_raw(dst, cap, pos, "\"");
}

static bool append_pane_id_field(char *dst, size_t cap, size_t *pos, const char *pane_id) {
    if (!append_raw(dst, cap, pos, "\"pane_id\":")) {
        return false;
    }
    if (pane_id == NULL || pane_id[0] == '\0') {
        return append_raw(dst, cap, pos, "null");
    }
    return append_json_string(dst, cap, pos, pane_id);
}

/* ---------- Process Name Matching ---------- */

typedef struct {
    regex_t vim_re;
    bool has_pass_re;
    regex_t pass_re;
} Matcher;

static bool matcher_init(Matcher *m) {
    memset(m, 0, sizeof(*m));
    if (regcomp(&m->vim_re, VIM_RE_PATTERN, REG_EXTENDED | REG_ICASE | REG_NOSUB) != 0) {
        return false;
    }
    const char *pass_env = getenv("HERDR_NAV_PASSTHROUGH_RE");
    if (pass_env != NULL && pass_env[0] != '\0') {
        if (regcomp(&m->pass_re, pass_env, REG_EXTENDED | REG_ICASE | REG_NOSUB) == 0) {
            m->has_pass_re = true;
        } else {
            fprintf(stderr,
                    "herdr-nav: ignoring invalid HERDR_NAV_PASSTHROUGH_RE regex\n");
        }
    }
    return true;
}

static void matcher_free(Matcher *m) {
    regfree(&m->vim_re);
    if (m->has_pass_re) {
        regfree(&m->pass_re);
    }
}

static bool matcher_test_candidate(const Matcher *m, const char *raw, bool strip_path) {
    if (raw == NULL || raw[0] == '\0') {
        return false;
    }
    const char *s = raw;
    if (strip_path) {
        const char *slash = strrchr(s, '/');
        if (slash != NULL && slash[1] != '\0') {
            s = slash + 1;
        }
        while (*s == '-') {
            s++;
        }
    }
    if (*s == '\0') {
        return false;
    }

    char lower[MAX_STR_TOKEN];
    size_t len = strlen(s);
    if (len >= sizeof(lower)) {
        len = sizeof(lower) - 1;
    }
    for (size_t i = 0; i < len; i++) {
        lower[i] = (char)tolower((unsigned char)s[i]);
    }
    lower[len] = '\0';

    if (regexec(&m->vim_re, lower, 0, NULL, 0) == 0) {
        return true;
    }
    if (m->has_pass_re && regexec(&m->pass_re, lower, 0, NULL, 0) == 0) {
        return true;
    }
    return false;
}

/* ---------- Strict Path-Aware Recursive-Descent JSON Parser ---------- */

typedef struct {
    char pane_id[MAX_STR_TOKEN];
    bool focused;
    int x;
    int y;
    int width;
    int height;
    bool has_x;
    bool has_y;
    bool has_w;
    bool has_h;
} LayoutPane;

typedef struct {
    const Matcher *matcher;
    bool has_error;
    bool process_matched;
    bool has_resolved_pane_id;
    char resolved_pane_id[MAX_STR_TOKEN];
    bool has_zoomed;
    bool zoomed;
    bool focus_changed;
    char focus_reason[MAX_STR_TOKEN];
    char focus_source_pane_id[MAX_STR_TOKEN];
    int pane_count;
    LayoutPane panes[MAX_LAYOUT_PANES];
} ParseResult;

typedef struct {
    const char *src;
    size_t pos;
    int depth;
    const char *path[MAX_JSON_DEPTH];
    int active_pane_idx;
    ParseResult *out;
} JsonParser;

static void jp_skip_ws(JsonParser *p) {
    while (p->src[p->pos] == ' ' || p->src[p->pos] == '\t' ||
           p->src[p->pos] == '\r' || p->src[p->pos] == '\n') {
        p->pos++;
    }
}

static bool jp_path_is2(const JsonParser *p, const char *k0, const char *k1) {
    return p->depth == 2 &&
           p->path[0] && strcmp(p->path[0], k0) == 0 &&
           p->path[1] && strcmp(p->path[1], k1) == 0;
}

static bool jp_path_is3(const JsonParser *p, const char *k0, const char *k1, const char *k2) {
    return p->depth == 3 &&
           p->path[0] && strcmp(p->path[0], k0) == 0 &&
           p->path[1] && strcmp(p->path[1], k1) == 0 &&
           p->path[2] && strcmp(p->path[2], k2) == 0;
}

static bool jp_path_is4(const JsonParser *p,
                        const char *k0, const char *k1, const char *k2, const char *k3) {
    return p->depth == 4 &&
           p->path[0] && strcmp(p->path[0], k0) == 0 &&
           p->path[1] && strcmp(p->path[1], k1) == 0 &&
           p->path[2] && strcmp(p->path[2], k2) == 0 &&
           p->path[3] && strcmp(p->path[3], k3) == 0;
}

static bool jp_path_is5(const JsonParser *p,
                        const char *k0, const char *k1, const char *k2,
                        const char *k3, const char *k4) {
    return p->depth == 5 &&
           p->path[0] && strcmp(p->path[0], k0) == 0 &&
           p->path[1] && strcmp(p->path[1], k1) == 0 &&
           p->path[2] && strcmp(p->path[2], k2) == 0 &&
           p->path[3] && strcmp(p->path[3], k3) == 0 &&
           p->path[4] && strcmp(p->path[4], k4) == 0;
}

static bool jp_path_is6(const JsonParser *p,
                        const char *k0, const char *k1, const char *k2,
                        const char *k3, const char *k4, const char *k5) {
    return p->depth == 6 &&
           p->path[0] && strcmp(p->path[0], k0) == 0 &&
           p->path[1] && strcmp(p->path[1], k1) == 0 &&
           p->path[2] && strcmp(p->path[2], k2) == 0 &&
           p->path[3] && strcmp(p->path[3], k3) == 0 &&
           p->path[4] && strcmp(p->path[4], k4) == 0 &&
           p->path[5] && strcmp(p->path[5], k5) == 0;
}

static bool jp_path_is7(const JsonParser *p,
                        const char *k0, const char *k1, const char *k2,
                        const char *k3, const char *k4, const char *k5, const char *k6) {
    return p->depth == 7 &&
           p->path[0] && strcmp(p->path[0], k0) == 0 &&
           p->path[1] && strcmp(p->path[1], k1) == 0 &&
           p->path[2] && strcmp(p->path[2], k2) == 0 &&
           p->path[3] && strcmp(p->path[3], k3) == 0 &&
           p->path[4] && strcmp(p->path[4], k4) == 0 &&
           p->path[5] && strcmp(p->path[5], k5) == 0 &&
           p->path[6] && strcmp(p->path[6], k6) == 0;
}

static int hex_val(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return 10 + (c - 'a');
    if (c >= 'A' && c <= 'F') return 10 + (c - 'A');
    return -1;
}

static bool jp_parse_string(JsonParser *p, char *buf, size_t cap) {
    if (p->src[p->pos] != '"') {
        return false;
    }
    p->pos++;
    size_t out_len = 0;
    while (p->src[p->pos] != '\0') {
        char c = p->src[p->pos++];
        if (c == '"') {
            if (buf != NULL && cap > 0) {
                buf[out_len] = '\0';
            }
            return true;
        }
        if (c == '\\') {
            char esc = p->src[p->pos++];
            if (esc == '\0') return false;
            char decoded = esc;
            switch (esc) {
                case '"':  decoded = '"'; break;
                case '\\': decoded = '\\'; break;
                case '/':  decoded = '/'; break;
                case 'b':  decoded = '\b'; break;
                case 'f':  decoded = '\f'; break;
                case 'n':  decoded = '\n'; break;
                case 'r':  decoded = '\r'; break;
                case 't':  decoded = '\t'; break;
                case 'u': {
                    int cp = 0;
                    for (int k = 0; k < 4; k++) {
                        int hv = hex_val(p->src[p->pos]);
                        if (hv < 0) return false;
                        cp = (cp << 4) | hv;
                        p->pos++;
                    }
                    decoded = (cp > 0 && cp < 128) ? (char)cp : '?';
                    break;
                }
                default:
                    return false;
            }
            if (buf != NULL && out_len + 1 < cap) {
                buf[out_len++] = decoded;
            }
        } else if ((unsigned char)c < 0x20) {
            return false;
        } else {
            if (buf != NULL && out_len + 1 < cap) {
                buf[out_len++] = c;
            }
        }
    }
    return false;
}

static bool jp_parse_value(JsonParser *p);

static bool jp_parse_object(JsonParser *p) {
    if (p->src[p->pos] != '{') return false;
    p->pos++;
    jp_skip_ws(p);
    if (p->src[p->pos] == '}') {
        p->pos++;
        return true;
    }
    while (true) {
        jp_skip_ws(p);
        char key[MAX_STR_TOKEN];
        if (!jp_parse_string(p, key, sizeof(key))) return false;
        jp_skip_ws(p);
        if (p->src[p->pos] != ':') return false;
        p->pos++;

        if (p->depth >= MAX_JSON_DEPTH) return false;
        p->path[p->depth++] = key;
        if (p->depth == 1 && strcmp(key, "error") == 0) {
            p->out->has_error = true;
        }
        bool ok = jp_parse_value(p);
        p->depth--;
        if (!ok) return false;

        jp_skip_ws(p);
        if (p->src[p->pos] == ',') {
            p->pos++;
            continue;
        }
        if (p->src[p->pos] == '}') {
            p->pos++;
            return true;
        }
        return false;
    }
}

static bool jp_parse_array(JsonParser *p) {
    if (p->src[p->pos] != '[') return false;
    p->pos++;
    jp_skip_ws(p);
    if (p->src[p->pos] == ']') {
        p->pos++;
        return true;
    }
    bool in_focus_panes = jp_path_is4(p, "result", "focus", "layout", "panes");
    while (true) {
        if (p->depth >= MAX_JSON_DEPTH) return false;
        int prev_pane_idx = p->active_pane_idx;
        if (in_focus_panes) {
            if (p->out->pane_count < MAX_LAYOUT_PANES) {
                p->active_pane_idx = p->out->pane_count++;
                memset(&p->out->panes[p->active_pane_idx], 0, sizeof(LayoutPane));
            } else {
                p->active_pane_idx = -1;
            }
        }
        p->path[p->depth++] = "*";
        bool ok = jp_parse_value(p);
        p->depth--;
        p->active_pane_idx = prev_pane_idx;
        if (!ok) return false;

        jp_skip_ws(p);
        if (p->src[p->pos] == ',') {
            p->pos++;
            continue;
        }
        if (p->src[p->pos] == ']') {
            p->pos++;
            return true;
        }
        return false;
    }
}

static bool jp_parse_number(JsonParser *p, int *int_out, bool *has_int) {
    size_t start = p->pos;
    bool neg = false;
    bool is_simple_int = true;
    long acc = 0;
    if (p->src[p->pos] == '-') {
        neg = true;
        p->pos++;
    }
    if (!isdigit((unsigned char)p->src[p->pos])) return false;
    while (isdigit((unsigned char)p->src[p->pos])) {
        int d = p->src[p->pos] - '0';
        if (acc <= 10000000L) {
            acc = acc * 10 + d;
        } else {
            is_simple_int = false;
        }
        p->pos++;
    }
    if (p->src[p->pos] == '.') {
        is_simple_int = false;
        p->pos++;
        if (!isdigit((unsigned char)p->src[p->pos])) return false;
        while (isdigit((unsigned char)p->src[p->pos])) p->pos++;
    }
    if (p->src[p->pos] == 'e' || p->src[p->pos] == 'E') {
        is_simple_int = false;
        p->pos++;
        if (p->src[p->pos] == '+' || p->src[p->pos] == '-') p->pos++;
        if (!isdigit((unsigned char)p->src[p->pos])) return false;
        while (isdigit((unsigned char)p->src[p->pos])) p->pos++;
    }
    if (int_out != NULL && has_int != NULL && is_simple_int && p->pos > start) {
        *int_out = neg ? (int)(-acc) : (int)acc;
        *has_int = true;
    }
    return true;
}

static bool jp_parse_value(JsonParser *p) {
    jp_skip_ws(p);
    char c = p->src[p->pos];
    if (c == '{') {
        return jp_parse_object(p);
    }
    if (c == '[') {
        return jp_parse_array(p);
    }
    if (c == '"') {
        bool want_pane_id = jp_path_is3(p, "result", "process_info", "pane_id");
        bool want_name = jp_path_is5(p, "result", "process_info", "foreground_processes", "*", "name");
        bool want_argv0 = jp_path_is5(p, "result", "process_info", "foreground_processes", "*", "argv0");
        bool want_focus_reason = jp_path_is3(p, "result", "focus", "reason");
        bool want_focus_src = jp_path_is3(p, "result", "focus", "source_pane_id");
        bool want_layout_pane_id = p->active_pane_idx >= 0 &&
            jp_path_is6(p, "result", "focus", "layout", "panes", "*", "pane_id");
        if (want_argv0) {
            char argv0_val[PATH_MAX];
            if (!jp_parse_string(p, argv0_val, sizeof(argv0_val))) {
                return false;
            }
            if (p->out->matcher != NULL && matcher_test_candidate(p->out->matcher, argv0_val, true)) {
                p->out->process_matched = true;
            }
            return true;
        }
        char val[MAX_STR_TOKEN];
        bool capture = want_pane_id || want_name || want_focus_reason || want_focus_src || want_layout_pane_id;
        if (!jp_parse_string(p, capture ? val : NULL, sizeof(val))) {
            return false;
        }
        if (want_pane_id && val[0] != '\0') {
            snprintf(p->out->resolved_pane_id, sizeof(p->out->resolved_pane_id), "%s", val);
            p->out->has_resolved_pane_id = true;
        } else if (want_name && p->out->matcher != NULL) {
            if (matcher_test_candidate(p->out->matcher, val, false)) {
                p->out->process_matched = true;
            }
        } else if (want_focus_reason) {
            snprintf(p->out->focus_reason, sizeof(p->out->focus_reason), "%s", val);
        } else if (want_focus_src) {
            snprintf(p->out->focus_source_pane_id, sizeof(p->out->focus_source_pane_id), "%s", val);
        } else if (want_layout_pane_id) {
            LayoutPane *lp = &p->out->panes[p->active_pane_idx];
            snprintf(lp->pane_id, sizeof(lp->pane_id), "%s", val);
        }
        return true;
    }
    if (strncmp(p->src + p->pos, "true", 4) == 0) {
        p->pos += 4;
        if (jp_path_is3(p, "result", "layout", "zoomed") ||
            jp_path_is2(p, "layout", "zoomed")) {
            p->out->has_zoomed = true;
            p->out->zoomed = true;
        } else if (jp_path_is3(p, "result", "focus", "changed")) {
            p->out->focus_changed = true;
        } else if (p->active_pane_idx >= 0 &&
                   jp_path_is6(p, "result", "focus", "layout", "panes", "*", "focused")) {
            p->out->panes[p->active_pane_idx].focused = true;
        }
        return true;
    }
    if (strncmp(p->src + p->pos, "false", 5) == 0) {
        p->pos += 5;
        if (jp_path_is3(p, "result", "layout", "zoomed") ||
            jp_path_is2(p, "layout", "zoomed")) {
            p->out->has_zoomed = true;
            p->out->zoomed = false;
        } else if (jp_path_is3(p, "result", "focus", "changed")) {
            p->out->focus_changed = false;
        } else if (p->active_pane_idx >= 0 &&
                   jp_path_is6(p, "result", "focus", "layout", "panes", "*", "focused")) {
            p->out->panes[p->active_pane_idx].focused = false;
        }
        return true;
    }
    if (strncmp(p->src + p->pos, "null", 4) == 0) {
        p->pos += 4;
        if (p->depth == 1 && p->path[0] && strcmp(p->path[0], "error") == 0) {
            p->out->has_error = false;
        }
        return true;
    }
    if (c == '-' || isdigit((unsigned char)c)) {
        int num = 0;
        bool has_num = false;
        if (!jp_parse_number(p, &num, &has_num)) {
            return false;
        }
        if (has_num && p->active_pane_idx >= 0) {
            LayoutPane *lp = &p->out->panes[p->active_pane_idx];
            if (jp_path_is7(p, "result", "focus", "layout", "panes", "*", "rect", "x")) {
                lp->x = num;
                lp->has_x = true;
            } else if (jp_path_is7(p, "result", "focus", "layout", "panes", "*", "rect", "y")) {
                lp->y = num;
                lp->has_y = true;
            } else if (jp_path_is7(p, "result", "focus", "layout", "panes", "*", "rect", "width")) {
                lp->width = num;
                lp->has_w = true;
            } else if (jp_path_is7(p, "result", "focus", "layout", "panes", "*", "rect", "height")) {
                lp->height = num;
                lp->has_h = true;
            }
        }
        return true;
    }
    return false;
}

static bool parse_herdr_json(const char *json, const Matcher *matcher, ParseResult *out) {
    memset(out, 0, sizeof(*out));
    out->matcher = matcher;
    JsonParser p;
    memset(&p, 0, sizeof(p));
    p.src = json;
    p.active_pane_idx = -1;
    p.out = out;
    if (!jp_parse_value(&p)) {
        return false;
    }
    jp_skip_ws(&p);
    return p.src[p.pos] == '\0';
}

/* ---------- Request-Per-Connection Unix Socket RPC ---------- */

static bool sock_rpc(const char *sock_path, const char *req_json, char *resp_buf, size_t resp_cap) {
    struct sockaddr_un addr;
    memset(&addr, 0, sizeof(addr));
    if (sock_path == NULL || sock_path[0] == '\0' || strlen(sock_path) >= sizeof(addr.sun_path)) {
        return false;
    }

    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) {
        return false;
    }

    struct timeval tv;
    tv.tv_sec = 0;
    tv.tv_usec = SOCK_TIMEOUT_US;
    (void)setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    (void)setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));

    addr.sun_family = AF_UNIX;
    snprintf(addr.sun_path, sizeof(addr.sun_path), "%s", sock_path);

    if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0) {
        close(fd);
        return false;
    }

    size_t req_len = strlen(req_json);
    size_t sent = 0;
    while (sent < req_len) {
        ssize_t n = write(fd, req_json + sent, req_len - sent);
        if (n < 0) {
            if (errno == EINTR) continue;
            close(fd);
            return false;
        }
        sent += (size_t)n;
    }

    size_t got = 0;
    while (got + 1 < resp_cap) {
        ssize_t n = read(fd, resp_buf + got, resp_cap - 1 - got);
        if (n < 0) {
            if (errno == EINTR) continue;
            close(fd);
            return false;
        }
        if (n == 0) {
            break;
        }
        got += (size_t)n;
        char *nl = memchr(resp_buf, '\n', got);
        if (nl != NULL) {
            *nl = '\0';
            close(fd);
            return true;
        }
    }

    close(fd);
    if (got == 0) {
        return false;
    }
    resp_buf[got] = '\0';
    return true;
}

/* ---------- Fallback to sibling bin/herdr-nav.sh ---------- */

static bool try_exec_candidate(const char *path, char **argv, const char *orig_argv0) {
    if (access(path, X_OK) == 0) {
        argv[0] = (char *)path;
        execv(path, argv);
        argv[0] = (char *)orig_argv0;
    }
    return false;
}

static void exec_sh_fallback(char **argv, const char *reason) {
    fprintf(stderr, "herdr-nav: %s; falling back to herdr-nav.sh\n", reason);

    const char *orig_argv0 = argv[0];
    char exe_buf[PATH_MAX];
    char cand[PATH_MAX];

#ifdef __APPLE__
    uint32_t sz = (uint32_t)sizeof(exe_buf);
    if (_NSGetExecutablePath(exe_buf, &sz) == 0) {
        char real_buf[PATH_MAX];
        char *resolved = realpath(exe_buf, real_buf) != NULL ? real_buf : exe_buf;
        char *slash = strrchr(resolved, '/');
        if (slash != NULL) {
            *slash = '\0';
            int n = snprintf(cand, sizeof(cand), "%s/herdr-nav.sh", resolved);
            if (n > 0 && (size_t)n < sizeof(cand)) {
                try_exec_candidate(cand, argv, orig_argv0);
            }
        }
    }
#elif defined(__linux__)
    ssize_t len = readlink("/proc/self/exe", exe_buf, sizeof(exe_buf) - 1);
    if (len > 0) {
        exe_buf[len] = '\0';
        char *slash = strrchr(exe_buf, '/');
        if (slash != NULL) {
            *slash = '\0';
            int n = snprintf(cand, sizeof(cand), "%s/herdr-nav.sh", exe_buf);
            if (n > 0 && (size_t)n < sizeof(cand)) {
                try_exec_candidate(cand, argv, orig_argv0);
            }
        }
    }
#endif

    const char *plugin_root = getenv("HERDR_PLUGIN_ROOT");
    if (plugin_root != NULL && plugin_root[0] != '\0') {
        int n = snprintf(cand, sizeof(cand), "%s/bin/herdr-nav.sh", plugin_root);
        if (n > 0 && (size_t)n < sizeof(cand)) {
            try_exec_candidate(cand, argv, orig_argv0);
        }
    }

    if (orig_argv0 != NULL) {
        const char *slash = strrchr(orig_argv0, '/');
        if (slash != NULL) {
            size_t dir_len = (size_t)(slash - orig_argv0);
            if (dir_len + strlen("/herdr-nav.sh") + 1 < sizeof(cand)) {
                memcpy(cand, orig_argv0, dir_len);
                snprintf(cand + dir_len, sizeof(cand) - dir_len, "/herdr-nav.sh");
                try_exec_candidate(cand, argv, orig_argv0);
            }
        }
    }

    fprintf(stderr, "herdr-nav: fallback herdr-nav.sh not found\n");
    exit(1);
}

/* ---------- CLI Argument Parsing & Routing Steps ---------- */

typedef struct {
    bool focus_only;
    const char *action;
    const char *amount;
    const char *key;
    const char *zoom_mode;
    const char *at_edge;
    const char *direction;
} CliOptions;

/* Returns -1 to continue execution, or >= 0 as process exit code. */
static int parse_cli_args(int argc, char **argv, CliOptions *opts) {
    memset(opts, 0, sizeof(*opts));
    const char *key_override = NULL;
    opts->action = "focus";
    opts->zoom_mode = getenv("HERDR_NAV_ZOOM_BEHAVIOR");
    if (opts->zoom_mode == NULL || opts->zoom_mode[0] == '\0') {
        opts->zoom_mode = "preserve";
    }
    opts->at_edge = getenv("HERDR_NAV_AT_EDGE");
    if (opts->at_edge == NULL || opts->at_edge[0] == '\0') {
        opts->at_edge = "stop";
    }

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
            opts->focus_only = true;
            continue;
        }
        if (strcmp(argv[i], "--action") == 0) {
            if (i + 1 >= argc) {
                fprintf(stderr, "herdr-nav: --action requires a value\n");
                return 2;
            }
            opts->action = argv[++i];
            continue;
        }
        if (strcmp(argv[i], "--amount") == 0) {
            if (i + 1 >= argc) {
                fprintf(stderr, "herdr-nav: --amount requires a value\n");
                return 2;
            }
            opts->amount = argv[++i];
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
            opts->zoom_mode = argv[++i];
            continue;
        }
        if (strcmp(argv[i], "--at-edge") == 0) {
            if (i + 1 >= argc) {
                fprintf(stderr, "herdr-nav: --at-edge requires a value\n");
                return 2;
            }
            opts->at_edge = argv[++i];
            continue;
        }
        if (argv[i][0] == '-') {
            fprintf(stderr, "herdr-nav: unknown option: %s\n", argv[i]);
            return 2;
        }
        if (opts->direction != NULL) {
            fprintf(stderr, "herdr-nav: unexpected extra argument: %s\n", argv[i]);
            return 2;
        }
        opts->direction = argv[i];
    }

    if (opts->direction == NULL || !is_valid_direction(opts->direction)) {
        fprintf(stderr, "herdr-nav: invalid or missing direction\n");
        print_usage(stderr);
        return 2;
    }
    if (!is_valid_action(opts->action)) {
        fprintf(stderr, "herdr-nav: invalid action: %s\n", opts->action);
        return 2;
    }
    if (opts->amount != NULL && !is_valid_amount_str(opts->amount)) {
        fprintf(stderr, "herdr-nav: invalid amount: %s\n", opts->amount);
        return 2;
    }
    if (!is_valid_zoom(opts->zoom_mode)) {
        fprintf(stderr, "herdr-nav: invalid zoom mode: %s\n", opts->zoom_mode);
        return 2;
    }
    if (!is_valid_at_edge(opts->at_edge)) {
        fprintf(stderr, "herdr-nav: invalid at-edge mode: %s\n", opts->at_edge);
        return 2;
    }

    if (strcmp(opts->action, "focus") == 0) {
        opts->key = (key_override != NULL) ? key_override : default_key_for_dir(opts->direction);
    } else {
        opts->key = key_override;
    }
    return -1;
}

/* Returns -1 to continue to focus, or >= 0 as process exit code. */
static int detect_and_forward_key(const char *sock_path, const char *pane_id,
                                  const char *key, char **argv,
                                  char *req, size_t req_cap,
                                  char *resp, size_t resp_cap) {
    size_t pos = 0;
    if (!append_raw(req, req_cap, &pos, "{\"id\":\"1\",\"method\":\"pane.process_info\",\"params\":{") ||
        !append_pane_id_field(req, req_cap, &pos, pane_id) ||
        !append_raw(req, req_cap, &pos, "}}\n")) {
        fprintf(stderr, "herdr-nav: failed to encode pane.process_info request\n");
        return 1;
    }

    if (!sock_rpc(sock_path, req, resp, resp_cap)) {
        exec_sh_fallback(argv, "socket RPC failed for pane.process_info");
    }

    Matcher matcher;
    if (!matcher_init(&matcher)) {
        fprintf(stderr, "herdr-nav: failed to compile built-in regex\n");
        return 1;
    }
    static ParseResult pr;
    bool parsed = parse_herdr_json(resp, &matcher, &pr);
    matcher_free(&matcher);

    if (!parsed) {
        exec_sh_fallback(argv, "failed to parse pane.process_info JSON");
    }
    if (pr.has_error) {
        fprintf(stderr, "herdr-nav: pane.process_info error: %s\n", resp);
        return 1;
    }
    if (!pr.process_matched) {
        return -1;
    }

    const char *target_pane = pane_id;
    if (target_pane == NULL && pr.has_resolved_pane_id) {
        target_pane = pr.resolved_pane_id;
    }
    if (target_pane == NULL || target_pane[0] == '\0') {
        fprintf(stderr, "herdr-nav: cannot forward key without resolved pane_id\n");
        return 1;
    }

    pos = 0;
    if (!append_raw(req, req_cap, &pos, "{\"id\":\"2\",\"method\":\"pane.send_keys\",\"params\":{\"pane_id\":") ||
        !append_json_string(req, req_cap, &pos, target_pane) ||
        !append_raw(req, req_cap, &pos, ",\"keys\":[") ||
        !append_json_string(req, req_cap, &pos, key) ||
        !append_raw(req, req_cap, &pos, "]}}\n")) {
        fprintf(stderr, "herdr-nav: failed to encode pane.send_keys request\n");
        return 1;
    }

    if (!sock_rpc(sock_path, req, resp, resp_cap)) {
        exec_sh_fallback(argv, "socket RPC failed for pane.send_keys");
    }
    static ParseResult send_pr;
    if (!parse_herdr_json(resp, NULL, &send_pr) || send_pr.has_error) {
        fprintf(stderr, "herdr-nav: pane.send_keys error: %s\n", resp);
        return 1;
    }
    return 0;
}

/* Returns -1 to proceed to focus, or >= 0 as process exit code. */
static int handle_zoom_before_focus(const char *sock_path, const char *pane_id,
                                    const CliOptions *opts, char **argv,
                                    char *req, size_t req_cap,
                                    char *resp, size_t resp_cap) {
    if (strcmp(opts->zoom_mode, "disable") != 0 && strcmp(opts->zoom_mode, "unzoom") != 0) {
        return -1;
    }

    size_t pos = 0;
    if (!append_raw(req, req_cap, &pos, "{\"id\":\"3\",\"method\":\"pane.layout\",\"params\":{") ||
        !append_pane_id_field(req, req_cap, &pos, pane_id) ||
        !append_raw(req, req_cap, &pos, "}}\n")) {
        fprintf(stderr, "herdr-nav: failed to encode pane.layout request\n");
        return 1;
    }
    if (!sock_rpc(sock_path, req, resp, resp_cap)) {
        exec_sh_fallback(argv, "socket RPC failed for pane.layout");
    }

    static ParseResult layout_pr;
    if (parse_herdr_json(resp, NULL, &layout_pr) && !layout_pr.has_error &&
        layout_pr.has_zoomed && layout_pr.zoomed) {
        if (strcmp(opts->zoom_mode, "disable") == 0) {
            if (opts->focus_only) {
                printf("{\"result\":{\"type\":\"pane_focus_direction\",\"focus\":{\"changed\":false,\"reason\":\"zoomed\"}}}\n");
            }
            return 0;
        }
        /* zoom_mode == "unzoom" */
        pos = 0;
        if (append_raw(req, req_cap, &pos, "{\"id\":\"4\",\"method\":\"pane.zoom\",\"params\":{\"mode\":\"off\",") &&
            append_pane_id_field(req, req_cap, &pos, pane_id) &&
            append_raw(req, req_cap, &pos, "}}\n")) {
            if (!sock_rpc(sock_path, req, resp, resp_cap)) {
                exec_sh_fallback(argv, "socket RPC failed for pane.zoom");
            }
        }
    }
    /* On older Herdr servers where pane.layout returns an error, safely fall back to preserve */
    return -1;
}

static bool pane_has_full_rect(const LayoutPane *lp) {
    return lp->pane_id[0] != '\0' && lp->has_x && lp->has_y && lp->has_w && lp->has_h;
}

static bool is_better_wrap_candidate(const LayoutPane *cand, const LayoutPane *best, const char *dir) {
    if (best == NULL) return true;
    if (strcmp(dir, "left") == 0) {
        int c_edge = cand->x + cand->width;
        int b_edge = best->x + best->width;
        return c_edge > b_edge || (c_edge == b_edge && cand->x > best->x);
    }
    if (strcmp(dir, "right") == 0) {
        return cand->x < best->x;
    }
    if (strcmp(dir, "up") == 0) {
        int c_edge = cand->y + cand->height;
        int b_edge = best->y + best->height;
        return c_edge > b_edge || (c_edge == b_edge && cand->y > best->y);
    }
    /* dir == "down" */
    return cand->y < best->y;
}

static const char *find_wrap_target(const ParseResult *pr, const char *dir, const char *fallback_pane_id) {
    if (pr->pane_count < 2) {
        return NULL;
    }
    const char *src_id = (pr->focus_source_pane_id[0] != '\0') ? pr->focus_source_pane_id : fallback_pane_id;
    const LayoutPane *src = NULL;
    for (int i = 0; i < pr->pane_count; i++) {
        const LayoutPane *lp = &pr->panes[i];
        if (!pane_has_full_rect(lp)) continue;
        if (src_id != NULL && strcmp(lp->pane_id, src_id) == 0) {
            src = lp;
            break;
        }
        if (src == NULL && lp->focused) {
            src = lp;
        }
    }
    if (src == NULL) {
        return NULL;
    }

    const LayoutPane *best_overlap = NULL;
    const LayoutPane *best_any = NULL;
    bool horiz = (strcmp(dir, "left") == 0 || strcmp(dir, "right") == 0);
    for (int i = 0; i < pr->pane_count; i++) {
        const LayoutPane *lp = &pr->panes[i];
        if (!pane_has_full_rect(lp) || strcmp(lp->pane_id, src->pane_id) == 0) {
            continue;
        }
        bool overlaps = horiz
            ? (lp->y < src->y + src->height && src->y < lp->y + lp->height)
            : (lp->x < src->x + src->width && src->x < lp->x + lp->width);
        if (overlaps && is_better_wrap_candidate(lp, best_overlap, dir)) {
            best_overlap = lp;
        }
        if (is_better_wrap_candidate(lp, best_any, dir)) {
            best_any = lp;
        }
    }
    const LayoutPane *chosen = (best_overlap != NULL) ? best_overlap : best_any;
    return (chosen != NULL) ? chosen->pane_id : NULL;
}

static bool try_wrap_focus(const char *sock_path, const char *pane_id,
                           const CliOptions *opts, const ParseResult *focus_pr,
                           char *req, size_t req_cap) {
    if (strcmp(opts->at_edge, "wrap") != 0 ||
        focus_pr->focus_changed ||
        strcmp(focus_pr->focus_reason, "no_neighbor") != 0) {
        return false;
    }
    const char *target = find_wrap_target(focus_pr, opts->direction, pane_id);
    if (target == NULL) {
        return false;
    }

    size_t pos = 0;
    if (!append_raw(req, req_cap, &pos, "{\"id\":\"6\",\"method\":\"pane.focus\",\"params\":{\"pane_id\":") ||
        !append_json_string(req, req_cap, &pos, target) ||
        !append_raw(req, req_cap, &pos, "}}\n")) {
        return false;
    }

    static char wrap_resp[MAX_RESP_BYTES];
    static ParseResult wrap_pr;
    if (!sock_rpc(sock_path, req, wrap_resp, sizeof(wrap_resp)) ||
        !parse_herdr_json(wrap_resp, NULL, &wrap_pr) ||
        wrap_pr.has_error) {
        return false;
    }

    if (opts->focus_only) {
        static char out[4096];
        size_t opos = 0;
        if (append_raw(out, sizeof(out), &opos,
                       "{\"result\":{\"type\":\"pane_focus_direction\",\"focus\":{\"changed\":true,\"focused_pane_id\":") &&
            append_json_string(out, sizeof(out), &opos, target) &&
            append_raw(out, sizeof(out), &opos, ",\"wrapped\":true}}}")) {
            printf("%s\n", out);
        } else {
            printf("{\"result\":{\"type\":\"pane_focus_direction\",\"focus\":{\"changed\":true,\"wrapped\":true}}}\n");
        }
    }
    return true;
}

static int focus_neighbor(const char *sock_path, const char *pane_id,
                          const CliOptions *opts, char **argv,
                          char *req, size_t req_cap,
                          char *resp, size_t resp_cap) {
    size_t pos = 0;
    if (!append_raw(req, req_cap, &pos, "{\"id\":\"5\",\"method\":\"pane.focus_direction\",\"params\":{\"direction\":") ||
        !append_json_string(req, req_cap, &pos, opts->direction) ||
        !append_raw(req, req_cap, &pos, ",") ||
        !append_pane_id_field(req, req_cap, &pos, pane_id) ||
        !append_raw(req, req_cap, &pos, "}}\n")) {
        fprintf(stderr, "herdr-nav: failed to encode pane.focus_direction request\n");
        return 1;
    }

    if (!sock_rpc(sock_path, req, resp, resp_cap)) {
        exec_sh_fallback(argv, "socket RPC failed for pane.focus_direction");
    }

    static ParseResult focus_pr;
    if (!parse_herdr_json(resp, NULL, &focus_pr) || focus_pr.has_error) {
        fprintf(stderr, "herdr-nav: pane.focus_direction error: %s\n", resp);
        return 1;
    }

    if (try_wrap_focus(sock_path, pane_id, opts, &focus_pr, req, req_cap)) {
        return 0;
    }

    if (opts->focus_only) {
        printf("%s\n", resp);
    }
    return 0;
}

static int resize_pane(const char *sock_path, const char *pane_id,
                       const CliOptions *opts, char **argv,
                       char *req, size_t req_cap,
                       char *resp, size_t resp_cap) {
    size_t pos = 0;
    if (!append_raw(req, req_cap, &pos, "{\"id\":\"7\",\"method\":\"pane.resize\",\"params\":{\"direction\":") ||
        !append_json_string(req, req_cap, &pos, opts->direction) ||
        !append_raw(req, req_cap, &pos, ",") ||
        !append_pane_id_field(req, req_cap, &pos, pane_id)) {
        fprintf(stderr, "herdr-nav: failed to encode pane.resize request\n");
        return 1;
    }
    if (opts->amount != NULL) {
        if (!append_raw(req, req_cap, &pos, ",\"amount\":") ||
            !append_raw(req, req_cap, &pos, opts->amount)) {
            fprintf(stderr, "herdr-nav: failed to encode pane.resize amount\n");
            return 1;
        }
    }
    if (!append_raw(req, req_cap, &pos, "}}\n")) {
        fprintf(stderr, "herdr-nav: failed to finalize pane.resize request\n");
        return 1;
    }

    if (!sock_rpc(sock_path, req, resp, resp_cap)) {
        exec_sh_fallback(argv, "socket RPC failed for pane.resize");
    }

    static ParseResult resize_pr;
    if (!parse_herdr_json(resp, NULL, &resize_pr) || resize_pr.has_error) {
        fprintf(stderr, "herdr-nav: pane.resize error: %s\n", resp);
        return 1;
    }
    if (opts->focus_only) {
        printf("%s\n", resp);
    }
    return 0;
}

static int swap_pane(const char *sock_path, const char *pane_id,
                     const CliOptions *opts, char **argv,
                     char *req, size_t req_cap,
                     char *resp, size_t resp_cap) {
    size_t pos = 0;
    if (!append_raw(req, req_cap, &pos, "{\"id\":\"8\",\"method\":\"pane.swap\",\"params\":{\"direction\":") ||
        !append_json_string(req, req_cap, &pos, opts->direction) ||
        !append_raw(req, req_cap, &pos, ",") ||
        !append_pane_id_field(req, req_cap, &pos, pane_id) ||
        !append_raw(req, req_cap, &pos, "}}\n")) {
        fprintf(stderr, "herdr-nav: failed to encode pane.swap request\n");
        return 1;
    }

    if (!sock_rpc(sock_path, req, resp, resp_cap)) {
        exec_sh_fallback(argv, "socket RPC failed for pane.swap");
    }

    static ParseResult swap_pr;
    if (!parse_herdr_json(resp, NULL, &swap_pr) || swap_pr.has_error) {
        fprintf(stderr, "herdr-nav: pane.swap error: %s\n", resp);
        return 1;
    }
    if (opts->focus_only) {
        printf("%s\n", resp);
    }
    return 0;
}

/* ---------- Main ---------- */

int main(int argc, char **argv) {
    signal(SIGPIPE, SIG_IGN);

    CliOptions opts;
    int parse_rc = parse_cli_args(argc, argv, &opts);
    if (parse_rc >= 0) {
        return parse_rc;
    }

    const char *pane_id = getenv("HERDR_PANE_ID");
    if (pane_id == NULL || pane_id[0] == '\0') {
        pane_id = getenv("HERDR_ACTIVE_PANE_ID");
    }
    if (pane_id != NULL && pane_id[0] == '\0') {
        pane_id = NULL;
    }

    const char *sock_path = getenv("HERDR_SOCKET_PATH");
    struct sockaddr_un dummy_addr;
    if (sock_path == NULL || sock_path[0] == '\0') {
        exec_sh_fallback(argv, "HERDR_SOCKET_PATH unset");
    }
    if (strlen(sock_path) >= sizeof(dummy_addr.sun_path)) {
        exec_sh_fallback(argv, "HERDR_SOCKET_PATH exceeds sun_path limit");
    }

    static char req[MAX_REQ_BYTES];
    static char resp[MAX_RESP_BYTES];

    if (!opts.focus_only && opts.key != NULL) {
        int rc = detect_and_forward_key(sock_path, pane_id, opts.key, argv,
                                        req, sizeof(req), resp, sizeof(resp));
        if (rc >= 0) {
            return rc;
        }
    }

    if (strcmp(opts.action, "resize") == 0) {
        return resize_pane(sock_path, pane_id, &opts, argv,
                           req, sizeof(req), resp, sizeof(resp));
    }
    if (strcmp(opts.action, "swap") == 0) {
        return swap_pane(sock_path, pane_id, &opts, argv,
                         req, sizeof(req), resp, sizeof(resp));
    }

    int zoom_rc = handle_zoom_before_focus(sock_path, pane_id, &opts, argv,
                                           req, sizeof(req), resp, sizeof(resp));
    if (zoom_rc >= 0) {
        return zoom_rc;
    }

    return focus_neighbor(sock_path, pane_id, &opts, argv,
                          req, sizeof(req), resp, sizeof(resp));
}
