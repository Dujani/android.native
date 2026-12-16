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
#include <ctype.h>
#include <limits.h>
#include <pthread.h>
#include <signal.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>

#include <csploit/message.h>
#include <csploit/control_messages.h>
#include <csploit/sequence.h>
#include <csploit/str_array.h>

#include "child.h"
#include "validate.h"
#include "connection.h"
#include "event.h"
#include "log.h"
#include "handler.h"
#include "controller.h"
#include "auth.h"

#include "command.h"


void cmd_on_disconnect() {
  child_node *c;
  char found = 0;
  
  pthread_mutex_lock(&(children.control.mutex));
  
  for(c =(child_node *) children.list.head;c;c=(child_node *) c->next) {
    if(c->pending) {
      c->seq = 0;
      c->id = CTRL_ID;
      found = 1;
    }
  }
  
  pthread_mutex_unlock(&(children.control.mutex));
  
  if(found) {
    pthread_cond_broadcast(&(children.control.cond));
  }
}

int on_cmd_started(message *m) {
  struct cmd_started_info *started_info;
  child_node *c;

  if(!message_has_size(m, sizeof(struct cmd_started_info)))
    return -1;

  started_info = (struct cmd_started_info *) m->data;

  if(started_info->id == CTRL_ID) {
    LOGW("%s: daemon reported invalid child id 0", __func__);
    return -1;
  }
  
  pthread_mutex_lock(&(children.control.mutex));
  
  c = get_child_by_pending_seq(m->head.seq);
  
  if(!c) {
    pthread_mutex_unlock(&(children.control.mutex));
    LOGW("%s: no child pending on sequence #%u", __func__, m->head.seq);
    return -1;
  }
  
  c->seq=0;
  c->id = started_info->id;
  
  pthread_mutex_unlock(&(children.control.mutex));
  
  pthread_cond_broadcast(&(children.control.cond));
  
  return 0;
}

int on_cmd_fail(message *m) {
  child_node *c;

  if(!message_has_size(m, sizeof(struct cmd_fail_info)))
    return -1;

  pthread_mutex_lock(&(children.control.mutex));
  
  c = get_child_by_pending_seq(m->head.seq);
  
  if(!c) {
    pthread_mutex_unlock(&(children.control.mutex));
    LOGW("%s: no child pending on sequence #%u", __func__, m->head.seq);
    return -1;
  }
  
  c->seq=0;
  c->id = CTRL_ID;
  
  pthread_mutex_unlock(&(children.control.mutex));
  
  pthread_cond_broadcast(&(children.control.cond));
  
  return 0;
}

int on_cmd_end(JNIEnv *env, message *m) {
  struct cmd_end_info *end_info;
  child_node *c;
  jobject event;
  int ret;
  
  ret = -1;

  if(!env || !message_has_size(m, sizeof(struct cmd_end_info)))
    return -1;

  end_info = (struct cmd_end_info *) m->data;
  
  pthread_mutex_lock(&(children.control.mutex));
  
  c = get_child_by_id(end_info->id);
  
  if(!c) {
    pthread_mutex_unlock(&(children.control.mutex));
    LOGW("%s: child #%u not found", __func__, end_info->id);
    return -1;
  }
  
  // ensure that start_command consumed the started notification
  while(c->pending && children.control.active) {
    if(control_wait_timeout(&(children.control), 30) == ETIMEDOUT) {
      /* do not free c under start_command: leave it in the list */
      pthread_mutex_unlock(&(children.control.mutex));
      LOGE("%s: timed out waiting for child #%u to be consumed",
           __func__, end_info->id);
      return -1;
    }
  }

  list_del(&(children.list), (node *) c);

  pthread_mutex_unlock(&(children.control.mutex));

  pthread_cond_broadcast(&(children.control.cond));

  event = create_child_end_event(env, &(end_info->exit_value));
  
  if(!event) {
    LOGE("%s: cannot create event", __func__);
  } else if(send_event(env, c->id, event)) {
    LOGE("%s: cannot send event", __func__);
  } else {
    ret = 0;
  }

  if(event)
    (*env)->DeleteLocalRef(env, event);

  free_child(c);

  return ret;
}

