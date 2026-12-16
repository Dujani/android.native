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
#include <pthread.h>
#include <errno.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>

#include <csploit/buffer.h>
#include <csploit/control_messages.h>

#include "log.h"
#include "validate.h"
#include "reader.h"
#include "child.h"
#include "event.h"
#include "controller.h"
#include "cache.h"
#include "handler.h"

#include "nmap.h"
#include "ettercap.h"
#include "hydra.h"
#include "arpspoof.h"
#include "tcpdump.h"
#include "fusemounts.h"
#include "network-radar.h"
#include "msfrpcd.h"

#include "notifier.h"

pthread_t notifier_tid = 0;

int on_raw(JNIEnv *env, child_node *c, message *m) {
  char *line;
  jobject event;
  
  if(!env || !c || !message_has_size(m, 1))
    return -1;

  if(append_to_buffer(&(c->buffer), m->data, m->head.size)) {
    /* buffer cap hit (common): drop the partial line instead of
     * staying full forever */
    LOGE("%s: cannot append to buffer, discarding partial line", __func__);
    release_buffer(&(c->buffer));
    return -1;
  }
  
  while((line=get_line_from_buffer(&(c->buffer)))) {
    event = create_newline_event(env, line);
    if(!event) {
      LOGE("%s: cannot create event", __func__);
    } else if(send_event(env, c->id, event)) {
      LOGE("%s: cannot send event", __func__);
    }
    
    if(event)
      (*env)->DeleteLocalRef(env, event);
    free(line);
  }
  
  return 0;
}

int on_nmap(JNIEnv *env, child_node *c, message *m) {
  jobject event;
  int ret;
  
  ret = -1;
  
  if(!env || !c || !message_has_size(m, 1))
    return -1;

  switch(m->data[0]) {
    case HOP:
      event = create_hop_event(env, m);
      break;
    case PORT:
    case SERVICE:
      event = create_port_event(env, m);
      break;
    case OS:
      event = create_os_event(env, m);
      break;
    default:
      LOGW("%s: unkown nmap action: %02hhX", __func__, m->data[0]);
      return -1;
  }
  
  if(!event) {
    LOGE("%s: cannot create event", __func__);
  } else if(send_event(env, c->id, event)) {
    LOGE("%s: cannot send event", __func__);
  } else {
    ret = 0;
  }
  
  if(event)
    (*env)->DeleteLocalRef(env, event);
  
  return ret;
}

int on_ettercap(JNIEnv *env, child_node *c, message *m) {
  jobject event;
  int ret;
  
  ret = -1;
  
  if(!env || !c || !message_has_size(m, 1))
    return -1;

  switch(m->data[0]) {
    case ETTERCAP_READY:
      event = create_ready_event(env, m);
      break;
    case ACCOUNT:
      event = create_account_event(env, m);
      break;
    default:
      LOGW("%s: unkown ettercap action: %02hhX", __func__, m->data[0]);
      return -1;
  }
  
  if(!event) {
    LOGE("%s: cannot create event", __func__);
  } else if(send_event(env, c->id, event)) {
    LOGE("%s: cannot send event", __func__);
  } else {
    ret = 0;
  }
  
  if(event)
    (*env)->DeleteLocalRef(env, event);
  
  return ret;
}

int on_hydra(JNIEnv *env, child_node *c, message *m) {
  jobject event;
  int ret;
  
  ret = -1;
  
  if(!env || !c || !message_has_size(m, 1))
    return -1;

  switch(m->data[0]) {
    case HYDRA_ATTEMPTS:
      event = create_attempts_event(env, m);
      break;
    case HYDRA_WARNING:
    case HYDRA_ERROR:
      event = create_message_event(env, m);
      break;
    case HYDRA_LOGIN:
      event = create_login_event(env, m);
      break;
    default:
      LOGW("%s: unkown hydra action: %02hhX", __func__, m->data[0]);
      return -1;
  }
  
  if(!event) {
    LOGE("%s: cannot create event", __func__);
  } else if(send_event(env, c->id, event)) {
    LOGE("%s: cannot send event", __func__);
  } else {
    ret = 0;
  }
  
  if(event)
    (*env)->DeleteLocalRef(env, event);
  
  return ret;
}

int on_arpspoof(JNIEnv *env, child_node *c, message *m) {
  jobject event;
  int ret;
  
  ret = -1;
  
  if(!env || !c || !message_has_size(m, 1))
    return -1;

  switch(m->data[0]) {
    case ARPSPOOF_ERROR:
      event = create_message_event(env, m);
      break;
    default:
      LOGW("%s: unkown arpspoof action: %02hhX", __func__, m->data[0]);
      return -1;
  }
  
  if(!event) {
    LOGE("%s: cannot create event", __func__);
  } else if(send_event(env, c->id, event)) {
    LOGE("%s: cannot send event", __func__);
  } else {
    ret = 0;
  }
  
  if(event)
    (*env)->DeleteLocalRef(env, event);
  
  return ret;
}

