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

#include <jni.h>
#include <errno.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>

#include <csploit/control_messages.h>
#include <csploit/list.h>
#include <csploit/control.h>
#include <csploit/message.h>
#include <csploit/sequence.h>

#include "controller.h"
#include "validate.h"
#include "log.h"
#include "connection.h"
#include "auth.h"

#include "handler.h"

struct handlers_list handlers;

/**
 * @brief load handlers from cSploitd
 * @returns true on success, false on error.
 * 
 * call it once a time for connection,
 * the code is not thread-safe because it's intended to run
 * one time after the connection has been established.
 */
jboolean jload_handlers(JNIEnv *env _U_, jclass clazz _U_) {
  message *m;
  int send_error;
  jboolean ret;
  
  send_error = -1;
  
  if(!authenticated()) {
    LOGE("%s: not authenticated", __func__);
    return JNI_FALSE;
  }
  
  m = create_message(get_sequence(&ctrl_seq, &ctrl_seq_lock),
                     sizeof(struct hndl_list_info), CTRL_ID);
  
  if(!m) {
    LOGE("%s: cannot create messages", __func__);
    return JNI_FALSE;
  }
  
  m->data[0] = HNDL_LIST;
  
  pthread_mutex_lock(&(handlers.control.mutex));
  handlers.control.active = 1;
  handlers.status = HANDLER_WAIT;
  pthread_mutex_unlock(&(handlers.control.mutex));
  
  pthread_mutex_lock(&write_lock);
  send_error = send_message(sockfd, m);
  pthread_mutex_unlock(&write_lock);
  
  free_message(m);
  
  if(send_error) {
    LOGE("%s: cannot send messages", __func__);
    pthread_mutex_lock(&(handlers.control.mutex));
    handlers.status = HANDLER_UNKOWN;
    pthread_mutex_unlock(&(handlers.control.mutex));
    return JNI_FALSE;
  }

  pthread_mutex_lock(&(handlers.control.mutex));
  while(handlers.status == HANDLER_WAIT && handlers.control.active) {
    /* do not hang the Java thread forever if the daemon never answers */
    if(control_wait_timeout(&(handlers.control), 15) == ETIMEDOUT) {
      LOGE("%s: timed out waiting for handlers list", __func__);
      handlers.status = HANDLER_UNKOWN;
      break;
    }
  }
  
  ret = ((handlers.status == HANDLER_OK && handlers.list.head) ? JNI_TRUE : JNI_FALSE);
  
  pthread_mutex_unlock(&(handlers.control.mutex));
  
  return ret;
}

/**
 * @brief remove an handler by it's id.
 * @param id of the handler to remove
 * 
 * take care of freeing it and removing any "by_name" reference.
 */
/*
 * Drop one reference to @p h, freeing it when the last one goes away.
 * Children keep a reference to their handler, so reloading the handlers
 * list can no longer free a handler that a running child still points
 * to.  Must be called with handlers.control.mutex held, or on a handler
 * that is no longer reachable from ::handlers.
 */
static void handler_put_locked(handler *h) {
  if(!h)
    return;

  if(--(h->refs) > 0)
    return;

  free(h->name);
  free(h);
}

void release_handler(handler *h) {
  if(!h)
    return;

  pthread_mutex_lock(&(handlers.control.mutex));
  handler_put_locked(h);
  pthread_mutex_unlock(&(handlers.control.mutex));
}

/* unlink @p h from ::handlers and drop the list's reference to it.
 * caller must hold handlers.control.mutex. */
static void unlink_handler_locked(handler *h) {
  handler **hh, **end;

  list_del(&(handlers.list), (node *) h);

  hh = (handler **) &(handlers.by_name);
  /* sizeof() is in bytes: divide, or this walks ~4x past by_name and
   * memsets over whatever follows it in the global struct */
  end = hh + sizeof(handlers.by_name) / sizeof(handler *);
  for(; hh < end; hh++) {
    if(*hh == h)
      *hh = NULL;
  }

  h->removed = 1;
  handler_put_locked(h);
}

