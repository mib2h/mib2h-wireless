/*
 * wcp_bridge.h - wireless CarPlay, step 1, the Bluetooth half (TEST ONLY).
 * Part of aabt_probe.c: only one library can sit in btstack, so Android Auto
 * and CarPlay share it. Each has its own switch, thread and channel.
 *
 * Once the CarPlay helper (wcp_bt.c) listens, the car offers the two services
 * an iPhone looks for: iAP2 (00000000-deca-fade-deca-deafdecacaff) and CarPlay
 * (ec884348-cd41-40a2-9727-575d50bf1fd3). What the iPhone sends on the iAP2
 * channel goes to the helper over 127.0.0.1, and back. Nothing is read or
 * changed here. When the iPhone waits for the car, wcp_call.h opens the channel. Records and event order as in chrzanowy/mhi2-wireless-carplay
 * bthook/ (GPL-3.0-or-later). Who may have the car: first_phone.h.
 */
#define CP_READY  WLAA_DIR "/wcp.ready"     /* the helper: "<port>" */
#define CP_BT     WLAA_DIR "/wcp.bt"        /* us: the car's own Bluetooth address, for the helper */
#define CP_RING   65536

static uint32_t cp_chan_mem[0x200 / 4], cp_svc_mem[16 / 4], cp_rec1[0x40 / 4], cp_rec2[0x40 / 4], cp_pkt_mem[0x100 / 4];
static uint8_t cp_tx[1000];
static volatile int cp_tx_busy, cp_open;
static void *volatile cp_chan = cp_chan_mem;    /* the channel in use: the one we offer, or the one we opened (wcp_call.h) */
static volatile unsigned cp_gen;            /* counts openings: one connection to the helper for each */
static volatile long cp_since;               /* when the channel opened */
static pthread_mutex_t cp_mx = PTHREAD_MUTEX_INITIALIZER;
static uint8_t cp_ring[CP_RING];
static unsigned cp_head, cp_tail, cp_lost;  /* running byte counts */

static const uint8_t cp1_class[] = { 0x35, 0x11, 0x1c,
    0x00, 0x00, 0x00, 0x00, 0xde, 0xca, 0xfa, 0xde, 0xde, 0xca, 0xde, 0xaf, 0xde, 0xca, 0xca, 0xff };
static uint8_t cp1_proto[] = { 0x35, 0x0c, 0x35, 0x03, 0x19, 0x01, 0x00, 0x35, 0x05, 0x19, 0x00, 0x03, 0x08, 0x00 };
static const uint8_t cp1_name[] = { 0x25, 0x0d, 'W','i','r','e','l','e','s','s',' ','i','A','P', 0 };
static const uint8_t cp2_class[] = { 0x35, 0x11, 0x1c,
    0xec, 0x88, 0x43, 0x48, 0xcd, 0x41, 0x40, 0xa2, 0x97, 0x27, 0x57, 0x5d, 0x50, 0xbf, 0x1f, 0xd3 };
static const uint8_t cp2_name[] = { 0x25, 0x11, 'W','i','r','e','l','e','s','s',' ','C','a','r','P','l','a','y', 0 };
static struct sdp_attr cp1_attrs[] = {
    { 0x0001, sizeof cp1_class, cp1_class, 0, 0 }, { 0x0004, sizeof cp1_proto, cp1_proto, 0, 0 },
    { 0x0005, sizeof a_browse, a_browse, 0, 0 },   { 0x0006, sizeof a_lang, a_lang, 0, 0 },
    { 0x0100, sizeof cp1_name, cp1_name, 0, 0 },
};
static struct sdp_attr cp2_attrs[] = {
    { 0x0001, sizeof cp2_class, cp2_class, 0, 0 }, { 0x0005, sizeof a_browse, a_browse, 0, 0 },
    { 0x0006, sizeof a_lang, a_lang, 0, 0 },       { 0x0100, sizeof cp2_name, cp2_name, 0, 0 },
};

/* A channel is open, this one (under cp_mx). */
static void cp_start(void *chan)
{
    cp_head = cp_tail = cp_lost = 0; cp_tx_busy = 0; cp_chan = chan; cp_gen++; cp_open = 1;
}
static void cp_opened(const char *how)
{
    cp_since = secs();
    if (aa_busy()) { hold(1); lg("CarPlay: channel open (%s); Android Auto has a phone, so this one waits", how); }
    else { claim(&cp_claim); lg("CarPlay: channel open (%s)", how); }
}
static void cp_data(void *chan, uint8_t *p)
{
    unsigned len = *(uint16_t *)(p + 8), i;
    const uint8_t *d = *(const uint8_t **)(p + 0xc);
    int rc;
    if (p[0] == 6) { if (chan == cp_chan) cp_tx_busy = 0; return; }
    pthread_mutex_lock(&cp_mx);
    if (chan != cp_chan || !cp_open) len = 0;       /* a channel that is being closed */
    else if (d && cp_head - cp_tail + len <= CP_RING)
        for (i = 0; i < len; i++) cp_ring[cp_head++ % CP_RING] = d[i];
    else cp_lost += len;
    pthread_mutex_unlock(&cp_mx);
    rc = RF_CREDIT(chan, 1);
    if (rc != 0) lg("CarPlay: credit status %d", rc);
}
static int cp_port(void);
#include "wcp_call.h"