int on_tcpdump(JNIEnv *env, child_node *c, message *m) {
  jobject event;
  int ret;
  
  ret = -1;
  
  if(!env || !c || !message_has_size(m, 1))
    return -1;

  switch(m->data[0]) {
    case TCPDUMP_PACKET:
      event = create_packet_event(env, m);
      break;
    default:
      LOGW("%s: unkown tcpdump action: %02hhX", __func__, m->data[0]);
      return -1;
  }
  
  if(!event) {
    LOGE("%s: cannot create event", __func__);
  } else if(send_event(env, c->id, event)) {
    LOGE("%s: cannot send event", __func__);
  } else {
    ret = 0;
  }
  
  if(event)
    (*env)->DeleteLocalRef(env, event);
  
  return ret;
}

int on_fusemounts(JNIEnv *env, child_node *c, message *m) {
  jobject event;
  int ret;
  
  ret = -1;
  
  if(!env || !c || !message_has_size(m, 1))
    return -1;

  switch(m->data[0]) {
    case FUSEMOUNT_BIND:
      event = create_fusebind_event(env, m);
      break;
    default:
      LOGW("%s: unkown fusemount action: %02hhX", __func__, m->data[0]);
      return -1;
  }
  
  if(!event) {
    LOGE("%s: cannot create event", __func__);
  } else if(send_event(env, c->id, event)) {
    LOGE("%s: cannot send event", __func__);
  } else {
    ret = 0;
  }
  
  if(event)
    (*env)->DeleteLocalRef(env, event);
  
  return ret;
}

int on_netradar(JNIEnv *env, child_node *c, message *m) {
  jobject event;
  int ret;
  
  ret = -1;
  
  if(!env || !c || !message_has_size(m, 1))
    return -1;

  switch(m->data[0]) {
    case NRDR_HOST_ADD:
    case NRDR_HOST_EDIT:
      event = create_host_event(env, m);
      break;
    case NRDR_HOST_DEL:
      event = create_hostlost_event(env, m);
      break;
    default:
      LOGW("%s: unkown network-radar action: %02hhX", __func__, m->data[0]);
      return -1;
  }
  
  if(!event) {
    LOGE("%s: cannot create event", __func__);
  } else if(send_event(env, c->id, event)) {
    LOGE("%s: cannot send event", __func__);
  } else {
    ret = 0;
  }
  
  if(event)
    (*env)->DeleteLocalRef(env, event);
  
  return ret;
}

int on_msfrpcd(JNIEnv *env, child_node *c, message *m) {
  jobject event;
  int ret;
  
  ret = -1;
  
  if(!env || !c || !message_has_size(m, 1))
    return -1;

  switch(m->data[0]) {
    case MSFRPCD_READY:
      event = create_ready_event(env, m);
      break;
    default:
      LOGW("%s: unkown msfrpcd action: %02hhX", __func__, m->data[0]);
      return -1;
  }
  
  if(!event) {
    LOGE("%s: cannot create event", __func__);
  } else if(send_event(env, c->id, event)) {
    LOGE("%s: cannot send event", __func__);
  } else {
    ret = 0;
  }
  
  if(event)
    (*env)->DeleteLocalRef(env, event);
  
  return ret;
}

int on_message(JNIEnv *env, message *m) {
  child_node *c;
  handler *h;
  int ret;

  ret = -1;

  if(!env || !message_has_size(m, 1))
    return -1;

  pthread_mutex_lock(&(children.control.mutex));
  for(c=(child_node *) children.list.head;c && c->id != m->head.id;c=(child_node *) c->next);
  /* the child owns a reference to its handler, and children are only
   * freed from this same notifier thread (or after it is stopped),
   * so h stays valid while we dispatch */
  h = c ? c->handler : NULL;
  pthread_mutex_unlock(&(children.control.mutex));

  if(!c) {
    LOGW("%s: child #%u not found", __func__, m->head.id);
    return -1;
  }

  if(!h) {
    LOGW("%s: child #%u has no handler", __func__, m->head.id);
    return -1;
  }

  if(!(h->have_stdout)) {
    LOGW("%s: received a message from child #%u, which does not have stdout", __func__, m->head.id);
    return -1;
  }

  if( h == handlers.by_name.blind ) {
    LOGE("%s: received a message from a blind child", __func__);
  } else if( h == handlers.by_name.raw ) {
    ret = on_raw(env, c, m);
  } else if( h == handlers.by_name.nmap ) {
    ret = on_nmap(env, c, m);
  } else if( h == handlers.by_name.ettercap) {
    ret = on_ettercap(env, c, m);
  } else if( h == handlers.by_name.hydra) {
    ret = on_hydra(env, c, m);
  } else if( h == handlers.by_name.arpspoof) {
    ret = on_arpspoof(env, c, m);
  } else if( h == handlers.by_name.tcpdump) {
    ret = on_tcpdump(env, c, m);
  } else if( h == handlers.by_name.fusemounts) {
    ret = on_fusemounts(env, c, m);
  } else if( h == handlers.by_name.network_radar) {
    ret = on_netradar(env, c, m);
  } else if( h == handlers.by_name.msfrpcd) {
    ret = on_msfrpcd(env, c, m);
  } else {
    LOGW("%s: unknown handler #%u", __func__, h->id);
  }

  return ret;
}

