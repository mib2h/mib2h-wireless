/* Can this card be used on this unit? For units whose train has no file in units/, because nobody here has its firmware:
 * the questions tools/make_units.py asks a firmware on a computer, asked of the unit's own files. Run by unit_conf.sh.
 *
 *   wlaa_unit <train>     0: every answer is the known one. Prints the train's facts, as a file in units/ has them.
 *                         1: something differs. Prints what ("no: ..."), and the places it found in btstack.
 *                         2: the answer could not be written (a full card).
 *
 * It only reads. unit_known.h holds sizes and checksums of the train that runs in a car; btstacks.h is the library's own
 * table: a btstack that isn't in it is refused here, and the library would do nothing in it either. */
#include <dirent.h>
#include <fcntl.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include "btstacks.h"
#include "sha1.h"
#include "unit_known.h"

#define BASE 0x100000u                  /* where every btstack is loaded */
#define APPS "/mnt/app/eso/bin/apps/"
#define ETC "/mnt/system/etc"
static const char *root = "";           /* only the test on a computer reads another place */
static int noes;

/* The answer is kept, and written in one go at the end. */
static char said[8192];
static size_t said_n;
static int said_cut;
static void __attribute__((format(printf, 1, 2))) say(const char *form, ...)
{
    va_list a;
    int n;
    va_start(a, form);
    n = vsnprintf(said + said_n, sizeof said - said_n, form, a);
    va_end(a);
    if (n < 0 || (size_t)n >= sizeof said - said_n) said_cut = 1; else said_n += (size_t)n;
}
static int answer(int rc)
{
    size_t done = 0;
    ssize_t r;
    if (said_cut) return 2;
    while (done < said_n && (r = write(1, said + done, said_n - done)) > 0) done += (size_t)r;
    return done == said_n ? rc : 2;
}
static void no(const char *what) { say("no: %s\n", what); noes++; }

static uint8_t *slurp(const char *path, size_t *n)
{
    char full[300];
    struct stat st;
    uint8_t *b = NULL;
    size_t got = 0;
    ssize_t r;
    int fd;
    if (snprintf(full, sizeof full, "%s%s", root, path) >= (int)sizeof full || (fd = open(full, O_RDONLY)) < 0) return NULL;
    if (fstat(fd, &st) == 0 && S_ISREG(st.st_mode) && st.st_size > 0 && st.st_size < 16 * 1024 * 1024) b = malloc((size_t)st.st_size + 1);
    if (b) {
        while (got < (size_t)st.st_size && (r = read(fd, b + got, (size_t)st.st_size - got)) > 0) got += (size_t)r;
        if (got != (size_t)st.st_size) { free(b); b = NULL; } else { b[got] = 0; *n = got; }
    }
    close(fd);
    return b;
}
static int there(const char *path)
{
    char full[300];
    struct stat st;
    snprintf(full, sizeof full, "%s%s", root, path);
    return stat(full, &st) == 0 && S_ISREG(st.st_mode) && st.st_size > 0;
}
static uint32_t u32(const uint8_t *p) { uint32_t v; memcpy(&v, p, 4); return v; }
static uint32_t u16(const uint8_t *p) { return (uint32_t)(p[0] | p[1] << 8); }
static int is_sha(const void *p, size_t n, const uint8_t want[20])
{
    struct sha s;
    uint8_t out[20];
    sha_init(&s); sha_add(&s, p, n); sha_end(&s, out);
    return memcmp(out, want, 20) == 0;
}

/* ---- ELF: 32-bit, little endian ------------------------------------------- */
struct elf { uint8_t *d; size_t n; uint32_t entry, ph, phn; };
static int elf_open(struct elf *e, uint8_t *d, size_t n)
{
    if (!d || n < 52 || memcmp(d, "\177ELF\001\001", 6) != 0 || u16(d + 42) != 32) return 0;
    e->d = d; e->n = n; e->entry = u32(d + 24); e->ph = u32(d + 28); e->phn = u16(d + 44);
    return e->phn > 0 && e->phn < 32 && e->ph < n && e->phn * 32 <= n - e->ph;
}
/* The same code and data? Everything the unit loads of the file, without its headers: the image builder writes load
 * addresses into those, and leaves out what isn't loaded. */
