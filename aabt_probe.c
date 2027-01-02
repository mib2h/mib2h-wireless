/*
 * aabt_probe.c - wireless Android Auto, step 2b, the Bluetooth half (TEST ONLY).
 *
 * Preloaded into a known factory btstack (btstacks.h) by btstack_wrapper.sh.
 * Once the USB half (wlaa_usb.c, started from the green menu) listens on the
 * hotspot, it adds an Android Auto Wireless service (RFCOMM server + SDP
 * record, UUID 4de17a00-52cb-11e6-bdf4-0800200c9a66) to the car's Bluetooth.
 * When a phone opens it, it sends WifiStartRequest (the hotspot's address and
 * port), answers WifiInfoRequest with the hotspot's name, password and radio
 * address, and notes the time for the USB half, which then takes the phone's
 * connection. Until the USB half runs, Bluetooth is exactly as it was.
 *
 * No Wi-Fi command is run and no firewall rule changed. The hotspot's details
 * are read from /tmp/uaputl.cfg, which the unit writes itself, the password as
 * found and checked by wlaa_hotspot.c (wlaa_ap.h), and the port is one the unit's firewall already lets phones on its hotspot reach.
 *
 * Message layout checked against korhojoa/mib2-shared-crates btsvc-core
 * (MIT OR Apache-2.0) and gal-extender (GPL-3.0-only).
 *
 * It does nothing on an unknown btstack, nor unless the wrapper set AABT_ON=1,
 * so a child process that inherits the preload is untouched.
 *
 * Log: /tmp/aabt.log, and <card>/aabt/aabt.log when a card has an aabt/
 * folder (512 KB cap each). The hotspot name and password are never logged.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <stdint.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <time.h>
#include <dirent.h>
#include <dlfcn.h>
#include <pthread.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/select.h>
#include <sys/ioctl.h>
#include <net/if.h>
#ifndef AABT_HOST_TEST
#include <net/if_media.h>
#endif
#include <netinet/in.h>
#include <arpa/inet.h>

#define LOG_CAP (512 * 1024)
#ifndef WLAA_DIR
#define WLAA_DIR "/tmp"
#endif
#define READY   WLAA_DIR "/wlaa.ready"      /* the USB half: "<hotspot address> <port>" */
#define ACTIVE  WLAA_DIR "/wlaa.active"     /* the USB half: when Android Auto last had data */
#define SESSION WLAA_DIR "/wlaa.session"    /* us: seconds since start of the last hand-over */
#define STATUS  WLAA_DIR "/aabt.status"     /* one line for the green menu */
#define ASK     WLAA_DIR "/wlaa.ask"        /* wlaa_start.sh: Start was pressed while we run */
#include "wlaa_ap.h"

/* ---- the btstack functions (Blue SDK) ---------------------------------- */
typedef int (*sdp_add_t)(void *rec);
typedef int (*rf_register_t)(void *chan, void *svc, int credits);
typedef int (*rf_accept_t)(void *chan, int accept);
typedef int (*rf_send_t)(void *chan, void *pkt);
typedef int (*rf_credit_t)(void *chan, int n);
typedef int (*rf_framesize_t)(void *chan);

#include "btstacks.h"
static const struct btstack *bs;      /* the one we run in */
#ifndef AABT_HOST_TEST
#define SDP_ADD      ((sdp_add_t)bs->fn[F_SDP_ADD].addr)
#define RF_REGISTER  ((rf_register_t)bs->fn[F_RF_REGISTER].addr)
#define RF_ACCEPT    ((rf_accept_t)bs->fn[F_RF_ACCEPT].addr)
#define RF_SEND      ((rf_send_t)bs->fn[F_RF_SEND].addr)
#define RF_CREDIT    ((rf_credit_t)bs->fn[F_RF_CREDIT].addr)
#define RF_FRAMESIZE ((rf_framesize_t)bs->fn[F_RF_FRAMESIZE].addr)
#endif

