/* Host test for aabt_probe.c: the frame bytes, the SDP attributes and the
 * RFCOMM callback sequence, with fake stack functions.
 *   cc -DAABT_HOST_TEST -o /tmp/t aabt_host_test.c -lpthread && /tmp/t
 * On a 64-bit host the packet's data pointer (+8) and length (+0xc) overlap,
 * so the fake send reads the bytes from tx; on the unit's 32-bit ARM they do not. */
#define AABT_HOST_TEST 1
#define READY_STEP 0
#define WLAA_DIR "/tmp/aabt_test"
#define CP_SESSION WLAA_DIR "/hmi_session"
#define CABLE_IPHONE WLAA_DIR "/ipod0"
static int fake_hotspot = 1;
#define AP_CFG "/tmp/aabt_test_uaputl.cfg"
#define AP_KEY "/tmp/aabt_test_password"
#include <stdint.h>
static int fake_send_calls, fake_credit_calls, fake_accept_calls;
static uint8_t last_sent[256];
static int last_sent_len;
static int fake_framesize(void *c) { (void)c; return 127; }
static int fake_accept(void *c, int a) { (void)c; fake_accept_calls += a; return 0; }
static int fake_send(void *c, void *pkt);
static int fake_credit(void *c, int n) { (void)c; fake_credit_calls += n; return 0; }
#define SDP_ADD(r) 0
#define RF_REGISTER(a, b, c) 0
#define RF_ACCEPT fake_accept
#define RF_SEND fake_send
#define RF_CREDIT fake_credit
#define RF_FRAMESIZE fake_framesize
/* wcp_call.h: btstack's half of the iPhone's channel. 32-bit places hold our pointers' lower half; all of it lies in one 4 GB piece. */
static int q_rc = 2, p_rc, o_rc = 2, q_calls, o_calls, o_ch, c_calls;
static void *o_chan;
static int fake_query(void *t) { (void)t; q_calls++; return q_rc; }
static int fake_parse(void *t);
static int fake_open(void *rm, int ch, void *c) { (void)rm; o_calls++; o_ch = ch; o_chan = c; return o_rc; }
#define CALL_QUERY(t) fake_query(t)
#define CALL_PARSE(t) fake_parse(t)
#define CALL_OPEN(rm, n, c) fake_open(rm, n, c)
#define CALL_CLOSE(c) (c_calls++, 2)
#define P32(v) ((void *)(((uintptr_t)fake_tab & ~(uintptr_t)0xffffffffu) | (v)))
#define CALL_TRYING WLAA_DIR "/calling"
#define CALL_OFF WLAA_DIR "/call_off"
#define CALL_AGAIN WLAA_DIR "/bt-reopen"
#define CALL_LISTENS WLAA_DIR "/receiver-ready"
static uint8_t fake_tab[4 * 0x234 + 8] __attribute__((aligned(8)));
#include "aabt_probe.c"
#include <assert.h>
static int fake_send(void *c, void *pkt)
{
    (void)c;
    last_sent_len = *(uint16_t *)((uint8_t *)pkt + 0xc);
    memcpy(last_sent, tx, last_sent_len);
    fake_send_calls++;
    return 2;                                   /* pending, as the stack answers */
}
static uint8_t phone_channel[4];
static int fake_parse(void *t) { U32(t, 0x3c) = 1; U16(t, 0x40) = 1; U32(t, 0x44) = A32(phone_channel); return p_rc; }

