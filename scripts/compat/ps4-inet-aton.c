/* SPDX-License-Identifier: GPL-2.0-or-later */
/* Compatibility for the historical PacBrew musl archive. No network calls. */
#include <netinet/in.h>
#include <stdint.h>
#include <stdlib.h>
#include <errno.h>

__attribute__((weak, visibility("hidden")))
int __inet_aton(const char *s, struct in_addr *out)
{
    uint32_t parts[4] = {0};
    unsigned count = 0;
    int saved_errno = errno;
    if (!s || !out) return 0;
    for (;;) {
        char *end;
        unsigned long v;
        if (count == 4 || *s < '0' || *s > '9') goto invalid;
        errno = 0;
        v = strtoul(s, &end, 0);
        if (errno == ERANGE || v > UINT32_MAX || end == s) goto invalid;
        parts[count++] = (uint32_t)v;
        if (!*end) break;
        if (*end != '.') goto invalid;
        s = end + 1;
    }
    uint32_t address = 0;
    for (unsigned i = 0; i + 1 < count; ++i) {
        if (parts[i] > 255) goto invalid;
        address |= parts[i] << (24 - 8 * i);
    }
    unsigned bits = 8 * (5 - count);
    if (bits < 32 && parts[count - 1] >= (UINT32_C(1) << bits)) goto invalid;
    address |= parts[count - 1];
    unsigned char *bytes = (unsigned char *)&out->s_addr;
    for (unsigned i = 0; i < 4; ++i)
        bytes[i] = (unsigned char)(address >> (24 - i * 8));
    errno = saved_errno;
    return 1;
invalid:
    errno = saved_errno;
    return 0;
}