static int same_loaded(uint8_t *d, size_t n, const uint8_t want[20])
{
    struct elf e;
    struct sha s;
    uint8_t out[20];
    uint32_t i, parts = 0;
    if (!elf_open(&e, d, n)) return 0;
    sha_init(&s);
    for (i = 0; i < e.phn; i++) {
        const uint8_t *p = d + e.ph + 32 * i;
        uint32_t off = u32(p + 4), fsz = u32(p + 16), end = e.ph + 32 * e.phn, skip = off < end ? end - off : 0;
        if (u32(p) != 1) continue;
        if (off >= n || fsz > n - off || skip > fsz) return 0;
        sha_add(&s, p + 8, 4); sha_add(&s, p + 16, 12);         /* address; size in the file and in memory; flags */
        sha_add(&s, d + off + skip, fsz - skip);
        parts++;
    }
    sha_end(&s, out);
    return parts > 0 && memcmp(out, want, 20) == 0;
}
/* n bytes at an address of the loaded program, or NULL */
static const uint8_t *at(const struct elf *e, uint32_t va, uint32_t n)
{
    uint32_t i;
    for (i = 0; i < e->phn; i++) {
        const uint8_t *p = e->d + e->ph + 32 * i;
        uint32_t off = u32(p + 4), v = u32(p + 8), fsz = u32(p + 16);
        if (u32(p) == 1 && va >= v && va - v < fsz && n <= fsz - (va - v) && off < e->n && fsz <= e->n - off) return e->d + off + (va - v);
    }
    return NULL;
}
static int exports(const struct elf *e, const char *name)
{
    uint32_t i, hash = 0, sym = 0, str = 0, count, off = 0, len = 0;
    const uint8_t *p, *q;
    for (i = 0; i < e->phn; i++)
        if (u32(e->d + e->ph + 32 * i) == 2) { off = u32(e->d + e->ph + 32 * i + 4); len = u32(e->d + e->ph + 32 * i + 16); break; }
    if (!len || off >= e->n || len > e->n - off) return 0;
    for (i = 0; i + 8 <= len && u32(e->d + off + i) != 0; i += 8) {
        uint32_t t = u32(e->d + off + i), v = u32(e->d + off + i + 4);
        if (t == 4 && !hash) hash = v;
        if (t == 5 && !str) str = v;
        if (t == 6 && !sym) sym = v;
    }
    if (!(p = at(e, hash, 8))) return 0;
    count = u32(p + 4);
    for (i = 1; i < count; i++) {
        if (!(p = at(e, sym + 16 * i, 16))) return 0;
        if (u16(p + 14) != 0 && (q = at(e, str + u32(p), (uint32_t)strlen(name) + 1)) && strcmp((const char *)q, name) == 0) return 1;
    }
    return 0;
}