/* The car opens the iPhone's channel (wcp_call.h). */
static void test_call(void)
{
    static const struct btcall known;
    uint8_t ev[64] = { 0 }, *e1 = fake_tab + 0x234, *e3 = fake_tab + 3 * 0x234;
    int n;
    FILE *f;
#define TICK (call_tick_at = 0, call_tick())
#define LATER(i) (link_[i].since -= 60, link_[i].next = 0)
#define ANSWERS(t) (ev[0] = (t), U32(ev, 8) = A32(call_tok), call_answer(ev))
#define OURS(t) (ev[0] = (t), call_event(call_chan, ev))
#define THEIRS(t) (ev[0] = (t), U32(ev, 0xc) = 0, cp_callback(cp_chan_mem, ev))
#define TOLD(w) (f = fopen(CALL_STATUS, "r"), n = 0, memset(said, 0, sizeof said), f ? (n = (int)fread(said, 1, sizeof said - 1, f), fclose(f)) : 0, strstr(said, w) != NULL)
#define UP(e) ((e)[TAB_STATE] = 3)
#define DOWN(e) ((e)[TAB_STATE] = 0, TICK)
    char said[300];
    aa_claim = cp_claim = cp_seen = 0; cp_open = 0; unlink(PHONE_AA); unlink(CP_SESSION); unlink(CALL_TRYING);
    put_file(CP_READY, "57342\n");
    memcpy(e1 + TAB_ADDR, "\1\2\3\4\5\6", 6); memcpy(e3 + TAB_ADDR, "\7\2\3\4\5\6", 6); phone_channel[0] = 7;
    UP(e1); call_tick(); assert(!q_calls);                          /* unknown btstack: never */
    bc = &known; call_tab = fake_tab;
    TICK; assert(!q_calls && link_[1].st == 3);                     /* its own turn first */
    unlink(CALL_LISTENS); LATER(1); TICK; TICK; assert(!q_calls && !link_[1].tries && TOLD("still starting"));    /* K3342: "runs" came seconds before it listened */
    put_file(CALL_LISTENS, ""); TICK; assert(q_calls == 1 && call_state == ST_ASKED && call_crashes() == 1);
    assert(*(uint8_t *)((uint8_t *)call_tok + 0xc) == 6 && U32(call_tok, 8) == A32(e1) && U16(call_tok, 0x14) == 26 && U32(call_tok, 0x10) == A32(call_ask));
    TICK; assert(q_calls == 1 && !o_calls);
    ANSWERS(0x46); assert(call_state == ST_ANSWER && call_ch == 7);
    TICK; assert(o_calls == 1 && o_ch == 7 && o_chan == (void *)call_chan && U16(call_chan, 0xc) == 0x13ab && call_state == ST_OPENING);
    OURS(2); assert(cp_open && cp_chan == (void *)call_chan && cp_claim);
    TICK; assert(access(CALL_TRYING, F_OK) != 0 && TOLD("channel is open"));
    U16(ev, 8) = 3; *(const uint8_t **)(ev + 0xc) = (const uint8_t *)"abc"; OURS(5); assert(cp_head == 3);        /* its bytes are for the helper */
    *(const uint8_t **)(ev + 0xc) = (const uint8_t *)"abc"; ev[0] = 5; cp_callback(cp_chan_mem, ev); assert(cp_head == 3);   /* not those of another channel */
    n = fake_accept_calls; THEIRS(1); assert(fake_accept_calls == n && !cp_asking);      /* one channel is enough */
    THEIRS(4); assert(cp_open);
    OURS(4); assert(!cp_open && cp_chan == (void *)cp_chan_mem && call_state == ST_IDLE);
    LATER(1); TICK; assert(q_calls == 1);                           /* once for each connection */
    put_file(CALL_AGAIN, "v=1\n"); TICK; assert(q_calls == 2 && link_[1].again == 1 && access(CALL_AGAIN, F_OK) != 0);   /* its session ended: once more */
    ANSWERS(0x46); TICK; OURS(2); TICK; put_file(CALL_AGAIN, "v=1\n"); TICK; OURS(4); TICK; assert(q_calls == 2);         /* asked while it was open: no */
    put_file(CALL_AGAIN, "v=1\n"); TICK; assert(q_calls == 2); call_again_at -= 61;                                     /* too soon */
    put_file(CALL_AGAIN, "v=1\n"); TICK; assert(q_calls == 3); ANSWERS(0x46); TICK; OURS(2); TICK; OURS(4); call_again_at -= 61;
    put_file(CALL_AGAIN, "v=1\n"); TICK; assert(q_calls == 3); call_again_at = 0;                                       /* twice for each connection */
    q_calls = o_calls = 1;
    DOWN(e1); UP(e1); TICK; LATER(1);
    put_file(CALL_OFF, ""); TICK; assert(q_calls == 1 && TOLD("switched off")); unlink(CALL_OFF);
    put_file(CP_READY, "0\n"); TICK; assert(q_calls == 1 && TOLD("stopped")); put_file(CP_READY, "57342\n");
    put_file(CABLE_IPHONE, ""); TICK; assert(q_calls == 1 && TOLD("cable")); unlink(CABLE_IPHONE);
    cp_claim = 0; aa_claim = secs(); TICK; assert(q_calls == 1 && TOLD("Android Auto")); aa_claim = 0;
    e3[TAB_STATE] = 1; TICK; assert(q_calls == 1 && TOLD("connecting")); e3[TAB_STATE] = 0;
    call_off_for_good = 1; TICK; assert(q_calls == 1 && TOLD("twice")); call_off_for_good = 0;
    TICK; assert(q_calls == 2);                                     /* the phone is faster, before the answer: it wins */
    THEIRS(1); assert(cp_asking); TICK; assert(call_state == ST_LATE && TOLD("its own channel first"));
    THEIRS(2); assert(cp_open && cp_chan == (void *)cp_chan_mem); ANSWERS(0x46); assert(call_state == ST_IDLE); TICK; assert(o_calls == 1);
    THEIRS(4); DOWN(e1); UP(e1); TICK; LATER(1); TICK; assert(q_calls == 3); ANSWERS(0x46); TICK; assert(o_calls == 2);
    THEIRS(1); TICK; OURS(2); assert(!cp_open && call_close); TICK; assert(c_calls == 1);    /* and while ours was opening */
    THEIRS(2); OURS(4); assert(cp_open && cp_chan == (void *)cp_chan_mem && call_state == ST_IDLE); THEIRS(4);
    DOWN(e1); UP(e1); TICK; LATER(1); TICK; p_rc = 1; U16(ev, 4) = 0;   /* an Android phone: asked twice, never opened */
    phone_channel[0] = 0; ANSWERS(0x46); TICK; assert(o_calls == 2 && TOLD("no iAP2 service") && link_[1].next >= secs() + 29);
    LATER(1); TICK; ANSWERS(0x46); TICK; n = q_calls; LATER(1); TICK; assert(q_calls == n && link_[1].done);
    UP(e3); TICK; LATER(3); p_rc = 0; phone_channel[0] = 40; TICK; assert(q_calls == n + 1 && call_who == 3);   /* the other phone has its turn */
    ANSWERS(0x46); TICK; assert(o_calls == 2 && TOLD("no usable answer")); phone_channel[0] = 9;                 /* no such channel: none is guessed */
    LATER(3); TICK; ANSWERS(0x46); o_rc = 0x13; TICK; assert(o_calls == 3 && call_state == ST_IDLE && TOLD("could not be opened")); o_rc = 2;
    LATER(3); TICK; call_began -= CALL_WAIT; TICK; assert(call_state == ST_LATE && TOLD("no answer in time"));
    LATER(3); TICK; n = q_calls; assert(link_[3].tries == 3); ANSWERS(0x47); TICK; assert(call_state == ST_IDLE && q_calls == n);   /* three tries */
    DOWN(e3); UP(e3); TICK; U32(ev, 0xc) = A32(e3); call_not(ev); LATER(3); TICK; assert(q_calls == n);           /* Android Auto's phone is left alone */
    DOWN(e3); UP(e3); TICK; ev[0] = 2; U32(ev, 0xc) = A32(e3); cp_callback(cp_chan_mem, ev); THEIRS(4); LATER(3); TICK; assert(q_calls == n);   /* the phone did it itself */
    DOWN(e3); UP(e3); TICK; LATER(3); TICK; ANSWERS(0x46); TICK; assert(call_state == ST_OPENING);
    call_began -= CALL_WAIT; TICK; assert(call_state == ST_CLOSING); LATER(3); n = q_calls; TICK; assert(q_calls == n); OURS(4); LATER(3); TICK; assert(q_calls == n + 1);
    DOWN(e3); ANSWERS(0x46); TICK; assert(TOLD("link has gone"));
    UP(e3); TICK; LATER(3); q_rc = 1; TICK; assert(call_state == ST_DEAD && TOLD("until the next start")); LATER(3); n = q_calls; TICK; assert(q_calls == n); q_rc = 2;
    call_state = ST_IDLE; assert(call_crashes() == 0 && call_mark() && call_crashes() == 1 && call_mark() && call_crashes() == 2);
    unlink(CALL_TRYING); unlink(CP_READY); unlink(CALL_LISTENS); bc = NULL; aa_claim = cp_claim = cp_seen = 0; cp_open = 0; hold(0);
}