void remove_handler_by_id(uint16_t id) {
  handler *h;

  for(h=(handler *) handlers.list.head;h && h->id != id;h=(handler *) h->next);

  if(!h) return;

  LOGD("%s: removing handler #%u", __func__, id);

  unlink_handler_locked(h);
}

handler *get_handler_by_name(const char *name) {
  handler *h;

  if(!name)
    return NULL;

  pthread_mutex_lock(&(handlers.control.mutex));

  for(h=(handler *) handlers.list.head;
      h && (!h->name || strcmp(h->name, name));
      h=(handler *) h->next);

  /* keep it alive after unlocking: caller must release_handler() it */
  if(h)
    h->refs++;

  pthread_mutex_unlock(&(handlers.control.mutex));

  return h;
}

/**
 * @brief load handlers from an ::HNDL_LIST ::message
 * @param m the received message
 * @returns 0 on success, -1 on error.
 */
int on_handler_list(message *m) {
  char *end, *name_end;
  int ret, was_waiting;
  size_t name_len, count;
  struct hndl_info *handler_info;
  handler *h;

  /* at least the HNDL_LIST code byte */
  if(!message_has_size(m, 1))
    return -1;

  ret = 0;
  count = 0;
  end = m->data + m->head.size;
  handler_info = (struct hndl_info *) (m->data + 1);

  pthread_mutex_lock(&(handlers.control.mutex));

  while(((char *) handler_info) < end) {

    /* a whole struct hndl_info must fit before dereferencing it */
    if((size_t) (end - (char *) handler_info) < sizeof(struct hndl_info)) {
      LOGE("%s: truncated handler entry", __func__);
      ret = -1;
      break;
    }

    /* the name must be NUL-terminated inside this message */
    name_end = memchr(handler_info->name, '\0',
                      (size_t) (end - handler_info->name));
    if(!name_end) {
      LOGE("%s: handler name not terminated", __func__);
      ret = -1;
      break;
    }

    name_len = (size_t) (name_end - handler_info->name);

    if(!name_len || name_len > 255 || ++count > 256) {
      LOGE("%s: invalid handler name length or too many handlers", __func__);
      ret = -1;
      break;
    }

    remove_handler_by_id(handler_info->id);

    h = malloc(sizeof(handler));

    if(!h) {
      LOGE("%s: malloc: %s", __func__, strerror(errno));
      ret = -1;
      break;
    }

    memset(h, 0, sizeof(handler));
    h->refs = 1; /* the handlers list owns this reference */

    h->name = strndup(handler_info->name, name_len);

    if(!h->name) {
      free(h);
      LOGE("%s: strndup: %s", __func__, strerror(errno));
      ret = -1;
      break;
    }

    if(!handlers.by_name.blind && !strcmp(h->name, "blind")) {
      handlers.by_name.blind = h;
    } else if(!handlers.by_name.raw && !strcmp(h->name, "raw")) {
      handlers.by_name.raw = h;
    } else if(!handlers.by_name.nmap && !strcmp(h->name, "nmap")) {
      handlers.by_name.nmap = h;
    } else if(!handlers.by_name.ettercap && !strcmp(h->name, "ettercap")) {
      handlers.by_name.ettercap = h;
    } else if(!handlers.by_name.hydra && !strcmp(h->name, "hydra")) {
      handlers.by_name.hydra = h;
    } else if(!handlers.by_name.arpspoof && !strcmp(h->name, "arpspoof")) {
      handlers.by_name.arpspoof = h;
    } else if(!handlers.by_name.tcpdump && !strcmp(h->name, "tcpdump")) {
      handlers.by_name.tcpdump = h;
    } else if(!handlers.by_name.fusemounts && !strcmp(h->name, "fusemounts")) {
      handlers.by_name.fusemounts = h;
    } else if(!handlers.by_name.network_radar && !strcmp(h->name, "network-radar")) {
      handlers.by_name.network_radar = h;
    } else if(!handlers.by_name.msfrpcd && !strcmp(h->name, "msfrpcd")) {
      handlers.by_name.msfrpcd = h;
    }

    h->id = handler_info->id;
    h->have_stdin = handler_info->have_stdin;
    h->have_stdout = handler_info->have_stdout;

    list_add(&handlers.list, (node *) h);

    handler_info =  (struct hndl_info *) (
                    ((char *) handler_info) + sizeof(struct hndl_info) + name_len + 1);
  }

  was_waiting = (handlers.status == HANDLER_WAIT);
  if(!ret)
    handlers.status = HANDLER_OK;
  else if(was_waiting)
    handlers.status = HANDLER_UNKOWN;
  pthread_mutex_unlock(&(handlers.control.mutex));

  pthread_cond_broadcast(&(handlers.control.cond));

  if(!was_waiting) {
    LOGW("%s: received handlers list but no one is waiting it.", __func__);
  }

  return ret;
}

