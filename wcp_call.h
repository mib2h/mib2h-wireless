/*
 * wcp_call.h - wireless CarPlay: the car opens the iPhone's iAP2 channel.
 * Part of aabt_probe.c, after the channel handling in wcp_bridge.h.
 *
 * An iPhone opens that channel itself only when it made the Bluetooth
 * connection. When the car connects it, as at every start, it waits for the
 * car. So: once a phone's link has been up for CALL_AFTER seconds and it has
 * not opened a channel, we ask it for its iAP2 service
 * (00000000-deca-fade-deca-deafdecacafe) and open the channel it names.
 *
 * The method, the layouts and the meaning of btstack's answers are from
 * chrzanowy/mhi2-wireless-carplay, bthook/ "Client open" (GPL-3.0-or-later).
 * Ours differs: no phone is remembered (each connected one is asked in turn),
 * and Android Auto's phone is left alone.
 *
 * The rules: the phone's own opening wins. Never more than one attempt at a
 * time, three for each connection, none before the receiver listens (an early
 * channel had nobody behind it, K3342), none while another link is being set up
 * (two at once crash btstack), none while Android Auto or a cable has the car.
 * When airplayd says that the session has ended, a phone that is still connected
 * gets another round (CALL_AGAIN). If its Bluetooth link has gone too, we wait for
 * the next one: the car isn't made to dial it.
 * The channel is never guessed. If btstack ended during an attempt twice in a
 * row (CALL_TRYING counts), we stop until the switch is turned off and on.
 *
 * Log: "CarPlay call:" in aabt.log. A phone is #xxxx, 16 bits made from its
 * address, never the address or the name.
 */
enum { C_QUERY, C_PARSE, C_OPEN, C_CLOSE, C_TABLE, C_COUNT };
struct btcall {
    uint32_t entry, reg;                            /* ELF entry point; RF_RegisterServer, to tell the builds apart */
    struct { uint32_t addr, w[4]; } fn[C_COUNT];
};
static const struct btcall btcalls[] = {
#include "btcalls_auto.h"
};
static const struct btcall *bc;                     /* NULL: this btstack is not known well enough, we only wait */

#ifndef CALL_QUERY
#define CALL_QUERY(tok)         ((int (*)(void *, int))bc->fn[C_QUERY].addr)(tok, 0)
#define CALL_PARSE(tok)         ((int (*)(void *))bc->fn[C_PARSE].addr)(tok)
#define CALL_OPEN(rm, n, chan)  ((int (*)(void *, int, void *, int))bc->fn[C_OPEN].addr)(rm, n, chan, 7)
#define CALL_CLOSE(chan)        ((int (*)(void *))bc->fn[C_CLOSE].addr)(chan)
#define P32(v)                  ((void *)(uintptr_t)(v))
#endif
#define A32(p)   ((uint32_t)(uintptr_t)(p))
#define U32(p,o) (*(uint32_t *)((uint8_t *)(p) + (o)))
#define U16(p,o) (*(uint16_t *)((uint8_t *)(p) + (o)))

#ifndef CALL_TRYING
#define CALL_TRYING "/mnt/ota/aabt/calling"         /* there while an attempt runs: how many ended with btstack's end */
#endif
#ifndef CALL_OFF
#define CALL_OFF    "/mnt/app/eso/aabt/call_off"    /* the switch */
#endif
#ifndef CALL_AGAIN
#define CALL_AGAIN  "/ramdisk/wlcp/bt-reopen"       /* airplayd: the iPhone has left, or is back from the cable: once more, please */
#endif
#ifndef CALL_LISTENS
#define CALL_LISTENS "/ramdisk/wlcp/receiver-ready" /* card/cp/start.sh: the receiver really listens (CP_READY comes seconds earlier) */
#endif
#define CALL_STATUS WLAA_DIR "/wcp.call"            /* one line for the status */
#define CALL_AFTER  3       /* seconds a link is left alone first */
#define CALL_TRIES  3
#define CALL_WAIT   12      /* seconds an attempt may take */

/* btstack's table of phones, in its record "bt" (the code at C_TABLE reads it with these numbers) */
#define TAB_AT    0x360
#define TAB_N     4
#define TAB_SIZE  0x234
#define TAB_ADDR  0x13
#define TAB_STATE 0x26      /* 0 free, 3 connected, 1 and 2 being set up, more: being torn down */