/* ---- log --------------------------------------------------------------- */
static pthread_mutex_t log_mx = PTHREAD_MUTEX_INITIALIZER;
static char card_log[256];

static void log_to(const char *path, const char *line, size_t n)
{
    struct stat st;
    int fd;
    if (stat(path, &st) == 0 && st.st_size > LOG_CAP) return;
    fd = open(path, O_WRONLY | O_CREAT | O_APPEND, 0644);
    if (fd < 0) return;
    if (write(fd, line, n) < 0) { /* nothing to do */ }
    close(fd);
}

static void lg(const char *fmt, ...)
{
    char line[600];
    struct timespec ts;
    va_list ap;
    int n;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    n = snprintf(line, sizeof line, "[%5ld.%03ld] ", (long)ts.tv_sec, ts.tv_nsec / 1000000);
    va_start(ap, fmt);
    n += vsnprintf(line + n, sizeof line - n - 1, fmt, ap);
    va_end(ap);
    if (n > (int)sizeof line - 2) n = sizeof line - 2;
    line[n++] = '\n';
    pthread_mutex_lock(&log_mx);
    log_to("/tmp/aabt.log", line, n);
    if (card_log[0]) log_to(card_log, line, n);
    pthread_mutex_unlock(&log_mx);
}

static void lg_hex(const char *what, const uint8_t *p, int n)
{
    char h[3 * 96 + 1];
    int i, m = n < 96 ? n : 96;
    for (i = 0; i < m; i++) sprintf(h + 3 * i, "%02x ", p[i]);
    h[3 * m] = 0;
    lg("%s %d bytes: %s%s", what, n, h, n > m ? "..." : "");
}

/* Any card or stick with an aabt/ folder: no fixed mount point. */
static void find_card(void)
{
    DIR *d = opendir("/fs");
    struct dirent *e;
    struct stat st;
    char p[200];
    if (!d) return;
    while ((e = readdir(d)) != NULL) {
        if (e->d_name[0] == '.') continue;
        snprintf(p, sizeof p, "/fs/%s/aabt", e->d_name);
        if (stat(p, &st) == 0 && S_ISDIR(st.st_mode)) {
            pthread_mutex_lock(&log_mx);
            snprintf(card_log, sizeof card_log, "%s/aabt.log", p);
            pthread_mutex_unlock(&log_mx);
            break;
        }
    }
    closedir(d);
}

/* ---- the Android Auto Wireless service --------------------------------- */
/* Blue SDK structures, zeroed and larger than the stack's own (read from the
 * OBEX, HFP and MAP servers). */
static uint32_t chan_mem[0x200 / 4];    /* RfChannel: +8 callback, +0xc max frame, +0xe priority */
static uint32_t svc_mem[16 / 4];        /* RfService: +0 serviceId (0 = the stack picks) */
static uint32_t rec_mem[0x40 / 4];      /* SdpRecord: +8 count, +0xc attributes, +0x10 class of device */
static uint32_t pkt_mem[0x100 / 4];     /* BtPacket: +8 data, +0xc length, +0xe flags */
static uint8_t tx[256];
static volatile int tx_busy;

struct sdp_attr { uint16_t id, len; const uint8_t *value; uint16_t flags; uint16_t pad; };

static const uint8_t a_class[] = { 0x35, 0x11, 0x1c,
    0x4d, 0xe1, 0x7a, 0x00, 0x52, 0xcb, 0x11, 0xe6, 0xbd, 0xf4, 0x08, 0x00, 0x20, 0x0c, 0x9a, 0x66 };
static uint8_t a_proto[] = { 0x35, 0x0c, 0x35, 0x03, 0x19, 0x01, 0x00,
                             0x35, 0x05, 0x19, 0x00, 0x03, 0x08, 0x00 /* channel */ };
