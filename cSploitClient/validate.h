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

#ifndef VALIDATE_H
#define VALIDATE_H

#include <errno.h>
#include <jni.h>
#include <pthread.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include <csploit/control.h>
#include <csploit/message.h>

/*
 * Helpers for treating everything coming from the daemon (and, through
 * it, from the network/tools) as untrusted: check the minimum message
 * size before casting m->data to a protocol struct, and check that a
 * string is NUL-terminated inside the message before using it as a C
 * string.  The wire protocol itself is unchanged.
 */

/* longest string handed to NewStringUTF(); longer input is truncated */
#define MAX_JNI_STRING_LENGTH ((size_t)65535)

static inline int message_has_size(const message *m, size_t min_size) {
  return m && m->data && (size_t) m->head.size >= min_size;
}

/* is @p str inside @p m and NUL-terminated before the end of @p m ? */
static inline int message_string_ok(const message *m, const char *str) {
  const char *end;

  if(!message_has_size(m, 1) || !str)
    return 0;

  end = m->data + m->head.size;

  if(str < m->data || str >= end)
    return 0;

  return memchr(str, '\0', (size_t) (end - str)) != NULL;
}

/*
 * pthread_cond_wait() with a deadline, so a daemon that never answers
 * cannot hang the calling (Java) thread forever.  The caller must hold
 * control->mutex; it is still held on return.  Returns 0 when signalled,
 * ETIMEDOUT on timeout, or another pthread error code.
 */
static inline int control_wait_timeout(data_control *control, long seconds) {
  struct timespec deadline;

  if(clock_gettime(CLOCK_REALTIME, &deadline))
    return errno;

  deadline.tv_sec += seconds;

  return pthread_cond_timedwait(&(control->cond), &(control->mutex),
                                &deadline);
}

/*
 * NewStringUTF() aborts the process (ART check) on NULL or on bytes
 * that are not valid modified UTF-8, which is exactly what hostnames,
 * banners and captured credentials from the network can contain.
 * Copy @p str replacing every invalid byte / control character with
 * '?' and hand the sanitized copy to NewStringUTF().  Returns NULL
 * for NULL input or on allocation/JNI failure.
 */
static inline jstring new_string_utf_safe(JNIEnv *env, const char *str) {
  char *clean;
  jstring res;
  size_t i, len;
  unsigned char c, c1, c2;

  if(!env || !str)
    return NULL;

  len = strlen(str);
  if(len > MAX_JNI_STRING_LENGTH)
    len = MAX_JNI_STRING_LENGTH;

  clean = malloc(len + 1);
  if(!clean)
    return NULL;

  for(i = 0; i < len; ) {
    c = (unsigned char) str[i];

    if(c < 0x80) {
      /* printable ASCII plus tab/newline/carriage-return */
      if((c >= 0x20 && c != 0x7f) || c == '\t' || c == '\n' || c == '\r')
        clean[i] = (char) c;
      else
        clean[i] = '?';
      i++;
    } else if(c >= 0xc0 && c <= 0xdf && i + 1 < len &&
              ((c1 = (unsigned char) str[i + 1]) & 0xc0) == 0x80 &&
              !(c == 0xc0 && c1 != 0x80) && c != 0xc1) {
      /* 2-byte sequence (C0 80 is the modified-UTF-8 encoding of NUL) */
      clean[i] = (char) c;
      clean[i + 1] = (char) c1;
      i += 2;
    } else if(c >= 0xe0 && c <= 0xef && i + 2 < len &&
              ((c1 = (unsigned char) str[i + 1]) & 0xc0) == 0x80 &&
              ((c2 = (unsigned char) str[i + 2]) & 0xc0) == 0x80 &&
              !(c == 0xe0 && c1 < 0xa0)) {
      /* 3-byte sequence, rejecting overlong forms */
      clean[i] = (char) c;
      clean[i + 1] = (char) c1;
      clean[i + 2] = (char) c2;
      i += 3;
    } else {
      clean[i] = '?';
      i++;
    }
  }
  clean[len] = '\0';

  res = (*env)->NewStringUTF(env, clean);
  free(clean);

  return res;
}

#endif