enum { ST_IDLE, ST_ASKED, ST_ANSWER, ST_OPENING, ST_OPEN, ST_CLOSING, ST_LATE, ST_DEAD };
static volatile int call_state;             /* changed under cp_mx */
static volatile int call_res, call_ch, call_close, call_reason;
static volatile int cp_asking;              /* the phone opens its own channel, not open yet */
static uint8_t *volatile call_tab;
static uint32_t call_tok[0x100 / 4], call_chan[0x200 / 4];
static uint8_t call_ask[26] = { 0x35, 0x11, 0x1c, 0x00, 0x00, 0x00, 0x00, 0xde, 0xca, 0xfa, 0xde, 0xde, 0xca, 0xde, 0xaf, 0xde, 0xca, 0xca, 0xfe,
                                0x00, 0x64, 0x35, 0x03, 0x09, 0x00, 0x04 };     /* that service, at most 100 bytes, attribute 4 */
static struct { uint8_t a[6]; int st, tries, none, again; volatile int done, aa; long since, next; } link_[TAB_N];
static int call_who = -1, call_off_for_good;       /* the phone of the running attempt */
static long call_began, call_tick_at, call_again_at;
static const char *call_why;

static unsigned phone_no(const uint8_t *a)
{
    uint32_t h = 0x811c9dc5u;
    int i;
    for (i = 0; i < 6; i++) { h ^= a[i]; h *= 0x01000193u; }
    return (h ^ (h >> 16)) & 0xffff;
}

/* Which phone is this (an event's +0xc), -1: none of the table. */
static int phone_of(const uint8_t *p)
{
    uint32_t d = call_tab ? U32(p, 0xc) - A32(call_tab) : 1;
    return d % TAB_SIZE == 0 && d / TAB_SIZE < TAB_N ? (int)(d / TAB_SIZE) : -1;
}

static void call_says(const char *fmt, ...)
{
    char t[160], s[180];
    va_list ap_;
    va_start(ap_, fmt);
    vsnprintf(t, sizeof t, fmt, ap_);
    va_end(ap_);
    lg("CarPlay call: %s", t);
    snprintf(s, sizeof s, "%s\n", t);
    put_file(CALL_STATUS, s);
}

/* btstack's thread: the phone's answer. It can only be read in here. */
static void call_answer(uint8_t *ev)
{
    uint8_t *tok = (uint8_t *)call_tok;
    int ch = 0, rc = -1, res = -1, st;
    if (U32(ev, 8) != A32(tok)) return;
    if (call_state == ST_ASKED && ev[0] == 0x46) {
        U16(tok, 0x36) = 4; U16(tok, 0x38) = 3; tok[0x3a] = 0;          /* attribute 4, the value after UUID 3: the channel */
        rc = CALL_PARSE(tok);
        if (rc == 0 && U32(tok, 0x3c) == 1 && U16(tok, 0x40) == 1 && U32(tok, 0x44)) ch = *(const uint8_t *)P32(U32(tok, 0x44));
        if (ch >= 1 && ch <= 30) res = 1;
        else if (rc == 1) res = 0;                                      /* answered: no such service */
    }
    pthread_mutex_lock(&cp_mx);
    st = call_state;
    if (st == ST_ASKED) { call_res = res; call_ch = ch; call_state = ST_ANSWER; }
    else if (st == ST_LATE) call_state = ST_IDLE;
    pthread_mutex_unlock(&cp_mx);
    lg("CarPlay call: answer 0x%02x, read %d, channel %d%s", ev[0], rc, ch, st == ST_LATE ? " (too late)" : "");
}

/* btstack's thread: our channel. */
static void call_event(void *chan, uint8_t *p)
{
    int st, ok = 0;
    switch (p[0]) {
    case 2:
        pthread_mutex_lock(&cp_mx);
        if (call_state == ST_OPENING && !cp_open && !cp_asking) { cp_start(chan); call_state = ST_OPEN; ok = 1; }
        else { call_state = ST_CLOSING; call_close = 1; }
        pthread_mutex_unlock(&cp_mx);
        if (ok) cp_opened("opened by the car");
        else lg("CarPlay call: our channel opened too late, it is closed again");
        break;
    case 4:
        pthread_mutex_lock(&cp_mx);
        st = call_state;
        if (cp_chan == chan) { cp_open = 0; cp_tx_busy = 0; cp_chan = cp_chan_mem; }
        if (st == ST_OPEN || st == ST_OPENING || st == ST_CLOSING) call_state = ST_IDLE;
        call_reason = U16(p, 4); call_close = 0;
        pthread_mutex_unlock(&cp_mx);
        lg("CarPlay: channel closed (the car's, %s, reason %d)", st == ST_OPEN ? "was open" : st == ST_OPENING ? "the phone did not open it" : "as asked", call_reason);
        break;
    case 5: case 6: cp_data(chan, p); break;
    default: break;
    }
}

static void call_end(const char *what, long again)
{
    unlink(CALL_TRYING);
    if (call_who >= 0) {
        link_[call_who].next = secs() + again;
        call_says("phone #%04x: %s (try %d, %ld s)", phone_no(link_[call_who].a), what, link_[call_who].tries, secs() - call_began);
    }
    call_who = -1;
}