/**
 * @brief notify java that all childs has been killed
 */
void notifier_on_disconnect(JNIEnv *env) {
  jobject event;
  child_node *c;
  int ids[256];
  size_t count, i;

  if(!env)
    return;

  /* snapshot the ids under the mutex instead of unlocking/relocking
   * while walking a list other threads can modify */
  count = 0;
  pthread_mutex_lock(&(children.control.mutex));
  for(c=(child_node *)children.list.head;
      c && count < sizeof(ids) / sizeof(ids[0]);
      c=(child_node *)c->next) {
    if(c->id != CTRL_ID)
      ids[count++] = c->id;
  }
  pthread_mutex_unlock(&(children.control.mutex));

  for(i = 0; i < count; i++) {
    event = create_child_died_event(env, SIGKILL);

    if(!event) {
      LOGE("%s: cannot create event", __func__);
    } else if(send_event(env, ids[i], event)) {
      LOGE("%s: cannot send event", __func__);
    }

    if(event) {
      (*env)->DeleteLocalRef(env, event);
    }
  }
}

void *notifier(void *arg) {
  msg_node *mn;
  message *m;
  JNIEnv *env;
  jint ret;
  JavaVMAttachArgs args = {
    JNI_VERSION_1_6,
    "notifier",
    NULL
  };

  (void) arg;
  env = NULL;

  if(!jvm)
    return (void *)-1;

  ret = (*jvm)->AttachCurrentThread(jvm, &env, &args);

  if(ret != JNI_OK || !env) {
    LOGE("%s: AttachCurrentThread: %d", __func__, (int) ret);
    return (void *)-1;
  }

  pthread_mutex_lock(&(incoming_messages.control.mutex));

  while(incoming_messages.list.head || incoming_messages.control.active) {

    while(!(incoming_messages.list.head) && incoming_messages.control.active) {
      pthread_cond_wait(&(incoming_messages.control.cond), &(incoming_messages.control.mutex));
    }

    mn = (msg_node *) queue_get(&(incoming_messages.list));

    if(!mn)
      continue;

    m = mn->msg;

    /* do not hold the queue mutex while handling: handlers take other
     * mutexes and can wait, which would block the reader thread and
     * risk deadlock.  Never dump_message() on error either: messages
     * can contain credentials and captured secrets. */
    pthread_mutex_unlock(&(incoming_messages.control.mutex));

    if(!m) {
      LOGW("%s: dropping empty queue node", __func__);
      ret = -1;
    } else if(IS_CTRL(m)) {
      ret = on_control(env, m);
    } else {
      ret = on_message(env, m);
    }

    if(ret) {
      LOGW("%s: cannot handle message (id=%u, size=%u)",
           __func__, m ? m->head.id : 0, m ? m->head.size : 0);
    }

    free_message(m);
    free(mn);

    pthread_mutex_lock(&(incoming_messages.control.mutex));
  }

  pthread_mutex_unlock(&(incoming_messages.control.mutex));

  LOGI("%s: quitting", __func__);

  ret = (*jvm)->DetachCurrentThread(jvm);

  if(ret != JNI_OK) {
    LOGE("%s: DetachCurrentThread: %d", __func__, (int) ret);
  }
  return 0;
}

int start_notifier() {
  if(notifier_tid)
    return 0;
    
  if(control_activate(&(incoming_messages.control))) {
    LOGE("%s: cannot activate incoming messages queue", __func__);
    return -1;
  }
    
  if(pthread_create(&notifier_tid, NULL, notifier, NULL)) {
    LOGE("%s: pthread_create: %s", __func__, strerror(errno));
    notifier_tid = 0;
    control_deactivate(&(incoming_messages.control));
    return -1;
  }
  return 0;
}

void stop_notifier() {
  if(notifier_tid) {
    control_deactivate(&(incoming_messages.control));
    pthread_join(notifier_tid, NULL);
    notifier_tid = 0;
  }
}