static const uint8_t a_browse[] = { 0x35, 0x03, 0x19, 0x10, 0x02 };
static const uint8_t a_lang[] = { 0x35, 0x09, 0x09, 0x65, 0x6e, 0x09, 0x00, 0x6a, 0x09, 0x01, 0x00 };
static const uint8_t a_name[] = { 0x25, 0x16, 'A','n','d','r','o','i','d',' ','A','u','t','o',' ',
                                  'W','i','r','e','l','e','s','s', 0 };
static struct sdp_attr attrs[] = {
    { 0x0001, sizeof a_class,  a_class,  0, 0 },
    { 0x0004, sizeof a_proto,  a_proto,  0, 0 },
    { 0x0005, sizeof a_browse, a_browse, 0, 0 },
    { 0x0006, sizeof a_lang,   a_lang,   0, 0 },
    { 0x0100, sizeof a_name,   a_name,   0, 0 },
};

static char hotspot_ip[32];
static int tcp_port;                     /* 0: the USB half does not listen */
static struct timespec told_at;          /* when the phone got the details */

static struct wlaa_ap ap;                /* the hotspot's details */
static int read_ap(const char *path) { return ap_read(path, &ap); }

static void put_file(const char *path, const char *text)
{
    int fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0) return;
    if (write(fd, text, strlen(text)) < 0) { /* nothing to do */ }
    close(fd);
}

/* Is the USB half listening, and where. Asked again for every phone. */
/* Android Auto is running over Wi-Fi (data in the last 5 s). Golf, 2026-12-24:
 * the phone opened this channel again in the middle of a session; offered the
 * hotspot again, it made a second connection and the working one was lost. */
static int session_running(void)
{
    struct timespec t;
    long at = 0;
    int ok;
    FILE *f = fopen(ACTIVE, "r");
    if (!f) return 0;
    ok = fscanf(f, "%ld", &at) == 1;
    fclose(f);
    clock_gettime(CLOCK_MONOTONIC, &t);
    return ok && at <= (long)t.tv_sec && (long)t.tv_sec - at <= 5;
}

static int read_ready(void)
{
    char b[64], ip[32];
    int port = 0;
    FILE *f = fopen(READY, "r");
    tcp_port = 0;
    if (!f) return 0;
    if (fgets(b, sizeof b, f) && sscanf(b, "%31s %d", ip, &port) == 2 && port > 0 && port < 65536 &&
        inet_addr(ip) != INADDR_NONE) {
        strcpy(hotspot_ip, ip);
        tcp_port = port;
    }
    fclose(f);
    return tcp_port != 0;
}

#include "first_phone.h"

#define HOTSPOT_OFF "SWITCH ON THE HOTSPOT: in the unit's Wi-Fi menu, then try again\n"
#define HOTSPOT_ASK "Bluetooth is connected, waiting for the phone to join the hotspot. Is it switched on in the unit's Wi-Fi menu?\n"

/* 1 on, -1 cannot tell. A question to the network driver, no command. "Active"
 * only means that somebody has joined: Golf, 2026-12-24, status 1 with the
 * hotspot on and nobody on it, 3 with the phone. So it can never say "off";
 * that comes from the phone (it searches and does not find it). */
static int hotspot_on(void)
{
#ifdef AABT_HOST_TEST
    return fake_hotspot;
#else
    struct ifmediareq m;
    int rc, s = socket(AF_INET, SOCK_DGRAM, 0);
    if (s < 0) return -1;
    memset(&m, 0, sizeof m);
    strncpy(m.ifm_name, "uap0", sizeof m.ifm_name - 1);
    rc = ioctl(s, SIOCGIFMEDIA, &m);
    close(s);
    if (rc != 0) return -1;
    lg("hotspot status word %#x, media %#x", m.ifm_status, m.ifm_active);
    if (!(m.ifm_status & IFM_AVALID)) return -1;
    return (m.ifm_status & IFM_ACTIVE) ? 1 : -1;
#endif
}

/* WifiStartRequest { string ip_address = 1; int32 port = 2; } in a
 * 4-byte frame: u16 BE payload length, u16 BE message id (1). */