static int accept_none(int s) { fcntl(s, F_SETFL, O_NONBLOCK); return accept(s, NULL, NULL) < 0; }

/* A channel opens before the helper listens: it is asked again every second, and gets what the iPhone has said meanwhile. */
static void test_late_helper(void)
{
    struct sockaddr_in a = { 0 };
    socklen_t l = sizeof a;
    unsigned gen = cp_gen;
    int i, s = socket(AF_INET, SOCK_STREAM, 0), sock = -1, c;
    char b[8] = "", port[16];
    a.sin_family = AF_INET; a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    assert(s >= 0 && bind(s, (struct sockaddr *)&a, sizeof a) == 0 && getsockname(s, (struct sockaddr *)&a, &l) == 0);    /* taken, nobody listens */
    snprintf(port, sizeof port, "%d\n", ntohs(a.sin_port)); put_file(CP_READY, port);
    cp_start(cp_chan_mem); cp_since = secs(); memcpy(cp_ring, "abc", 3); cp_head = 3;
    for (i = 0; i < 5; i++) cp_round(&sock, &gen);
    assert(sock < 0 && gen == cp_gen && cp_tail == 0);
    assert(listen(s, 1) == 0);
    for (i = 0; i < 150 && sock < 0; i++) cp_round(&sock, &gen);
    assert(sock >= 0 && (c = accept(s, NULL, NULL)) >= 0 && recv(c, b, 3, MSG_WAITALL) == 3 && memcmp(b, "abc", 3) == 0);
    close(c); for (i = 0; i < 80; i++) cp_round(&sock, &gen);
    assert(sock < 0 && accept_none(s));                             /* the helper has finished: that is no reason to knock */
    cp_open = 0; cp_round(&sock, &gen); close(s); unlink(CP_READY);
}

