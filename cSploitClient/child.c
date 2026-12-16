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
 * 
 */

#include <stdint.h>
#include <stdlib.h>
#include <errno.h>
#include <string.h>

#include <csploit/control_messages.h>

#include "log.h"
#include "connection.h"
#include "auth.h"
#include "handler.h"

#include "child.h"

struct child_list children;

child_node *create_child(uint16_t pending_seq_no) {
  child_node *c;
  
  c = malloc(sizeof(child_node));
  
  if(!c) {
    LOGE("%s: malloc: %s", __func__, strerror(errno));
    return NULL;
  }
  
  memset(c, 0, sizeof(child_node));
  c->pending = 1;
  c->seq = pending_seq_no;
  c->id = CTRL_ID;
  
  return c;
}

/**
 * @brief get a child from ::children by it's @p id
 * @param id the id of the wanted child
 * @returns the found child on success, NULL on error
 */
child_node *get_child_by_id(uint16_t id) {
  register child_node *c;
  for(c=(child_node *) children.list.head;c && c->id != id; c= (child_node *) c->next);
  return c;
}

/**
 * @brief get a child from ::children by it's pending @p seq
 * @param seq the pensing sequence number of the wanted child
 * @returns the found child on success, NULL on error
 */
child_node *get_child_by_pending_seq(uint16_t seq) {
  register child_node *c;
  for(c=(child_node *) children.list.head;c && (!c->pending || c->seq != seq); c= (child_node *) c->next);
  return c;
}

void free_child(child_node *c) {
  if(!c)
    return;
  release_buffer(&(c->buffer));
  release_handler(c->handler);
  free(c);
}

void free_all_childs() {
  child_node *c,*n;
  
  pthread_mutex_lock(&(children.control.mutex));
  
  c=(child_node *) children.list.head;
  
  children.list.head = children.list.tail = NULL;
  
  while(c) {
    n=(child_node *) c->next;
    free_child(c);
    c=n;
  }
  
  pthread_mutex_unlock(&(children.control.mutex));
}

/**
 * @brief send raw bytes to child
 * @param id the child id
 * @param array the byte array to send
 * @returns 0 on success, -1 on error.
 */
jboolean send_to_child(JNIEnv *env, jclass clazz __attribute__((unused)), int id, jbyteArray array) {
  jboolean ret;
  uint16_t seq, child_id;
  jbyte *buff;
  jsize len;
  message *m;
  child_node *c;

  ret = JNI_FALSE;
  m = NULL;
  buff = NULL;

  if(!env || !array)
    return JNI_FALSE;

  /* same authentication gate as StartCommand/Kill */
  if(!authenticated()) {
    LOGE("%s: not authenticated", __func__);
    return JNI_FALSE;
  }

  if(id <= CTRL_ID || id > UINT16_MAX) {
    LOGE("%s: invalid child id %d", __func__, id);
    return JNI_FALSE;
  }

  len = (*env)->GetArrayLength(env, array);

  /* a message body is at most UINT16_MAX bytes and never empty:
   * reject instead of letting the length truncate */
  if(len <= 0 || len > UINT16_MAX) {
    LOGE("%s: invalid data length %d", __func__, (int) len);
    return JNI_FALSE;
  }

  pthread_mutex_lock(&(children.control.mutex));
  for(c=(child_node *) children.list.head;c && c->id != id;c=(child_node *) c->next);
  if(c) {
    seq = c->seq++;
    /* copy the id out: c may be freed by CMD_END once we unlock */
    child_id = c->id;
  }
  pthread_mutex_unlock(&(children.control.mutex));

  if(!c) {
    LOGE("%s: child #%d not found", __func__, id);
    return JNI_FALSE;
  }

  buff = (*env)->GetByteArrayElements(env, array, NULL);

  if(!buff) goto jni_error;

  m = create_message(seq, (size_t) len, child_id);

  if(!m) {
    LOGE("%s: cannot create messages", __func__);
    goto cleanup;
  }

  memcpy(m->data, buff, (size_t) len);

  pthread_mutex_lock(&write_lock);
  if(!send_message(sockfd, m))
    ret = JNI_TRUE;
  pthread_mutex_unlock(&write_lock);

  if(!ret) {
    LOGE("%s: cannot send messages", __func__);
  }

  goto cleanup;

  jni_error:

  if((*env)->ExceptionCheck(env)) {
    (*env)->ExceptionDescribe(env);
    (*env)->ExceptionClear(env);
  }

  cleanup:

  if(m)
    free_message(m);

  if(buff)
    (*env)->ReleaseByteArrayElements(env, array, buff, JNI_ABORT);

  return ret;
}