static int build_start_request(uint8_t *out)
{
    int ipn = (int)strlen(hotspot_ip), n = 4, len;
    out[n++] = 0x0a; out[n++] = (uint8_t)ipn;
    memcpy(out + n, hotspot_ip, ipn); n += ipn;
    out[n++] = 0x10;
    if (tcp_port > 0x3fff) out[n++] = (uint8_t)(0x80 | (tcp_port & 0x7f)), out[n++] = (uint8_t)(0x80 | ((tcp_port >> 7) & 0x7f)), out[n++] = (uint8_t)(tcp_port >> 14);
    else out[n++] = (uint8_t)(0x80 | (tcp_port & 0x7f)), out[n++] = (uint8_t)(tcp_port >> 7);
    len = n - 4;
    out[0] = (uint8_t)(len >> 8); out[1] = (uint8_t)len;
    out[2] = 0; out[3] = 1;
    return n;
}

static int put_str(uint8_t *out, int n, int field, const char *v)
{
    int len = (int)strlen(v);
    out[n++] = (uint8_t)(field << 3 | 2); out[n++] = (uint8_t)len;
    memcpy(out + n, v, len);
    return n + len;
}

/* WifiInfoResponse { ssid = 1; key = 2; bssid = 3; security_mode = 4
 * (8 = WPA2 personal); access_point_type = 5 (1 = dynamic) }, id 3. */
static int build_info_response(uint8_t *out)
{
    int n = 4;
    n = put_str(out, n, 1, ap.ssid);
    n = put_str(out, n, 2, ap.key);
    n = put_str(out, n, 3, ap.mac);
    out[n++] = 0x20; out[n++] = 8;
    out[n++] = 0x28; out[n++] = 1;
    out[0] = 0; out[1] = (uint8_t)(n - 4); out[2] = 0; out[3] = 3;
    return n;
}

static const char *msg_name(int id)
{
    switch (id) {
    case 1: return "WifiStartRequest";  case 2: return "WifiInfoRequest";
    case 3: return "WifiInfoResponse";  case 4: return "WifiVersionRequest";
    case 5: return "WifiVersionResponse"; case 6: return "WifiConnectStatus";
    case 7: return "WifiStartResponse"; case 8: return "WifiPingRequest";
    case 9: return "WifiPingResponse";  case 11: return "WifiSetupInfo";
    }
    return "unknown";
}

/* For the USB half: a phone that connects now has been sent by us. */
static void handed_over(void)
{
    char t[24];
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    snprintf(t, sizeof t, "%ld\n", (long)now.tv_sec);
    put_file(SESSION, t);
}

static void send_frame(void *chan, const uint8_t *buf, int n, const char *what)
{
    uint8_t *pkt = (uint8_t *)pkt_mem;
    int fs, rc;
    if (tx_busy) { lg("send %s skipped: previous packet not sent yet", what); return; }
    fs = RF_FRAMESIZE(chan);
    if (n > fs) { lg("send %s skipped: %d bytes, frame size %d", what, n, fs); return; }
    memcpy(tx, buf, n);
    memset(pkt_mem, 0, sizeof pkt_mem);
    *(uint8_t **)(pkt + 8) = tx;
    *(uint16_t *)(pkt + 0xc) = (uint16_t)n;
    *(uint16_t *)(pkt + 0xe) = 1;            /* as the SIM Access server does */
    tx_busy = 1;
    rc = RF_SEND(chan, pkt);
    lg("send %s (%d bytes, frame size %d): status %d", what, n, fs, rc);
    if (rc != 0 && rc != 2) tx_busy = 0;      /* 0 done, 2 pending: event 6 follows */
}

static volatile int aa_open;                /* the phone's channel is open */
static volatile int aa_asked;               /* somebody pressed Start: the phone gets its offer now */
static volatile int aa_tries;               /* offers made again on this channel */
static volatile long aa_offered;            /* when the last offer went out, 0: never */