/* How many attempts in a row ended with btstack. */
static int call_crashes(void)
{
    int n = 0;
    FILE *f = fopen(CALL_TRYING, "r");
    if (!f) return 0;
    if (fscanf(f, "%d", &n) != 1) n = 1;
    fclose(f);
    return n;
}

static int call_mark(void)
{
    char t[16];
    int ok, fd, n = snprintf(t, sizeof t, "%d\n", call_crashes() + 1);
    fd = open(CALL_TRYING, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0) return 0;
    ok = write(fd, t, (size_t)n) == n && fsync(fd) == 0;
    close(fd);
    return ok;
}

static void call_set(int from, int to)
{
    pthread_mutex_lock(&cp_mx);
    if (call_state == from) call_state = to;
    pthread_mutex_unlock(&cp_mx);
}

static void call_start(int i)
{
    uint8_t *tok = (uint8_t *)call_tok;
    int rc;
    if (!call_mark()) { link_[i].next = secs() + 30; call_says("not possible: %s cannot be written", CALL_TRYING); return; }
    link_[i].tries++;
    call_who = i; call_began = secs();
    memset(call_tok, 0, sizeof call_tok);
    U32(tok, 8) = A32(call_tab + i * TAB_SIZE);
    tok[0xc] = 6;                                                       /* search and attributes in one */
    U32(tok, 0x10) = A32(call_ask); U16(tok, 0x14) = sizeof call_ask;
    U32(tok, 0x18) = A32(call_answer);
    U16(tok, 0x36) = 4;
    call_set(ST_IDLE, ST_ASKED);
    lg("CarPlay call: phone #%04x waits for the car: asking for its iAP2 service (try %d)", phone_no(link_[i].a), link_[i].tries);
    rc = CALL_QUERY(tok);
    if (rc == 2) return;
    /* 0x11, 0x12, 0x15: refused before it was queued. Anything else: btstack may still hold it, so it is never touched again. */
    call_set(ST_ASKED, rc == 0x11 || rc == 0x12 || rc == 0x15 ? ST_IDLE : ST_DEAD);
    lg("CarPlay call: question refused, status %d", rc);
    call_end(call_state == ST_DEAD ? "stopped until the next start" : "could not be asked", 5);
}

static void call_open(void)
{
    uint8_t *e = call_tab + call_who * TAB_SIZE, *chan = (uint8_t *)call_chan;
    int rc, res = call_res;
    if (cp_open || cp_asking) { call_set(ST_ANSWER, ST_IDLE); return; }     /* call_step says so */
    if (res != 1 || e[TAB_STATE] != 3 || memcmp(e + TAB_ADDR, link_[call_who].a, 6) != 0) {
        call_set(ST_ANSWER, ST_IDLE);
        if (res == 0 && ++link_[call_who].none >= 2) link_[call_who].done = 1;
        call_end(res == 0 ? "no iAP2 service (not an iPhone, or not ready yet)" : res == 1 ? "its link has gone" : "no usable answer", res == 0 ? 30 : 5);
        return;
    }
    memset(call_chan, 0, sizeof call_chan);
    U32(chan, 8) = A32(call_event); U16(chan, 0xc) = 0x13ab;
    call_set(ST_ANSWER, ST_OPENING);
    rc = CALL_OPEN(e, call_ch, chan);
    lg("CarPlay call: opening the phone's channel %d: status %d", call_ch, rc);
    if (rc == 2) return;
    call_set(ST_OPENING, rc == 5 ? ST_DEAD : ST_IDLE);                      /* 5: btstack still holds this channel */
    call_end(rc == 5 ? "stopped until the next start" : "the channel could not be opened", 5);
}

/* The running attempt. */
static void call_step(void)
{
    int st;
    if (call_close) { call_close = 0; lg("CarPlay call: closing our channel: status %d", CALL_CLOSE(call_chan)); }
    if (call_who < 0) return;
    if (call_state == ST_ANSWER) call_open();
    if (call_who < 0) return;
    st = call_state;
    if (st == ST_OPEN) { link_[call_who].done = 1; call_end("its channel is open", 0); }
    else if (cp_open || cp_asking) { call_set(ST_ASKED, ST_LATE); call_end("it opened its own channel first", 0); }
    else if (st == ST_IDLE) call_end("it closed the channel before it was open", 5);
    else if (secs() - call_began >= CALL_WAIT) {
        call_set(ST_ASKED, ST_LATE); call_set(ST_OPENING, ST_CLOSING);      /* both wait for btstack's last word before the next try */
        call_end("no answer in time", 5);
    }
}