/* Runs in btstack's own thread: takes bytes in, never waits for anything. */
static void cp_callback(void *chan, uint8_t *p)
{
    int rc, yes;
    switch (p[0]) {
    case 1:
        pthread_mutex_lock(&cp_mx);
        yes = !(cp_open && cp_chan != chan);        /* ours is open already: one is enough */
        if (yes) cp_asking = 1;                     /* the phone's own opening wins over a call of ours */
        pthread_mutex_unlock(&cp_mx);
        rc = RF_ACCEPT(chan, yes);
        lg("CarPlay: iPhone opens the iAP2 channel: %s, status %d", yes ? "accepted" : "refused, the car's own is open", rc);
        if (rc != 0 && rc != 2) cp_asking = 0;
        break;
    case 2:
        pthread_mutex_lock(&cp_mx);
        cp_asking = 0; cp_start(chan);
        pthread_mutex_unlock(&cp_mx);
        rc = phone_of(p);
        if (rc >= 0) link_[rc].done = 1;
        cp_opened("opened by the iPhone");
        break;
    case 3: lg("CarPlay: the iPhone closes the channel"); break;
    case 4:
        pthread_mutex_lock(&cp_mx);
        cp_asking = 0;
        if (cp_chan == chan) { cp_open = 0; cp_tx_busy = 0; }
        pthread_mutex_unlock(&cp_mx);
        lg("CarPlay: channel closed");
        break;
    case 5: case 6: cp_data(chan, p); break;
    default: lg("CarPlay: event %d", p[0]);
    }
}

static int cp_port(void)
{
    int port = 0;
    FILE *f = fopen(CP_READY, "r");
    if (!f) return 0;
    if (fscanf(f, "%d", &port) != 1 || port < 1 || port > 65535) port = 0;
    fclose(f);
    return port;
}

static int cp_connect(int port)
{
    struct sockaddr_in a;
    int s = socket(AF_INET, SOCK_STREAM, 0);
    if (s < 0) return -1;
    fcntl(s, F_SETFD, FD_CLOEXEC);
    memset(&a, 0, sizeof a);
    a.sin_family = AF_INET; a.sin_port = htons((uint16_t)port); a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    if (connect(s, (struct sockaddr *)&a, sizeof a) != 0) { close(s); return -1; }
    fcntl(s, F_SETFL, O_NONBLOCK);
    return s;
}

/* One round of the exchange between the channel and the helper, at most 20 ms. */
static void cp_round(int *sock, unsigned *gen)
{
    static long knock;                      /* when to knock again at a helper that was not there yet, 0: no need */
    uint8_t b[2048];
    void *chan = cp_chan;
    struct timeval tv = { 0, 20000 };
    unsigned n, i, lost;
    fd_set r;
    ssize_t k;
    if (*sock >= 0 && (!cp_open || *gen != cp_gen)) { close(*sock); *sock = -1; }
    if (cp_open && *gen != cp_gen) {
        *gen = cp_gen;
        *sock = cp_connect(cp_port());
        knock = *sock < 0 ? secs() + 1 : 0;
        lg("CarPlay: helper %s", *sock >= 0 ? "connected" : "not there yet, asked again every second");
    }
    if (*sock < 0 && cp_open && knock && secs() >= knock) {     /* a channel opened while CarPlay was still starting; its bytes wait in the ring */
        *sock = cp_connect(cp_port());
        knock = *sock < 0 ? secs() + 1 : 0;
        if (*sock >= 0) lg("CarPlay: helper connected, %ld s after the channel opened", secs() - cp_since);
    }
    if (*sock < 0) { select(0, NULL, NULL, NULL, &tv); return; }
    pthread_mutex_lock(&cp_mx);
    n = cp_head - cp_tail; if (n > sizeof b) n = sizeof b;
    for (i = 0; i < n; i++) b[i] = cp_ring[(cp_tail + i) % CP_RING];
    lost = cp_lost; cp_lost = 0;
    pthread_mutex_unlock(&cp_mx);
    if (lost) lg("CarPlay: %u bytes from the iPhone lost, the helper is too slow", lost);
    if (n) {
        k = send(*sock, b, n, 0);
        if (k > 0) { pthread_mutex_lock(&cp_mx); if (*gen == cp_gen) cp_tail += (unsigned)k; pthread_mutex_unlock(&cp_mx); }
        else if (k < 0 && errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR) { close(*sock); *sock = -1; return; }
    }
    if (cp_tx_busy) { select(0, NULL, NULL, NULL, &tv); return; }
    FD_ZERO(&r); FD_SET(*sock, &r);
    if (select(*sock + 1, &r, NULL, NULL, &tv) <= 0) return;
    {
        int fs = RF_FRAMESIZE(chan), rc;
        uint8_t *pkt = (uint8_t *)cp_pkt_mem;
        if (fs < 1) return;
        if (fs > (int)sizeof cp_tx) fs = sizeof cp_tx;
        k = recv(*sock, cp_tx, (size_t)fs, 0);
        if (k == 0) { lg("CarPlay: the helper has finished with this iPhone"); close(*sock); *sock = -1; return; }
        if (k < 0) return;
        memset(cp_pkt_mem, 0, sizeof cp_pkt_mem);
        *(uint8_t **)(pkt + 8) = cp_tx;
        *(uint16_t *)(pkt + 0xc) = (uint16_t)k;
        *(uint16_t *)(pkt + 0xe) = 1;
        cp_tx_busy = 1;
        rc = RF_SEND(chan, pkt);
        if (rc != 0 && rc != 2) { lg("CarPlay: send status %d", rc); cp_tx_busy = 0; }
    }
}