/* ---- btstack: tools/btstack_find.py, on the unit --------------------------- */
static uint32_t shape(uint32_t w)       /* an instruction without the parts that move between builds */
{
    if (((w >> 25) & 7) == 5) return w & 0xff000000;                                         /* b, bl */
    if ((w & 0x0f7f0000) == 0x051f0000) return w & 0xfffff000;                               /* ldr rX, [pc, #n] */
    if ((w & 0x0ff00000) == 0x03000000 || (w & 0x0ff00000) == 0x03400000) return w & 0xfff0f000;     /* movw, movt */
    return w;
}
/* The shapes of len instructions have this checksum; the one at "exact" counts whole. */
static int same_shape(const uint32_t *w, uint32_t len, uint32_t exact, const uint8_t want[20])
{
    uint32_t s[64], i;
    if (len > 64) return 0;
    for (i = 0; i < len; i++) s[i] = i == exact ? w[i] : shape(w[i]);
    return is_sha(s, len * 4, want);
}
static uint32_t find(const uint32_t *w, uint32_t n, const struct known_fn *k, uint32_t *where)
{
    uint32_t i, hits = 0;
    for (i = 0; i + k->len <= n; i++)
        if (shape(w[i]) == k->first && same_shape(w + i, k->len, 99, k->sha)) { *where = i; hits++; }
    return hits;
}
static const struct btstack *check_btstack(const struct elf *e)
{
    const uint32_t *w = NULL;
    uint32_t i, k, n = 0, va = 0, a[F_COUNT], users = 0;
    int v, ok = 0;
    for (i = 0; i < e->phn && !w; i++) {
        const uint8_t *p = e->d + e->ph + 32 * i;
        uint32_t off = u32(p + 4), fsz = u32(p + 16) & ~3u;
        if (u32(p) == 1 && (u32(p + 24) & 1) && !(off & 3) && off < e->n && fsz <= e->n - off) { va = u32(p + 8); w = (const uint32_t *)(void *)(e->d + off); n = fsz / 4; }
    }
    if (!w || va != BASE) { no("btstack not solved"); return NULL; }
    for (v = 0; v < 2 && !ok; v++) {    /* the car-tested build's functions, then with the two older ones */
        for (i = 0, ok = 1; i < F_COUNT && ok; i++) ok = find(w, n, &known_fns[v][i], &a[i]) == 1;
        ok = ok && a[F_RF_FRAMESIZE] < a[F_RF_CREDIT] && a[F_RF_CREDIT] < a[F_RF_SEND] && a[F_RF_SEND] < a[F_RF_ACCEPT] &&
            a[F_RF_ACCEPT] < a[F_RF_REGISTER] && (a[F_RF_REGISTER] - a[F_RF_FRAMESIZE]) * 4 < 0x1000;
    }
    if (!ok) { no("btstack not solved"); return NULL; }
    /* the car's own address: where btstack keeps it, by the one function that compares a phone's address with it */
    for (i = 5; i + 11 <= n; i++)
        if ((w[i] & 0x0ff00000) == 0x03000000 && ((w[i] >> 4 & 0xf000) | (w[i] & 0xfff)) == KNOWN_OWN && same_shape(w + i - 5, 16, 5, known_own_user)) users++;
    if (users != 1 || !exports(e, "bt")) { no("own Bluetooth address not found"); return NULL; }
    for (k = 0; k < sizeof btstacks / sizeof btstacks[0]; k++) {
        const struct btstack *b = &btstacks[k];
        ok = b->entry == e->entry && b->own == KNOWN_OWN;
        for (i = 0; i < F_COUNT && ok; i++) ok = b->fn[i].addr == BASE + 4 * a[i] && memcmp(b->fn[i].w, w + a[i], sizeof b->fn[i].w) == 0;
#ifndef WLAA_NO_TABLE
        if (ok) return b;
#endif
    }
    no("btstack has the same functions in new places");
    say("place: entry %#x own %#x", (unsigned)e->entry, (unsigned)KNOWN_OWN);
    for (i = 0; i < F_COUNT; i++)
        say(" %#x:%08x,%08x,%08x,%08x", (unsigned)(BASE + 4 * a[i]), (unsigned)w[a[i]], (unsigned)w[a[i] + 1], (unsigned)w[a[i] + 2], (unsigned)w[a[i] + 3]);
    say("\n");
    return NULL;
}

/* ---- the firewall's files and the phone program's --------------------------- */
static const char *blanks(const char *p) { while (*p == ' ' || *p == '\t' || *p == '\n' || *p == '\r') p++; return p; }
/* name = "value" in this line? */
static int setting(const char *line, const char *name, char *out, size_t max)
{
    const char *p = strstr(line, name);
    size_t n = 0;
    if (!p) return 0;
    p = blanks(p + strlen(name));
    if (*p++ != '=') return 0;
    p = blanks(p);
    if (*p++ != '"') return 0;
    while (p[n] && p[n] != '"' && n + 1 < max) { out[n] = p[n]; n++; }
    out[n] = 0;
    return p[n] == '"' && n > 0;
}
struct firewall { int uap0, other, mlan0, p7501, p49152; };
static void read_rules(char *t, struct firewall *f)
{
    char *l, *next, v[32];
    for (l = t; l; l = next) {
        if ((next = strchr(l, '\n'))) *next++ = 0;
        if (setting(l, "wlan_if", v, sizeof v)) { if (strcmp(v, "uap0") == 0) f->uap0++; else f->other++; }
        if (setting(l, "ext_if", v, sizeof v) && strcmp(v, "mlan0") == 0) f->mlan0++;
        if (strncmp(l, "pass in", 7) == 0 && strstr(l, "$wlan_if") && strstr(l, " tcp ") && strstr(l, "from any")) {
            if (strstr(l, "port 7500:7501")) f->p7501++;
            if (strstr(l, "port 49152 ")) f->p49152++;
        }
    }
}
static int watches_usb(const char *t)
{
    static const char node[] = "\"/dev/io-usb/io-usb:";
    const char *p;
    while ((t = strstr(t, "\"stacks\""))) {
        p = blanks(t += 8);
        if (*p == ':' && *(p = blanks(p + 1)) == '[' && strncmp(blanks(p + 1), node, sizeof node - 1) == 0) return 1;
    }
    return 0;
}