/**
 * @brief unload handlers
 */
void unload_handlers() {
  struct handler *h;

  pthread_mutex_lock(&(handlers.control.mutex));

  handlers.control.active = 0;

  /* drop only the list's reference: children still using a handler
   * keep it alive until they release it */
  while((h=(handler *) handlers.list.head))
    unlink_handler_locked(h);

  memset(&(handlers.by_name), 0, sizeof(handlers.by_name));

  pthread_mutex_unlock(&(handlers.control.mutex));

  pthread_cond_broadcast(&(handlers.control.cond));
}

/**
 * @brief mange an handler response
 * @param m the response message
 * @returns 0 on success, -1 on error.
 */
int on_handler(message *m) {
  if(!message_has_size(m, 1))
    return -1;

  switch(m->data[0]) {
    case HNDL_LIST:
      return on_handler_list(m);
    default:
      LOGW("%s: unknown handler code: %02hhX", __func__, m->data[0]);
      return -1;
  }
}

jobjectArray get_handlers(JNIEnv *env, jclass clazz) {
  jobjectArray jarray;
  jstring jstr;
  size_t size,i;
  handler *h;
  char locked;
  
  if(!env)
    return NULL;

  clazz = NULL;
  jstr = NULL;
  jarray = NULL;
  locked = 0;
  
  //HACK: use function parameter as variable
  clazz = (*env)->FindClass(env, "java/lang/String");
  
  if(!clazz) goto jni_error;
  
  pthread_mutex_lock(&(handlers.control.mutex));
  
  locked = 1;
  
  h = (handler *) handlers.list.head;
  for(size=0;h;h=(handler *) h->next, size++);
  
  if(!size || size > (size_t) INT_MAX) goto exit;

  jarray = (*env)->NewObjectArray(env, (jsize) size, clazz, NULL);
  
  if(!jarray) goto jni_error;
  
  h = (handler *) handlers.list.head;
  
  for(i=0;h && i < size;h=(handler *) h->next, i++) {
    jstr = new_string_utf_safe(env, h->name ? h->name : "");

    if(!jstr) goto jni_error;

    (*env)->SetObjectArrayElement(env, jarray, (jsize) i, jstr);

    /* do not leak one local reference per handler */
    (*env)->DeleteLocalRef(env, jstr);
    jstr = NULL;

    if((*env)->ExceptionCheck(env)) goto jni_error;
  }
  
  goto exit;
  
  jni_error:
  
  // unlock mutex ASAP
  if(locked) {
    pthread_mutex_unlock(&(handlers.control.mutex));
    locked = 0;
  }
  
  if((*env)->ExceptionCheck(env)) {
    (*env)->ExceptionDescribe(env);
    (*env)->ExceptionClear(env);
  }
  
  if(jarray) {
    (*env)->DeleteLocalRef(env, jarray);
    jarray = NULL;
  }
  
  exit:
  
  if(locked) {
    pthread_mutex_unlock(&(handlers.control.mutex));
  }
  
  if(jstr) {
    (*env)->DeleteLocalRef(env, jstr);
  }

  if(clazz) {
    (*env)->DeleteLocalRef(env, clazz);
  }

  return jarray;
}