/* The offer to an Android phone on its open channel. */
static void aa_offer(void *chan)
{
    uint8_t f[64];
    int n;
    aa_waits = 0;
    if (!read_ready()) { lg("the USB half is not running: nothing sent"); return; }
    if (session_running()) { lg("Android Auto is already running: no new offer"); return; }
    if (cp_busy()) { lg("CarPlay has a phone: Android Auto waits"); aa_waits = 1; return; }
    claim(&aa_claim); aa_was = 1; aa_offered = secs(); aa_asked = 0;
    if (cp_port()) hold(1);                 /* now, not at the next look */
    if (hotspot_on() != 1) put_file(STATUS, HOTSPOT_ASK);
    n = build_start_request(f);
    lg_hex("WifiStartRequest", f, n);
    send_frame(chan, f, n, "WifiStartRequest");
}

/* The offer once more, on a channel that stayed open. After a drop phones close their channel and open it
 * anew, within 33 s in all 12 drops of a Passat, and the offer goes out with that. One kept it open
 * (K4525, 2026-12-30): five minutes and twelve times Start, and it was never asked again.
 * Called every 2 s, by a thread of our own like CarPlay's sends. */
#define AGAIN_LEFT_S  15                    /* since the phone was last here */
#define AGAIN_S       (CLAIM_S + 1)         /* since an offer that brought nobody */
#define AGAIN_MAX     5
static void aa_again(void)
{
    long here = stamp_in(PHONE_AA);
    if (access(ASK, F_OK) == 0) { unlink(ASK); aa_asked = 1; }
    if (access(OFF_AA, F_OK) == 0 || !aa_open || aa_waits) return;
    if (recent(here, 3) || session_running()) { aa_tries = 0; aa_asked = 0; return; }     /* it is here */
    if (tx_busy || cp_busy() || !read_ready()) return;
    if (aa_asked) aa_tries = 0;
    else if (aa_tries >= AGAIN_MAX || recent(here > aa_offered ? here : aa_offered, here > aa_offered ? AGAIN_LEFT_S : AGAIN_S)) return;
    aa_tries++;
    lg("the phone is not here and keeps its channel open: offer %d of %d%s", aa_tries, AGAIN_MAX, aa_asked ? " (Start pressed)" : "");
    aa_offer(chan_mem);
    put_file(STATUS, aa_tries < AGAIN_MAX ? "the phone has left: it is asked again\n"
                                          : "THE PHONE DOES NOT ANSWER: switch its Bluetooth off and on\n");
}