int main(int argc, char **argv)
{
    static const char *const drivers[] = { "/lib/dll/" KNOWN_DRIVER_NAME, "/mnt/app/armle/lib/dll/" KNOWN_DRIVER_NAME };
    char train[64], path[300];
    const struct btstack *b = NULL;
    struct firewall f = { 0, 0, 0, 0, 0 };
    struct elf e;
    size_t i, n, bt_size = 0, usb_size = 0;
    uint8_t *d;
    DIR *dir;
    struct dirent *de;
    int driver = 0;

#ifdef WLAA_TEST
    if (getenv("WLAA_ROOT")) root = getenv("WLAA_ROOT");
#endif
    /* The name goes into a file the shell reads: capitals, digits and _ only, without the last _1 */
    if (argc != 2 || strlen(argv[1]) >= sizeof train) { no("which train?"); return answer(1); }
    for (i = 0; argv[1][i]; i++) {
        char c = argv[1][i];
        train[i] = (char)(c >= 'a' && c <= 'z' ? c - 32 : c);
        if (!(train[i] >= 'A' && train[i] <= 'Z') && !(c >= '0' && c <= '9') && c != '_') { no("which train?"); return answer(1); }
    }
    train[i] = 0;
    if (i > 2 && train[i - 2] == '_' && train[i - 1] >= '0' && train[i - 1] <= '9') train[i - 2] = 0;
    /* Harman's units, and Delphi's (MHS2_): other makers, the same programs (MHS2_ER_AU_P2035, compared 2026-12-29) */
    if (strncmp(train, "MHI2_", 5) != 0 && strncmp(train, "MHS2_", 5) != 0) { no("not an MHI2 or MHS2 unit"); return answer(1); }

    for (i = 0; i < 2 && !driver; i++)
        if ((d = slurp(drivers[i], &n))) { driver = same_loaded(d, n, known_driver); free(d); }
    if ((d = slurp("/sbin/io-usb", &n))) { if (elf_open(&e, d, n)) usb_size = n; free(d); }
    if (!driver || !usb_size) no("the car's own USB driver is another build");

    d = slurp(APPS "btstack.aabt-factory", &n);         /* with this card already on the unit, that is the car's own */
    if (!d) d = slurp(APPS "btstack", &n);
    if (!elf_open(&e, d, d ? n : 0)) no("no btstack");
    else { bt_size = n; b = check_btstack(&e); }
    free(d);

    snprintf(path, sizeof path, "%s" ETC, root);
    if ((dir = opendir(path))) {
        while ((de = readdir(dir))) {
            size_t l = strlen(de->d_name);
            if (l < 7 || l > 60 || strncmp(de->d_name, "pf", 2) != 0 || strcmp(de->d_name + l - 5, ".conf") != 0) continue;
            snprintf(path, sizeof path, ETC "/%s", de->d_name);
            if ((d = slurp(path, &n))) { read_rules((char *)d, &f); free(d); }
        }
        closedir(dir);
    }
    d = slurp("/mnt/app/eso/telephone/start-ap.sh", &n);
    if (!d || !is_sha(d, n, known_startap) || !there("/mnt/app/armle/sbin/uaputl") || !there(APPS "pc") || !f.uap0 || f.other || !f.mlan0) no("other hotspot");
    free(d);
    if (!f.p7501 && !f.p49152) no("no open port");
    if (!there(APPS "gal")) no("no Android Auto program");
    else {
        d = slurp(ETC "/eso/production/smartphone_integrator.json", &n);
        if (!d || !watches_usb((char *)d)) no("USB not watched");
        free(d);
    }
    if (noes || !b) return answer(1);
    say("# Checked on the unit itself (wlaa_unit): the same programs as %s. No car with this firmware is known to have run it.\n", b->name);
    say("TRAIN=%s\nTESTED=no\nBTSTACK_SIZE=%lu\nIOUSB_SIZE=%lu\nUSB_NODE=/dev/io-usb/io-usb\nAP_IF=uap0\nAP_PORT=%d\nSTA_IF=mlan0\n",
           train, (unsigned long)bt_size, (unsigned long)usb_size, f.p7501 ? 7501 : 49152);
    return answer(0);
}