int main(void)
{
    static const uint8_t want[] = { 0x00, 0x11, 0x00, 0x01, 0x0a, 0x0c, '1','0','.','1','7','3','.','1','8','9','.','1',
                                    0x10, 0xcd, 0x3a };
    uint8_t f[64], ev[32] = {0}, data[] = { 0x00, 0x00, 0x00, 0x02 };
    size_t i;
    int n;
    char log[8192];
    FILE *c;
    assert(system("rm -rf " WLAA_DIR " && mkdir -p " WLAA_DIR) == 0);
    assert(!read_ready());
    ev[0] = 2; rf_callback(chan_mem, ev); assert(fake_send_calls == 0);   /* USB half not running: silent */
    put_file(READY, "garbage\n"); assert(!read_ready());
    put_file(READY, "10.173.189.1 7501\n"); assert(read_ready() && tcp_port == 7501);
    n = build_start_request(f);
    (void)setup_thread; (void)cp_thread;
    {
        static const uint8_t none[6], ff[6] = { 255, 255, 255, 255, 255, 255 }, car[6] = { 1, 2, 3, 4, 5, 6 };
        assert(wait_for_stack(car) == 2 && wait_for_stack(none) == -1 && wait_for_stack(ff) == -1 && wait_for_stack(NULL) == 30);
    }
    test_late_helper();
    test_call();
    fake_accept_calls = fake_credit_calls = 0;
    remove("/tmp/aabt.log");
    assert(n == (int)sizeof want && memcmp(f, want, n) == 0);
    assert(attrs[0].id == 1);                   /* the stack's record check wants 0x0001 first */
    for (i = 1; i < sizeof attrs / sizeof attrs[0]; i++) assert(attrs[i].id > attrs[i - 1].id);
    assert(a_class[1] + 2 == (int)sizeof a_class && a_proto[1] + 2 == (int)sizeof a_proto);
    assert(a_name[1] + 2 == (int)sizeof a_name);
    ev[0] = 1; rf_callback(chan_mem, ev); assert(fake_accept_calls == 1);
    ev[0] = 2; rf_callback(chan_mem, ev);
    assert(fake_send_calls == 1 && last_sent_len == n && memcmp(last_sent, want, n) == 0 && tx_busy);
    ev[0] = 6; rf_callback(chan_mem, ev); assert(!tx_busy);
    ev[0] = 5; *(uint16_t *)(ev + 8) = 4; *(uint8_t **)(ev + 0xc) = data;
    rf_callback(chan_mem, ev); assert(fake_credit_calls == 1);
    assert(fake_send_calls == 1);               /* no hotspot file: nothing sent */
    c = fopen(AP_CFG, "w");
    fputs("ap_config={\n SSID=\"Te=st AP\"\n BroadcastSSID=1\n AP_MAC=02:00:00:00:00:01\n PSK=s3cret pass\n}\n", c);
    fclose(c);
    rf_callback(chan_mem, ev);
    {
        static const uint8_t info[] = "\0\x30\0\3\x0a\x08Te=st AP\x12\x0bs3cret pass\x1a\x11" "02:00:00:00:00:01\x20\x08\x28\x01";
        assert(fake_send_calls == 2 && last_sent_len == (int)sizeof info - 1 && last_sent[1] == last_sent_len - 4);
        assert(memcmp(last_sent + 4, info + 4, last_sent_len - 4) == 0 && last_sent[3] == 3);
    }
    /* the unit has only the 64-digit key: nothing goes out until the password is there */
    c = fopen(AP_CFG, "w");
    fputs(" SSID=\"Te=st AP\"\n AP_MAC=02:00:00:00:00:01\n PSK=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef\n", c);
    fclose(c);
    remove(AP_KEY);
    tx_busy = 0;
    rf_callback(chan_mem, ev); assert(fake_send_calls == 2 && !ap.key[0]);
    c = fopen(AP_KEY, "w"); fputs("s3cret pass\n", c); fclose(c);
    rf_callback(chan_mem, ev); assert(fake_send_calls == 3 && strcmp(ap.key, "s3cret pass") == 0);
    remove(AP_KEY);
    /* what the phone reports becomes a line for the green menu, and the USB half gets its time stamp */
    {
        uint8_t good[] = { 0, 2, 0, 6, 8, 0 }, bad[] = { 0, 11, 0, 6, 8, 0xf5, 255, 255, 255, 255, 255, 255, 255, 255, 1 };
        char st[200];
#define SAYS(w) (c = fopen(STATUS, "r"), st[fread(st, 1, sizeof st - 1, c)] = 0, fclose(c), strstr(st, w) != NULL)
        c = fopen(SESSION, "r"); assert(c && fscanf(c, "%d", &n) == 1 && n == (int)told_at.tv_sec); fclose(c);
        *(uint16_t *)(ev + 8) = sizeof good; *(uint8_t **)(ev + 0xc) = good; rf_callback(chan_mem, ev); assert(SAYS("joined"));
        *(uint16_t *)(ev + 8) = sizeof bad; *(uint8_t **)(ev + 0xc) = bad; rf_callback(chan_mem, ev); assert(SAYS("REFUSED"));
        told_at.tv_sec -= 36; rf_callback(chan_mem, ev); assert(SAYS("SWITCH ON THE HOTSPOT"));
        {   /* a running session gets no second offer; an old mark does not count */
            char at[32]; struct timespec t; int before;
            clock_gettime(CLOCK_MONOTONIC, &t);
            tx_busy = 0; ev[0] = 2; before = fake_send_calls;
            snprintf(at, sizeof at, "%ld\n", (long)t.tv_sec); put_file(ACTIVE, at);
            rf_callback(chan_mem, ev); assert(fake_send_calls == before);
            snprintf(at, sizeof at, "%ld\n", (long)t.tv_sec - 20); put_file(ACTIVE, at);
            rf_callback(chan_mem, ev); assert(fake_send_calls == before + 1);
            unlink(ACTIVE);
        }
        {   /* the first phone wins (first_phone.h) */
            uint8_t cv[64] = { 0 }; int before;
#define HELD (access(CP_HOLD, F_OK) == 0)
#define NEXT (next_turn = 0, turns())
            aa_claim = cp_claim = cp_seen = 0; ev[0] = 2; tx_busy = 0;
            put_file(CP_READY, "57342\n");
            rf_callback(chan_mem, ev); assert(aa_claim && HELD);                 /* an Android phone gets the offer: CarPlay is told at once */
            cv[0] = 2; cp_callback(cp_chan_mem, cv); assert(!cp_claim && cp_open);   /* the iPhone is heard, but has no claim */
            n = (int)aa_claim; aa_claim = n - 20; tx_busy = 0; rf_callback(chan_mem, ev); assert(aa_claim == n - 20);  /* asking again: no longer turn */
            aa_claim = secs() - CLAIM_S - 1; NEXT; assert(!HELD && cp_claim);    /* it never came: the waiting iPhone's turn */
            c = fopen(CP_ACTIVE, "r"); assert(c && fscanf(c, "%d", &n) == 1 && n <= secs() && n >= secs() - 3); fclose(c);
            before = fake_send_calls; tx_busy = 0; rf_callback(chan_mem, ev); assert(fake_send_calls == before && aa_waits);
            cp_claim = 0; put_file(CP_SESSION, "v=1\nid=1\nstate=up\n"); NEXT; assert(fake_send_calls == before && cp_seen);   /* CarPlay runs */
            put_file(CP_SESSION, "v=1\nhotspot=want\n"); cp_seen = secs() - 10; NEXT; assert(fake_send_calls == before);   /* gone for a moment */
            cp_seen = secs() - KEEP_S - 1; NEXT; assert(fake_send_calls == before + 1 && !aa_waits && HELD);   /* left: the Android phone's turn */
            {   char at[24]; aa_claim = 0; snprintf(at, sizeof at, "%ld\n", secs() - 11); put_file(PHONE_AA, at); NEXT; assert(HELD);   /* off the hotspot for 10 s */
                put_file(OFF_AA, ""); NEXT; assert(!HELD); unlink(OFF_AA);                                     /* Stop */
                snprintf(at, sizeof at, "%ld\n", secs() - 60); put_file(PHONE_AA, at); NEXT; assert(!HELD); }
            put_file(CABLE_IPHONE, ""); NEXT; assert(HELD); unlink(CABLE_IPHONE);
            cp_claim = secs(); put_file(CP_READY, "0\n"); tx_busy = 0; before = fake_send_calls;    /* CarPlay stopped: it blocks nobody */
            rf_callback(chan_mem, ev); assert(fake_send_calls == before + 1);
            ev[0] = 4; aa_waits = 1; rf_callback(chan_mem, ev); assert(!aa_waits); cv[0] = 4; cp_callback(cp_chan_mem, cv);
            aa_claim = cp_claim = cp_seen = 0; unlink(CP_READY); NEXT; assert(!HELD);
        }
        {   /* a phone that has left and keeps its channel open is asked again (K4525, 2026-12-30) */
            char at[24]; int before, k;
            uint8_t yes[] = { 0, 2, 0, 7, 0x18, 0 };
#define HERE(ago) (snprintf(at, sizeof at, "%ld\n", secs() - (ago)), put_file(PHONE_AA, at))
#define SENT(k) (assert(fake_send_calls == before + (k)), tx_busy = 0)
#define EARLIER(s) (aa_offered -= (s), aa_claim -= (s))
            unlink(ACTIVE); unlink(PHONE_AA); aa_claim = cp_claim = cp_seen = 0; tx_busy = 0; aa_waits = 0; aa_asked = 0;
            ev[0] = 4; rf_callback(chan_mem, ev); before = fake_send_calls;
            aa_offered = secs() - 500; HERE(400); aa_again(); SENT(0);                       /* no channel: nothing to ask on */
            ev[0] = 2; rf_callback(chan_mem, ev); SENT(1); assert(aa_open);
            aa_again(); SENT(1);
            HERE(1); EARLIER(200); aa_again(); SENT(1);                                      /* it is here */
            HERE(10); aa_again(); SENT(1);                                                   /* gone for 10 s: most come back by themselves */
            HERE(17); aa_again(); SENT(2); assert(aa_tries == 1 && SAYS("asked again"));
            HERE(300); aa_again(); SENT(2); EARLIER(20); aa_again(); SENT(2);                /* time to join */
            EARLIER(CLAIM_S); aa_again(); SENT(3);
            tx_busy = 1; EARLIER(60); aa_again(); assert(fake_send_calls == before + 3); tx_busy = 0;   /* the last one has not gone out yet */
            put_file(CP_READY, "57342\n"); cp_seen = secs(); aa_again(); SENT(3); assert(aa_tries == 2);   /* an iPhone has the car: no try is used up */
            cp_seen = 0; unlink(CP_READY); unlink(CP_HOLD);
            aa_waits = 1; aa_again(); SENT(3); aa_waits = 0;                                  /* that offer is for turns() to make */
            unlink(READY); aa_again(); SENT(3); put_file(READY, "10.173.189.1 7501\n");        /* the USB half does not listen */
            for (k = 0; k < 6; k++) { EARLIER(60); aa_again(); tx_busy = 0; }
            SENT(1 + AGAIN_MAX); assert(SAYS("switch its Bluetooth off and on"));
            put_file(ASK, ""); aa_again(); SENT(2 + AGAIN_MAX); assert(access(ASK, F_OK) != 0 && aa_tries == 1);   /* Start pressed: at once */
            aa_again(); SENT(2 + AGAIN_MAX);
            EARLIER(60); put_file(OFF_AA, ""); aa_again(); SENT(2 + AGAIN_MAX);                /* Stop */
            put_file(ASK, ""); unlink(OFF_AA); aa_again(); SENT(3 + AGAIN_MAX);                /* Start after it */
            HERE(0); put_file(ASK, ""); EARLIER(60); aa_again(); SENT(3 + AGAIN_MAX); assert(!aa_tries && !aa_asked && access(ASK, F_OK) != 0);
            unlink(SESSION); *(uint16_t *)(ev + 8) = sizeof yes; *(uint8_t **)(ev + 0xc) = yes; ev[0] = 5; rf_callback(chan_mem, ev);
            assert(access(SESSION, F_OK) == 0);                                              /* accepted without asking for the hotspot: the USB half lets it in */
            unlink(SESSION); yes[5] = 1; rf_callback(chan_mem, ev); assert(access(SESSION, F_OK) != 0);
            ev[0] = 3; rf_callback(chan_mem, ev); HERE(60); EARLIER(60); aa_again(); SENT(3 + AGAIN_MAX);   /* it closes the channel: it comes back by itself */
            ev[0] = 4; rf_callback(chan_mem, ev); aa_tries = AGAIN_MAX;
            unlink(READY); ev[0] = 2; rf_callback(chan_mem, ev); SENT(3 + AGAIN_MAX); assert(!aa_tries);     /* it comes while we are stopped */
            aa_offered = 0; unlink(PHONE_AA); aa_again(); SENT(3 + AGAIN_MAX);
            put_file(READY, "10.173.189.1 7501\n"); aa_again(); SENT(4 + AGAIN_MAX);          /* and gets its offer once we listen */
            ev[0] = 4; rf_callback(chan_mem, ev); aa_claim = 0;
        }
        put_file(STATUS, "x"); fake_hotspot = -1; tx_busy = 0; ev[0] = 2; rf_callback(chan_mem, ev); assert(SAYS("switched on in the unit's Wi-Fi menu?"));
    }
    /* the name and the key never reach the log */
    c = fopen("/tmp/aabt.log", "r"); log[fread(log, 1, sizeof log - 1, c)] = 0; fclose(c);
    assert(strstr(log, "joined the car's hotspot"));
    assert(!strstr(log, "s3cret") && !strstr(log, "Te=st") && !strstr(log, "73 33 63"));
    remove(AP_CFG);
    ev[0] = 4; rf_callback(chan_mem, ev); assert(!tx_busy);
    puts("aabt host test: ok");
    return 0;
}