int on_cmd_died(JNIEnv *env, message *m) {
  struct cmd_died_info *died_info;
  child_node *c;
  jobject event;
  int ret;
  
  ret = -1;

  if(!env || !message_has_size(m, sizeof(struct cmd_died_info)))
    return -1;

  died_info = (struct cmd_died_info *) m->data;

  if(died_info->signal < 0 || died_info->signal > 64) {
    LOGW("%s: invalid signal %d", __func__, died_info->signal);
    return -1;
  }
  
  pthread_mutex_lock(&(children.control.mutex));
  
  for(c=(child_node *) children.list.head;c && c->id != died_info->id;c= (child_node *) c->next);
  
  if(!c) {
    pthread_mutex_unlock(&(children.control.mutex));
    LOGW("%s: child #%u not found", __func__, died_info->id);
    return -1;
  }
  
  // ensure that start_command consumed the started notification
  while(c->pending && children.control.active) {
    if(control_wait_timeout(&(children.control), 30) == ETIMEDOUT) {
      pthread_mutex_unlock(&(children.control.mutex));
      LOGE("%s: timed out waiting for child #%u to be consumed",
           __func__, died_info->id);
      return -1;
    }
  }

  list_del(&(children.list), (node *) c);

  pthread_mutex_unlock(&(children.control.mutex));

  pthread_cond_broadcast(&(children.control.cond));

  event = create_child_died_event(env, died_info->signal);
  
  if(!event) {
    LOGE("%s: cannot create event", __func__);
  } else if(send_event(env, c->id, event)) {
    LOGE("%s: cannot send event", __func__);
  } else {
    ret = 0;
  }

  if(event)
    (*env)->DeleteLocalRef(env, event);

  free_child(c);

  return ret;
}

int on_cmd_stderr(JNIEnv *env, message *m) {
  jobject event;
  struct cmd_stderr_info *stderr_info;
  child_node *c;
  int ret;
  
  ret = -1;

  /* the line must be present and NUL-terminated inside the message */
  if(!env || !message_has_size(m, offsetof(struct cmd_stderr_info, line) + 1) ||
     !message_string_ok(m, ((struct cmd_stderr_info *) m->data)->line))
    return -1;

  stderr_info = (struct cmd_stderr_info *) m->data;

  pthread_mutex_lock(&(children.control.mutex));

  for(c=(child_node *) children.list.head;c && c->id != stderr_info->id;c= (child_node *) c->next);

  pthread_mutex_unlock(&(children.control.mutex));

  if(!c) {
    LOGW("%s: child #%u not found", __func__, stderr_info->id);
    return -1;
  }

  /* only the id is used from here on: c itself may be freed by a
   * CMD_END processed after we released the mutex */
  event = create_stderrnewline_event(env, stderr_info->line);
  
  if(!event) {
    LOGE("%s: cannot create event", __func__);
  } else if(send_event(env, stderr_info->id, event)) {
    LOGE("%s: cannot send event", __func__);
  } else {
    ret = 0;
  }

  if(event)
    (*env)->DeleteLocalRef(env, event);

  return ret;
}

/**
 * @brief handle a command message
 * @param m the received message
 * @returns 0 on success, -1 on error.
 */
int on_command(JNIEnv *env, message *m) {
  if(!message_has_size(m, 1))
    return -1;

  switch(m->data[0]) {
    case CMD_STARTED:
      return on_cmd_started(m);
    case CMD_FAIL:
      return on_cmd_fail(m);
    case CMD_END:
      return on_cmd_end(env, m);
    case CMD_DIED:
      return on_cmd_died(env, m);
    case CMD_STDERR:
      return on_cmd_stderr(env, m);
    default:
      LOGW("%s: unkown command code: %02hhX", __func__, m->data[0]);
      return -1;
  }
}

#define INSIDE_SINGLE_QUOTE 1
#define INSIDE_DOUBLE_QUOTE 2
#define ESCAPE_FOUND 4
#define END_OF_STRING 8