/* Who is connected? Says so in the log, whether we may call or not. Returns 1 while a link is being set up or torn down. */
static int call_look(void)
{
    int i, st, other = 0;
    for (i = 0; i < TAB_N; i++) {
        const volatile uint8_t *e = call_tab + i * TAB_SIZE;
        uint8_t a[6];
        int k;
        st = e[TAB_STATE];
        for (k = 0; k < 6; k++) a[k] = e[TAB_ADDR + k];
        if (st != 0 && st != 3) other = 1;
        if (link_[i].st == 3 && (st != 3 || memcmp(a, link_[i].a, 6) != 0)) { lg("Bluetooth: phone #%04x has gone", phone_no(link_[i].a)); link_[i].st = 0; }
        if (st == 3 && link_[i].st != 3) {
            memcpy(link_[i].a, a, 6);
            link_[i].tries = link_[i].none = link_[i].again = link_[i].done = link_[i].aa = 0;
            link_[i].since = secs(); link_[i].next = 0;
            lg("Bluetooth: phone #%04x is connected", phone_no(a));
        }
        link_[i].st = st;
    }
    return other;
}

/* The iPhone's session has ended and its Bluetooth link stayed: a new round for it. Each request is taken away and decided
 * once: at most one in 60 s, two for each connection, none while a channel is open. */
static void call_again(void)
{
    int i, n = 0;
    if (access(CALL_AGAIN, F_OK) != 0) return;
    unlink(CALL_AGAIN);
    if (cp_open || cp_asking || call_who >= 0 || call_state != ST_IDLE) { lg("CarPlay call: asked to call again: a channel is there already"); return; }
    if (call_again_at && secs() - call_again_at < 60) { lg("CarPlay call: asked to call again: too soon after the last one"); return; }
    for (i = 0; i < TAB_N; i++) {
        if (link_[i].st != 3 || link_[i].aa || link_[i].none >= 2 || link_[i].again >= 2) continue;
        if (link_[i].done || link_[i].tries) { link_[i].again++; n++; }
        link_[i].done = link_[i].tries = 0;
    }
    if (n) call_again_at = secs();
    lg("CarPlay call: the iPhone's session has ended: %s", n ? "its turn again" : "no phone to call again");
}

static void call_tick(void)
{
    const char *why = NULL;
    int i, other;
    if (!bc || !call_tab) return;
    call_step();
    if (secs() < call_tick_at) return;
    call_tick_at = secs() + 1;
    other = call_look();
    call_again();
    if (call_who >= 0 || call_state != ST_IDLE || cp_open || cp_asking) return;
    for (i = 0; i < TAB_N; i++)
        if (link_[i].st == 3 && !link_[i].done && !link_[i].aa && link_[i].tries < CALL_TRIES && secs() - link_[i].since >= CALL_AFTER && secs() >= link_[i].next) break;
    if (i == TAB_N) return;
    if (access(CALL_OFF, F_OK) == 0) { why = "not called: switched off"; call_off_for_good = 0; }
    else if (call_off_for_good) why = "not called: btstack ended twice during a call. Switch it off and on to try again";
    else if (!cp_port()) why = "not called: CarPlay is stopped";
    else if (access(CABLE_IPHONE, F_OK) == 0) why = "not called: an iPhone is on the cable";
    else if (aa_busy()) why = "not called yet: Android Auto has a phone";
    else if (access(CALL_LISTENS, F_OK) != 0) why = "not called yet: the receiver is still starting";
    else if (other) why = "not called yet: another phone is just connecting";
    if (why) { if (why != call_why) call_says("phone #%04x: %s", phone_no(link_[i].a), why); call_why = why; return; }
    call_why = NULL;
    call_start(i);
}

/* Android Auto's channel has opened: that phone is not called. */
static void call_not(const uint8_t *p)
{
    int i = phone_of(p);
    if (i >= 0) link_[i].aa = 1;
}

#ifndef AABT_HOST_TEST
static void call_init(void)
{
    size_t i;
    int k;
    for (i = 0; i < sizeof btcalls / sizeof btcalls[0] && !bc; i++) {
        if (*(const uint32_t *)0x100018 != btcalls[i].entry || bs->fn[F_RF_REGISTER].addr != btcalls[i].reg) continue;
        for (k = 0; k < C_COUNT && memcmp((const void *)btcalls[i].fn[k].addr, btcalls[i].fn[k].w, 16) == 0; k++) { }
        if (k == C_COUNT) bc = &btcalls[i];
    }
    call_tab = (uint8_t *)dlsym(RTLD_DEFAULT, "bt");
    if (call_tab) call_tab += TAB_AT;
    if (!bc || !call_tab) { bc = NULL; call_says("not possible with this btstack: the iPhone has to start it"); return; }
    k = call_crashes();
    if (k >= 2) call_off_for_good = 1;
    lg("CarPlay call: ready%s, %d earlier ended with btstack", access(CALL_OFF, F_OK) == 0 ? ", but switched off" : "", k);
}
#else
static void call_init(void) { }
#endif