/* Runs in btstack's own thread, as every RFCOMM callback does. */
static void call_not(const uint8_t *p);          /* wcp_call.h */
static void rf_callback(void *chan, uint8_t *p)
{
    int ev = p[0], rc, n;
    switch (ev) {
    case 1:
        if (!card_log[0]) find_card();    /* the card may have mounted after btstack started */
        rc = RF_ACCEPT(chan, 1);
        lg("phone opens the Android Auto channel: accept status %d", rc);
        break;
    case 2:
        lg("channel open");
        call_not(p);
        tx_busy = 0; aa_open = 1; aa_tries = 0;
        aa_offer(chan);
        break;
    case 3:
        lg("phone closes the channel");
        aa_open = 0;
        break;
    case 4:
        lg("channel closed");
        tx_busy = 0; aa_waits = 0; aa_open = 0;
        break;
    case 5: {
        uint16_t len = *(uint16_t *)(p + 8);
        const uint8_t *d = *(const uint8_t **)(p + 0xc);
        int id = d && len >= 4 ? (d[2] << 8) | d[3] : 0;
        if (id) lg("from the phone: %s (id %d), payload %d bytes", msg_name(id), id, (d[0] << 8) | d[1]);
        if (id == 2 || id == 6 || id == 7) lg_hex("from the phone", d, len);
        rc = RF_CREDIT(chan, 1);
        if (rc != 0) lg("credit status %d", rc);
        if (id == 2) {
            uint8_t f[256];
            if (!read_ap(AP_CFG)) { lg("hotspot details missing: nothing sent. Is the hotspot on? See wlaa_hotspot.log"); break; }
            n = build_info_response(f);
            send_frame(chan, f, n, "WifiInfoResponse (hotspot details, not logged)");
            memset(f, 0, sizeof f);
            clock_gettime(CLOCK_MONOTONIC, &told_at);
            handed_over();
        }
        if (id == 7 && len >= 6 && d[4] == 0x18 && d[5] == 0) handed_over();   /* it accepts: one that is still on the hotspot may not ask for the details */
        if (id == 6 && len >= 6 && d[4] == 8 && d[5] == 0) {
            lg("RESULT: the phone says it joined the car's hotspot");
            put_file(STATUS, "the phone joined the hotspot\n");
        } else if (id == 6) {
            struct timespec t;
            clock_gettime(CLOCK_MONOTONIC, &t);
            /* Golf, 2026-12-24: 36 s of searching with the hotspot off, 0.1 s with a wrong password. */
            if (t.tv_sec - told_at.tv_sec >= 5) {
                lg("RESULT: the phone searched and did not find the hotspot. Is it switched on?");
                put_file(STATUS, HOTSPOT_OFF);
            } else {
                lg("RESULT: the phone refused the hotspot's details at once. Is the password right?");
                put_file(STATUS, "THE PHONE REFUSED THE HOTSPOT DETAILS: see the log\n");
            }
        }
        break;
    }
    case 6:
        lg("sent");
        tx_busy = 0;
        break;
    default:
        lg("event %d", ev);
    }
}

/* The car's own Bluetooth address in btstack's record "bt" (btstacks.h), or NULL. */
static const volatile uint8_t *own_address(void)
{
    const uint8_t *p = bs && bs->own ? (const uint8_t *)dlsym(RTLD_DEFAULT, "bt") : NULL;
    return p ? p + bs->own : NULL;
}
static int address_known(const volatile uint8_t *a)
{
    int i, z = 1, f = 1;
    for (i = 0; i < 6; i++) { if (a[i]) z = 0; if (a[i] != 0xff) f = 0; }
    return !z && !f;
}

/* Registering before btstack has set up its lists would crash it. The lists of
 * RFCOMM and SDP are set up in one go when it starts (P4521: 0x1d5fa8, in the
 * same record); its own address comes later, from the Bluetooth chip. So: known
 * address = ready, for Android Auto and CarPlay alike. In cars that took 6 s (all
 * five logs). It waits as long as it takes: "30 s at most, then go on" crashed
 * btstack in 2 of 4 starts of an emulated K3342, which is several times slower.
 * No address after READY_MAX: the chip is dead, so nothing is registered (-1).
 * A btstack whose place for the address we don't know: 30 s, as at the very start.
 * Returns the seconds waited. */
#ifndef READY_STEP
#define READY_STEP 2
#endif
#define READY_MAX 300
static int wait_for_stack(const volatile uint8_t *a)
{
    int s = 0;
    while (s < (a ? READY_MAX : 28) && !(a && address_known(a))) { sleep(READY_STEP); s += 2; }
    if (a && !address_known(a)) return -1;
    sleep(READY_STEP);                               /* what btstack itself registers goes first */
    return s + 2;
}

#include "wcp_bridge.h"