int parse_cmd(JNIEnv *env, handler *h, jstring jcmd, message *m) {
  const char *utf;
  struct cmd_start_info * start_info;
  char status;
  char *pos, *start, *end, *rpos, *wpos;
  size_t arg_len;
  uint32_t msg_size; // big enought to check for uint16_t overflow
  int escapes;
  int ret;
  
  ret = -1;
  utf = NULL;

  if(!env || !jcmd || !message_has_size(m, sizeof(struct cmd_start_info)))
    return -1;

  msg_size=m->head.size;

  utf = (*env)->GetStringUTFChars(env, jcmd, NULL);
  
  if(!utf) {
    LOGE("%s: cannot get command string", __func__);
    goto jni_error;
  }
  
  status = 0;
  arg_len = 0;
  escapes = 0;
  start = end = NULL;
  
  for(pos=(char *) utf;!(status & END_OF_STRING);pos++) {
    
    // string status parser
    switch (*pos) {
      case '"':
        if(status & ESCAPE_FOUND) {
          escapes++;
        } else if(status & (INSIDE_SINGLE_QUOTE)) {
          // copy it as a normal char
        } else if(status & INSIDE_DOUBLE_QUOTE) {
          status &= ~INSIDE_DOUBLE_QUOTE;
          end = pos;
        } else {
          status |= INSIDE_DOUBLE_QUOTE;
        }
        break;
      case '\'':
        if(status & ESCAPE_FOUND) {
          escapes++;
        } else if(status & INSIDE_DOUBLE_QUOTE) {
          // copy it as a normal char
        } else if(status & INSIDE_SINGLE_QUOTE) {
          status &= ~INSIDE_SINGLE_QUOTE;
          end = pos;
        } else {
          status |= INSIDE_SINGLE_QUOTE;
        }
        break;
      case '\\':
        if(status & ESCAPE_FOUND) {
          // copy it as normal char
          escapes++;
        } else {
          status |= ESCAPE_FOUND;
          continue;
        }
        break;
      case ' ': // if(isspace(*pos))
      case '\t':
        if(status & ESCAPE_FOUND) {
          escapes++;
        } else if(!status && start) {
          end=pos;
        }
        break;
      case '\0':
        status |= END_OF_STRING;
        end=pos;
        break;
      default:
        if(!start)
          start=pos;
    }
    
    status &= ~ESCAPE_FOUND;
    
    // copy the arg if found
    if(start && end) {
      /* argc is a uint8_t on the wire: reject instead of wrapping */
      if(((struct cmd_start_info *) m->data)->argc >= UINT8_MAX) {
        LOGW("%s: too many arguments", __func__);
        goto exit;
      }

      if((size_t) (end - start) < (size_t) escapes) {
        LOGW("%s: malformed command", __func__);
        goto exit;
      }

      arg_len=(end-start);
      arg_len-= escapes;

      msg_size+=arg_len + 1;

      if(msg_size > UINT16_MAX) {
        /* never log the command itself: it can carry credentials */
        LOGW("%s: command too long", __func__);
        goto exit;
      }

      {
        char *new_data = realloc(m->data, msg_size);
        if(!new_data) {
          /* keep the old buffer so the caller can still free it */
          LOGE("%s: realloc: %s", __func__, strerror(errno));
          goto exit;
        }
        m->data = new_data;
      }
      start_info = (struct cmd_start_info *) m->data;
      
      wpos = m->data + m->head.size;
      for(rpos=start;rpos<end;rpos++) {
        if(status & ESCAPE_FOUND) {
          status &= ~ESCAPE_FOUND;
          if( *rpos != '\\' &&
              *rpos != '"' &&
              *rpos != '\'' &&
              *rpos != ' ' &&
              *rpos != '\t') {
            // unrecognized escape sequence, copy the backslash as it is.
            *wpos = '\\';
            wpos++;
          }
        } else if(*rpos == '\\') {
          status |= ESCAPE_FOUND;
          continue;
        }
        *wpos=*rpos;
        wpos++;
      }
      *(m->data + msg_size -1) = '\0';
      
      m->head.size = (uint16_t) msg_size;
      
      start_info->argc++;
      
      start = end = NULL;
      escapes = 0;
    }
  }
  
  if(status & (INSIDE_SINGLE_QUOTE | INSIDE_DOUBLE_QUOTE)) {
    LOGW("%s: unterminated quote in command", __func__);
    goto exit;
  }

  ret = 0;

  goto exit;

  jni_error:
  if((*env)->ExceptionCheck(env)) {
    (*env)->ExceptionDescribe(env);
    (*env)->ExceptionClear(env);
  }

  exit:

  if(utf)
    (*env)->ReleaseStringUTFChars(env, jcmd, utf);

  return ret;
}

/*
 * Client-side mirror of the daemon policy (command.c in the daemon
 * repo), so Java gets a fast, clear failure instead of a CMD_FAIL:
 * raw/blind may only run the allowlisted programs below (no "sh"),
 * and the only environment variables accepted are PATH/HOME/RUBYLIB
 * (LD_* and friends are refused here and again in the daemon, which
 * remains the authority).
 */
static const char *const allowed_raw_cmds[] = {
  "iptables", "ip", "du", "test", "mount", "rm", "which",
  "touch", "chmod", "sysctl", "gem", "bundle", "ruby", NULL
};

