/* One entry per factory btstack: where its functions are. An entry is used only
 * when the program's entry point and the first four instruction words of every
 * function match (builds can share an entry point), so a wrong entry does nothing instead of something bad.
 * How to find the addresses: PORTING.md. */
enum { F_SDP_ADD, F_RF_REGISTER, F_RF_ACCEPT, F_RF_SEND, F_RF_CREDIT, F_RF_FRAMESIZE, F_COUNT };
struct btstack {
    const char *name;
    uint32_t entry;                                 /* ELF entry point */
    struct { uint32_t addr, w[4]; } fn[F_COUNT];
    uint32_t own;                                   /* where in btstack's exported record "bt" the car's own address is,
                                                     * 6 bytes, lowest first; 0 = not known: no CarPlay */
};
static const struct btstack btstacks[] = {
    { "MU1367 1846503 (MHI2_ER_VWG13_P4521)", 0x117be8, {
        [F_SDP_ADD]      = { 0x20725c, { 0xe92d41f0, 0xe59f40fc, 0xe2505000, 0xe08f4004 } },
        [F_RF_REGISTER]  = { 0x277a30, { 0xe92d4070, 0xe2504000, 0xe1a05001, 0xe1a06002 } },
        [F_RF_ACCEPT]    = { 0x277354, { 0xe92d4070, 0xe1a05001, 0xe1a04000, 0xebfe2cb0 } },
        [F_RF_SEND]      = { 0x277210, { 0xe92d41f0, 0xe1a07001, 0xe1a05000, 0xebfe2d01 } },
        [F_RF_CREDIT]    = { 0x277174, { 0xe92d4070, 0xe1a06001, 0xe1a05000, 0xebfe2d28 } },
        [F_RF_FRAMESIZE] = { 0x27708c, { 0xe92d4070, 0xe1a05000, 0xebfe2d63, 0xe59f40cc } } }, 0x1b4c },
    /* Delphi (MHS2_), from the place: line of wlaa_unit over its factory firmware, 2026-12-29. No car has run it. */
    { "MU0235 1846948 (MHS2_ER_AU_P2035)", 0x117bf0, {
        [F_SDP_ADD]       = { 0x20735c, { 0xe92d41f0, 0xe59f40fc, 0xe2505000, 0xe08f4004 } },
        [F_RF_REGISTER]   = { 0x277b30, { 0xe92d4070, 0xe2504000, 0xe1a05001, 0xe1a06002 } },
        [F_RF_ACCEPT]     = { 0x277454, { 0xe92d4070, 0xe1a05001, 0xe1a04000, 0xebfe2cb0 } },
        [F_RF_SEND]       = { 0x277310, { 0xe92d41f0, 0xe1a07001, 0xe1a05000, 0xebfe2d01 } },
        [F_RF_CREDIT]     = { 0x277274, { 0xe92d4070, 0xe1a06001, 0xe1a05000, 0xebfe2d28 } },
        [F_RF_FRAMESIZE]  = { 0x27718c, { 0xe92d4070, 0xe1a05000, 0xebfe2d63, 0xe59f40cc } } }, 0x1b4c },
#include "btstacks_auto.h"
};