static void *setup_thread(void *arg)
{
    uint8_t *chan = (uint8_t *)chan_mem;
    uint32_t *rec = rec_mem;
    int i, rc = -1;
    (void)arg;
    lg("waiting for the Bluetooth stack");
    i = wait_for_stack(own_address());
    if (i < 0) { lg("giving up: the Bluetooth chip has no address after %d s", READY_MAX); return NULL; }
    lg("Bluetooth stack: %s after %d s", own_address() ? "ready" : "no sign to wait for, going on", i);
    find_card();
    lg("aabt_probe step 2b (%s %s); card log %s", __DATE__, __TIME__, card_log[0] ? card_log : "none");
    lg("waiting for the USB half (green menu > Wireless > Start)");
    while (!read_ready()) sleep(2);
    lg("the USB half listens on %s port %d", hotspot_ip, tcp_port);
    if (!read_ap(AP_CFG)) {
        lg("hotspot details not there yet");
        put_file(STATUS, "HOTSPOT PASSWORD NOT FOUND YET: is the hotspot on?\n");
    }
    lg("hotspot name %d, key %d characters, %s", (int)strlen(ap.ssid), (int)strlen(ap.key),
       hotspot_on() == 1 ? "somebody is on it" : "nobody on it yet");

    *(void (**)(void *, uint8_t *))(chan + 8) = rf_callback;
    *(uint16_t *)(chan + 0xc) = 0x13ab;
    for (i = 0; i < 36; i++) {
        rc = RF_REGISTER(chan, svc_mem, 4);
        if (rc == 0) break;
        lg("RFCOMM server not registered yet: status %d", rc);
        sleep(5);
    }
    if (rc != 0) { lg("giving up: RFCOMM server not registered"); return NULL; }
    a_proto[sizeof a_proto - 1] = ((uint8_t *)svc_mem)[0];
    lg("RFCOMM server registered on channel %d", a_proto[sizeof a_proto - 1]);

    ((uint8_t *)rec)[8] = sizeof attrs / sizeof attrs[0];
    rec[3] = (uint32_t)(uintptr_t)attrs;
    for (i = 0; i < 36; i++) {
        rc = SDP_ADD(rec);
        if (rc == 0) break;
        lg("SDP record not added yet: status %d", rc);
        sleep(5);
    }
    if (rc != 0) { lg("giving up: SDP record not added"); return NULL; }
    if (!card_log[0]) find_card();
    lg("SDP record added: the phone can now find Android Auto Wireless on this car");
    for (i = 0; i < 20 && !read_ap(AP_CFG); i++) sleep(2);   /* wlaa_hotspot.c may still be looking */
    put_file(STATUS, read_ap(AP_CFG) ? "ready for the phone\n" : "HOTSPOT PASSWORD NOT FOUND YET: is the hotspot on?\n");
    for (;;) { sleep(2); aa_again(); }
    return NULL;
}

#ifndef AABT_HOST_TEST
/* The entry point is the same, so the program is loaded where the entry says and
 * every address lies inside its code. */
static int same_code(const struct btstack *b)
{
    int i;
    for (i = 0; i < F_COUNT; i++)
        if (memcmp((const void *)b->fn[i].addr, b->fn[i].w, sizeof b->fn[i].w) != 0) return 0;
    return 1;
}

__attribute__((constructor)) static void aabt_init(void)
{
    const char *on = getenv("AABT_ON");
    pthread_t t;
    pthread_attr_t a;
    size_t i;
    if (!on || strcmp(on, "1") != 0) return;
    unsetenv("AABT_ON");      /* children of btstack: not us */
    /* The wrapper only preloads into a btstack of the right size; this is the
     * second check: the entry point, then the code at every address. */
    if (memcmp((const void *)0x100000, "\177ELF", 4) == 0)
        for (i = 0; i < sizeof btstacks / sizeof btstacks[0] && !bs; i++)
            if (*(const uint32_t *)0x100018 == btstacks[i].entry && same_code(&btstacks[i])) bs = &btstacks[i];
    if (!bs) { lg("btstack not known: doing nothing"); return; }
    lg("btstack %s, every address checked", bs->name);
    pthread_attr_init(&a);
    pthread_attr_setdetachstate(&a, PTHREAD_CREATE_DETACHED);
    if (pthread_create(&t, &a, setup_thread, NULL) != 0) lg("thread not started");
    if (pthread_create(&t, &a, cp_thread, NULL) != 0) lg("CarPlay thread not started");
    pthread_attr_destroy(&a);
}
#endif