static int raw_command_allowed(message *m) {
  struct cmd_start_info *info = (struct cmd_start_info *) m->data;
  char *argv0 = string_array_next(m, info->data, NULL);
  const char *base;
  int i;

  if(!argv0 || !argv0[0])
    return 0;
  base = strrchr(argv0, '/');
  base = base ? base + 1 : argv0;
  if(strchr(argv0, '/') && argv0[0] != '/')
    return 0;
  for(i = 0; allowed_raw_cmds[i]; i++)
    if(!strcmp(allowed_raw_cmds[i], base))
      return 1;
  return 0;
}

int parse_env(JNIEnv *env, jobjectArray jenv, message *m) {
  jsize len, i;
  const char *utf;
  jstring jstr;
  int ret;

  ret = -1;
  utf = NULL;
  jstr = NULL;

  if(!env || !jenv || !message_has_size(m, sizeof(struct cmd_start_info)))
    return -1;

  len = (*env)->GetArrayLength(env, jenv);

  if(len < 0 || len > 256) {
    LOGE("%s: invalid environment size %d", __func__, (int) len);
    return -1;
  }

  for(i = 0; i < len; i++) {

    jstr = (jstring) (*env)->GetObjectArrayElement(env, jenv, i);

    if(!jstr) goto jni_error;

    utf = (*env)->GetStringUTFChars(env, jstr, NULL);

    if(!utf) goto jni_error;

    if(strncmp(utf, "PATH=", 5) && strncmp(utf, "HOME=", 5) &&
       strncmp(utf, "RUBYLIB=", 8)) {
      LOGE("%s: environment variable not allowed (only PATH/HOME/RUBYLIB)",
           __func__);
      goto exit;
    }

    if(string_array_add(m, offsetof(struct cmd_start_info, data), (char *) utf)) {
      /* never log the value: environment entries can carry secrets */
      LOGE("%s: cannot append environment entry to message", __func__);
      goto exit;
    }

    (*env)->ReleaseStringUTFChars(env, jstr, utf);
    utf = NULL;

    /* do not leak one local reference per environment entry */
    (*env)->DeleteLocalRef(env, jstr);
    jstr = NULL;
  }

  ret = 0;

  goto exit;

  jni_error:
  if((*env)->ExceptionCheck(env)) {
    (*env)->ExceptionDescribe(env);
    (*env)->ExceptionClear(env);
  }

  exit:

  if(utf && jstr)
    (*env)->ReleaseStringUTFChars(env, jstr, utf);

  if(jstr)
    (*env)->DeleteLocalRef(env, jstr);

  return ret;
}