/* The car's own Bluetooth address, which the iPhone wants to hear from us. Never logged. */
static int cp_store_address(const volatile uint8_t *a)
{
    char t[20];
    int fd, ok;
    if (!address_known(a)) return 0;
    snprintf(t, sizeof t, "%02X:%02X:%02X:%02X:%02X:%02X\n", a[5], a[4], a[3], a[2], a[1], a[0]);
    unlink(CP_BT);
    fd = open(CP_BT, O_WRONLY | O_CREAT | O_EXCL, 0600);
    if (fd < 0) return 0;
    ok = write(fd, t, strlen(t)) == (ssize_t)strlen(t);
    close(fd);
    return ok;
}

/* Every 2 s: whose turn is it? A phone that has waited gets it when the other has left. */
static long next_turn;
static int cp_up;                           /* the iPhone's picture connection was there at the last look */
static void turns(void)
{
    char t[24];
    int aa;
    if (secs() < next_turn) return;
    next_turn = secs() + 2;
    if (cp_session() != cp_up) {
        cp_up = !cp_up;
        if (cp_up) lg("CarPlay: the iPhone is connected over Wi-Fi, %ld s after its channel opened", cp_since ? secs() - cp_since : 0);
        else lg("CarPlay: the iPhone's Wi-Fi connection has ended");
    }
    aa = aa_busy();
    if (aa_was && !aa && cp_open) { claim(&cp_claim); lg("CarPlay: Android Auto's phone has left, the iPhone's turn"); }
    aa_was = aa;
    hold(aa || access(CABLE_IPHONE, F_OK) == 0);
    if (!aa && cp_busy()) { snprintf(t, sizeof t, "%10ld\n", secs() - 1); put_time(CP_ACTIVE, t); }
    else if (aa_waits && !aa) { lg("CarPlay's phone has left, the Android phone's turn"); aa_offer(chan_mem); }
}

static void *cp_thread(void *arg)
{
    uint8_t *chan = (uint8_t *)cp_chan_mem;
    unsigned gen = 0;
    const volatile uint8_t *own;
    int i, rc = -1, sock = -1;
    (void)arg;
    own = own_address();
    if (!own) { lg("CarPlay: not prepared for this btstack"); return NULL; }
    if (wait_for_stack(own) < 0) { lg("CarPlay: giving up, the Bluetooth chip has no address"); return NULL; }
    call_init();
    while (!cp_port()) { if (bc) call_look(); sleep(2); }
    for (i = 0; i < 30 && !cp_store_address(own); i++) sleep(2);
    if (i == 30) { lg("CarPlay: the car's Bluetooth address is not known, giving up"); return NULL; }
    *(void (**)(void *, uint8_t *))(chan + 8) = cp_callback;
    *(uint16_t *)(chan + 0xc) = 0x13ab;
    for (i = 0; i < 36 && (rc = RF_REGISTER(chan, cp_svc_mem, 4)) != 0; i++) sleep(5);
    if (rc != 0) { lg("CarPlay: RFCOMM server not registered (status %d), giving up", rc); return NULL; }
    cp1_proto[sizeof cp1_proto - 1] = ((uint8_t *)cp_svc_mem)[0];
    ((uint8_t *)cp_rec1)[8] = sizeof cp1_attrs / sizeof cp1_attrs[0];
    cp_rec1[3] = (uint32_t)(uintptr_t)cp1_attrs;
    ((uint8_t *)cp_rec2)[8] = sizeof cp2_attrs / sizeof cp2_attrs[0];
    cp_rec2[3] = (uint32_t)(uintptr_t)cp2_attrs;
    for (i = 0, rc = -1; i < 36 && (rc = SDP_ADD(cp_rec1)) != 0; i++) sleep(5);
    if (rc != 0) { lg("CarPlay: iAP2 record not added (status %d), giving up", rc); return NULL; }
    for (i = 0, rc = -1; i < 36 && (rc = SDP_ADD(cp_rec2)) != 0; i++) sleep(5);
    lg("CarPlay: services offered on channel %d (second record status %d)", cp1_proto[sizeof cp1_proto - 1], rc);
    for (;;) { cp_round(&sock, &gen); turns(); call_tick(); }
    return NULL;
}
