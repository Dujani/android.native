/* cSploit - a simple penetration testing suite
 * Copyright (C) 2014  Massimo Dragano aka tux_mind <tux_mind@csploit.org>
 *
 * cSploit is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * cSploit is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with cSploit.  If not, see <http://www.gnu.org/licenses/>.
 *
 */

#ifndef HANDLERS_PARSE_UTIL_H
#define HANDLERS_PARSE_UTIL_H

#include <arpa/inet.h>
#include <errno.h>
#include <limits.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

/*
 * Tool output is untrusted (it reflects network data): validate line
 * length and every numeric conversion instead of truncating into the
 * narrower protocol fields.  The wire protocol is unchanged.
 */

/* a protocol message body is at most UINT16_MAX bytes */
#define MAX_HANDLER_LINE_LENGTH ((size_t)65535)

static inline int handler_line_ok(const char *line) {
  size_t len;

  if(!line)
    return 0;

  len = strlen(line);
  return len > 0 && len <= MAX_HANDLER_LINE_LENGTH;
}

/* parse a decimal unsigned long, rejecting empty/overflow/trailing junk */
static inline int parse_ulong(const char *str, unsigned long *out) {
  char *end;
  unsigned long value;

  if(!str || !*str || !out)
    return -1;

  errno = 0;
  value = strtoul(str, &end, 10);

  if(errno == ERANGE || end == str || *end != '\0')
    return -1;

  *out = value;
  return 0;
}

static inline int parse_u16(const char *str, uint16_t *out) {
  unsigned long value;

  if(!out || parse_ulong(str, &value) || value > UINT16_MAX)
    return -1;

  *out = (uint16_t) value;
  return 0;
}

static inline int parse_u8(const char *str, uint8_t *out) {
  unsigned long value;

  if(!out || parse_ulong(str, &value) || value > UINT8_MAX)
    return -1;

  *out = (uint8_t) value;
  return 0;
}

/* inet_addr() cannot report errors (255.255.255.255 is both a valid
 * address and its error return); inet_pton() can */
static inline int parse_ipv4(const char *str, in_addr_t *out) {
  struct in_addr addr;

  if(!str || !out)
    return -1;

  if(inet_pton(AF_INET, str, &addr) != 1)
    return -1;

  *out = addr.s_addr;
  return 0;
}

#endif