int start_command(JNIEnv *env, jclass clazz __attribute__((unused)), jstring jhandler, jstring jcmd, jobjectArray jenv) {
  const char *utf;
  handler *h;
  int id, send_error, child_count;
  struct cmd_start_info *start_info;
  message *m;
  child_node *c, *tmp;

  id = -1;
  m = NULL;
  c = NULL;
  h = NULL;
  utf = NULL;

  if(!env)
    return -1;

  if(!authenticated()) {
    LOGE("%s: not authenticated", __func__);
    return -1;
  }

  if(!jhandler) {
    LOGE("%s: handler cannot be null", __func__);
    return -1;
  }

  utf = (*env)->GetStringUTFChars(env, jhandler, NULL);

  if(!utf) {
    LOGE("%s: cannot get handler name", __func__);
    goto jni_error;
  }

  h = get_handler_by_name(utf);

  if(!h) {
    LOGE("%s: handler not found", __func__);
    goto exit;
  }

  (*env)->ReleaseStringUTFChars(env, jhandler, utf);
  utf = NULL;

  /* bound the number of concurrent children */
  child_count = 0;
  pthread_mutex_lock(&(children.control.mutex));
  for(tmp = (child_node *) children.list.head; tmp;
      tmp = (child_node *) tmp->next)
    child_count++;
  pthread_mutex_unlock(&(children.control.mutex));

  if(child_count >= 256) {
    LOGE("%s: too many running children", __func__);
    goto exit;
  }

  m = create_message(get_sequence(&ctrl_seq, &ctrl_seq_lock),
                      sizeof(struct cmd_start_info), CTRL_ID);

  if(!m) {
    LOGE("%s: cannot create messages", __func__);
    goto exit;
  }

  start_info = (struct cmd_start_info *) m->data;
  start_info->cmd_action = CMD_START;
  start_info->hid = (char) h->id;

  if(jcmd && parse_cmd(env, h, jcmd, m)) {
    LOGE("%s: cannot parse command", __func__);
    goto exit;
  }

  if(jenv && parse_env(env, jenv, m)) {
    LOGE("%s: cannot parse environment", __func__);
    goto exit;
  }

  if((!strcmp(h->name, "raw") || !strcmp(h->name, "blind")) &&
     !raw_command_allowed(m)) {
    LOGE("%s: command not in raw/blind allowlist (no shell; see daemon policy)",
         __func__);
    goto exit;
  }

  // create child

  c = create_child(m->head.seq);

  if(!c) {
    LOGE("%s: cannot create child", __func__);
    goto exit;
  }

  /* the child takes over our reference to the handler */
  c->handler = h;
  h = NULL;

  // add child to list

  pthread_mutex_lock(&(children.control.mutex));
  list_add(&(children.list), (node *) c);
  pthread_mutex_unlock(&(children.control.mutex));

  // send message to cSploitd

  pthread_mutex_lock(&write_lock);
  send_error = send_message(sockfd, m);
  pthread_mutex_unlock(&write_lock);

  if(send_error) {
    LOGE("%s: cannot send messages", __func__);
    pthread_mutex_lock(&(children.control.mutex));
    c->id = CTRL_ID;
    c->seq = 0;
    pthread_mutex_unlock(&(children.control.mutex));
  }

  // wait for CMD_STARTED or CMD_FAIL

  pthread_mutex_lock(&(children.control.mutex));

  while(c->seq && children.control.active) {
    if(control_wait_timeout(&(children.control), 30) == ETIMEDOUT) {
      LOGE("%s: timed out waiting for command to start", __func__);
      break;
    }
  }

  if(c->id == CTRL_ID || c->seq) { // command failed or timed out
    list_del(&(children.list), (node *) c);
    if(!c->seq) {
      /* definitively failed: nobody else can reach c anymore */
      pthread_mutex_unlock(&(children.control.mutex));
      free_child(c);
      c = NULL;
      pthread_mutex_lock(&(children.control.mutex));
    }
    /* on timeout c is deliberately leaked (still referenced by the
     * pending sequence if the daemon answers late) rather than freed
     * under another thread */
  } else {
    id = c->id;
  }

  if(c)
    c->pending = 0;

  pthread_mutex_unlock(&(children.control.mutex));

  pthread_cond_broadcast(&(children.control.cond));

  if(id != -1) {
    LOGI("%s: child #%d started", __func__, id);
  } else {
    LOGW("%s: cannot start command", __func__);
  }

  goto exit;

  jni_error:
  if((*env)->ExceptionCheck(env)) {
    (*env)->ExceptionDescribe(env);
    (*env)->ExceptionClear(env);
  }

  exit:

  if(m)
    free_message(m);

  if(h)
    release_handler(h);

  if(utf)
    (*env)->ReleaseStringUTFChars(env, jhandler, utf);

  return id;
}

void kill_child(JNIEnv *env __attribute__((unused)),
                jclass clazz __attribute__((unused)), int id, int signal) {
  message *m;
  int send_error;
  struct cmd_signal_info *signal_info;
  child_node *c;

  /* same authentication gate as StartCommand/SendTo */
  if(!authenticated()) {
    LOGE("%s: not authenticated", __func__);
    return;
  }

  if(id <= CTRL_ID || id > UINT16_MAX) {
    LOGE("%s: invalid child id %d", __func__, id);
    return;
  }

  /* only signals that make sense for a child process */
  switch(signal) {
    case SIGHUP:
    case SIGINT:
    case SIGQUIT:
    case SIGKILL:
    case SIGTERM:
    case SIGUSR1:
    case SIGUSR2:
    case SIGPIPE:
    case SIGALRM:
    case SIGSTOP:
    case SIGCONT:
      break;
    default:
      LOGE("%s: refusing to send signal %d", __func__, signal);
      return;
  }

  /* the child must be one of ours */
  pthread_mutex_lock(&(children.control.mutex));
  for(c = (child_node *) children.list.head;
      c && c->id != id;
      c = (child_node *) c->next);
  pthread_mutex_unlock(&(children.control.mutex));

  if(!c) {
    LOGE("%s: child #%d not found", __func__, id);
    return;
  }

  m = create_message(get_sequence(&ctrl_seq, &ctrl_seq_lock),
                     sizeof(struct cmd_signal_info), CTRL_ID);

  if(!m) {
    LOGE("%s: cannot create messages", __func__);
    return;
  }

  signal_info = (struct cmd_signal_info *) m->data;

  signal_info->cmd_action = CMD_SIGNAL;
  signal_info->id = (uint16_t) id;
  signal_info->signal = (unsigned int) signal;

  pthread_mutex_lock(&write_lock);
  send_error = send_message(sockfd, m);
  pthread_mutex_unlock(&write_lock);

  free_message(m);

  if(send_error) {
    LOGE("%s: cannot send messages", __func__);
  }
}
