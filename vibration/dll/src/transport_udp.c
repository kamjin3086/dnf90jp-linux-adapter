/* ============================================================
 * DfoVibrationDeck UDP transport (forked from 90JP dfovib v3.0.2)
 * ------------------------------------------------------------
 * Replaces the Windows shared-memory ring (Local\DfoVibrationShm)
 * with a non-blocking UDP datagram to the Linux host daemon.
 * No libc: only ws2_32 winsock calls, no CRT allocations.
 * ============================================================ */
#define WIN32_LEAN_AND_MEAN
#include <winsock2.h>
#include <windows.h>
#include "transport_udp.h"

static SOCKET g_sock = INVALID_SOCKET;
static int    g_wsaStarted = 0;
static struct sockaddr_in g_dest;
static unsigned long g_seq = 0;

int vib_udp_open(void)
{
    WSADATA wsa;
    SOCKET s;
    u_long nonblocking = 1;

    if (g_sock != INVALID_SOCKET) return 1;

    if (WSAStartup(MAKEWORD(2, 2), &wsa) != 0) return 0;
    g_wsaStarted = 1;

    s = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (s == INVALID_SOCKET) {
        WSACleanup();
        g_wsaStarted = 0;
        return 0;
    }
    /* Never let a full/slow socket path stall the game thread. */
    (void)ioctlsocket(s, FIONBIO, &nonblocking);

    g_dest.sin_family = AF_INET;
    g_dest.sin_port = htons((unsigned short)VIB_UDP_PORT);
    g_dest.sin_addr.s_addr = htonl(INADDR_LOOPBACK);

    g_sock = s;
    g_seq = 0;
    return 1;
}

void vib_udp_send(unsigned type, unsigned strength, unsigned tick, unsigned count)
{
    static const unsigned char magic[4] = VIB_PACKET_MAGIC;
    unsigned char pkt[VIB_PACKET_SIZE];
    unsigned count16 = count & 0xFFFFu;
    int i;

    if (g_sock == INVALID_SOCKET) return;
    if (count16 == 0) count16 = 1;

    g_seq = (g_seq + 1u) & 0xFFFFFFFFu;

    for (i = 0; i < 4; i++) pkt[i] = magic[i];
    pkt[4] = (unsigned char)(type & 0xFFu);
    pkt[5] = (unsigned char)(strength & 0xFFu);
    pkt[6] = (unsigned char)(count16 & 0xFFu);
    pkt[7] = (unsigned char)((count16 >> 8) & 0xFFu);
    for (i = 0; i < 4; i++) pkt[8 + i] = (unsigned char)((tick >> (8 * i)) & 0xFFu);
    for (i = 0; i < 4; i++) pkt[12 + i] = (unsigned char)((g_seq >> (8 * i)) & 0xFFu);

    /* Fire-and-forget: send failures are dropped silently. */
    (void)sendto(g_sock, (const char *)pkt, VIB_PACKET_SIZE, 0,
                 (const struct sockaddr *)&g_dest, (int)sizeof(g_dest));
}

void vib_udp_close(void)
{
    if (g_sock != INVALID_SOCKET) {
        closesocket(g_sock);
        g_sock = INVALID_SOCKET;
    }
    if (g_wsaStarted) {
        WSACleanup();
        g_wsaStarted = 0;
    }
}
