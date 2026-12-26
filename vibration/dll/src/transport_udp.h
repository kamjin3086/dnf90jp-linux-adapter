#ifndef VIB_TRANSPORT_UDP_H
#define VIB_TRANSPORT_UDP_H

/* ============================================================
 * UDP transport constants for the Deck vibration collector DLL.
 * Must stay identical to vibration/protocol.py:
 *   UDP 127.0.0.1:47990, 16-byte little-endian datagram
 *   <4sBBHII> = magic "V1B\0", type, strength, count, tick, seq
 * ============================================================ */
#define VIB_UDP_PORT 47990
#define VIB_UDP_ADDR "127.0.0.1"
#define VIB_PACKET_MAGIC { 'V', '1', 'B', 0 }
#define VIB_PACKET_SIZE 16

/* Open a non-blocking UDP socket to 127.0.0.1:VIB_UDP_PORT.
 * Returns 1 on success, 0 on failure (events are dropped silently). */
int vib_udp_open(void);

/* Fire-and-forget send of one event. Never blocks, never fails the caller.
 * type/strength truncate to u8, count truncates to u16 (0 becomes 1),
 * tick and the globally incrementing sequence number are u32 little-endian. */
void vib_udp_send(unsigned type, unsigned strength, unsigned tick, unsigned count);

/* Close the socket (idempotent). */
void vib_udp_close(void);

#endif /* VIB_TRANSPORT_UDP_H */
