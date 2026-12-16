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
#include <stddef.h>
#include <string.h>

#include <csploit/control_messages.h>
#include <csploit/message.h>
#include <csploit/control.h>
#include <csploit/sequence.h>
#include <csploit/str_array.h>

#include "command.h"
#include "validate.h"
#include "auth_protocol.h"
#include "sha256.h"
#include "log.h"
#include "connection.h"
#include "controller.h"


#include "auth.h"

struct login_data logged;

/*
 * Pending login secret, held only between Login() and the daemon's
 * AUTH_CHALLENGE.  Guarded by its own mutex because the challenge is
 * answered from the reader thread while Login() waits on logged.control.
 * Zeroed as soon as the response is sent (or the login ends).
 */
static pthread_mutex_t pending_lock = PTHREAD_MUTEX_INITIALIZER;
static unsigned char pending_secret[AUTH_SECRET_LEN];
static char pending_user[AUTH_USERNAME_MAX + 1];
static int pending_secret_set;
static int pending_responded;

static void clear_pending_secret(void) {
  pthread_mutex_lock(&pending_lock);
  csploit_secure_zero(pending_secret, sizeof(pending_secret));
  memset(pending_user, 0, sizeof(pending_user));
  pending_secret_set = 0;
  pthread_mutex_unlock(&pending_lock);
}

static int hex_value(char c) {
  if(c >= '0' && c <= '9') return c - '0';
  if(c >= 'a' && c <= 'f') return c - 'a' + 10;
  if(c >= 'A' && c <= 'F') return c - 'A' + 10;
  return -1;
}

/**
 * @brief login to cSploitd (auth protocol v2, challenge-response)
 * @param jusername the username ("android")
 * @param jsecret_hex per-installation secret: exactly 64 hex chars
 *        (32 bytes), the same secret Java wrote to the daemon "users"
 *        file as "android:<64hex>".  It is never sent over the socket;
 *        only HMAC-SHA256(secret, domain||0||username||0||nonce) is,
 *        in answer to the daemon's fresh 32-byte nonce.
 * @returns true on success, false on error.
 *
 * Java signature (unchanged name/shape, new semantics for arg 2):
 *   native static boolean Login(String username, String secretHex);
 */
jboolean jlogin(JNIEnv *env, jclass clazz, jstring jusername, jstring jsecret_hex) {
  struct auth_info *auth_info;
  message *m;
  char *username, *secret_hex;
  char auth_ok;
  size_t i, user_len;

  (void) clazz;
  pthread_mutex_lock(&logged.control.mutex);
  auth_ok = logged.status == LOGIN_OK;
  pthread_mutex_unlock(&logged.control.mutex);

  if(auth_ok) {
    LOGI("%s: already logged in", __func__);
    return JNI_TRUE;
  }

  auth_ok = 0;
  m = NULL;
  username = NULL;
  secret_hex = NULL;

  if(!env || !jusername || !jsecret_hex)
    return JNI_FALSE;

  username = (char *) (*env)->GetStringUTFChars(env, jusername, NULL);
  if(!username) goto jni_error;

  secret_hex = (char *) (*env)->GetStringUTFChars(env, jsecret_hex, NULL);
  if(!secret_hex) goto jni_error;

  user_len = strlen(username);
  if(!user_len || user_len > AUTH_USERNAME_MAX ||
     strlen(secret_hex) != AUTH_SECRET_HEX_LEN) {
    LOGE("%s: username or secretHex has invalid length "
         "(secretHex must be %d hex chars)", __func__, AUTH_SECRET_HEX_LEN);
    goto exit;
  }

  /* stash the decoded secret for the reader thread's challenge reply */
  pthread_mutex_lock(&pending_lock);
  csploit_secure_zero(pending_secret, sizeof(pending_secret));
  memset(pending_user, 0, sizeof(pending_user));
  memcpy(pending_user, username, user_len);
  pending_secret_set = 0;
  pending_responded = 0;
  for(i = 0; i < AUTH_SECRET_LEN; i++) {
    int hi = hex_value(secret_hex[2 * i]);
    int lo = hex_value(secret_hex[2 * i + 1]);
    if(hi < 0 || lo < 0) {
      pthread_mutex_unlock(&pending_lock);
      LOGE("%s: secretHex is not hex", __func__);
      goto exit;
    }
    pending_secret[i] = (unsigned char) ((hi << 4) | lo);
  }
  pending_secret_set = 1;
  pthread_mutex_unlock(&pending_lock);

  m = create_message(get_sequence(&ctrl_seq, &ctrl_seq_lock),
                     sizeof(struct auth_info), CTRL_ID);
  if(!m) {
    LOGE("%s: cannot create message", __func__);
    goto exit;
  }

  auth_info = (struct auth_info *) m->data;
  auth_info->auth_code = AUTH;

  /* AUTH carries the username only: no secret, no replayable hash */
  if(string_array_add(m, offsetof(struct auth_info, data), username)) {
    LOGE("%s: cannot append string to message", __func__);
    goto exit;
  }

  pthread_mutex_lock(&logged.control.mutex);
  logged.status = LOGIN_WAIT;
  pthread_mutex_unlock(&logged.control.mutex);

  pthread_mutex_lock(&write_lock);
  if(send_message(sockfd, m)) {
    pthread_mutex_unlock(&write_lock);
    LOGE("%s: cannot send message", __func__);
    pthread_mutex_lock(&logged.control.mutex);
    logged.status = LOGIN_FAIL;
    pthread_mutex_unlock(&logged.control.mutex);
    goto exit;
  }
  pthread_mutex_unlock(&write_lock);

  pthread_mutex_lock(&logged.control.mutex);
  while(logged.status == LOGIN_WAIT && logged.control.active) {
    /* the daemon delays failed logins by a few seconds; 15s is ample
     * and keeps a silent daemon from hanging the Java thread forever */
    if(control_wait_timeout(&(logged.control), 15) == ETIMEDOUT) {
      LOGE("%s: timed out waiting for authentication", __func__);
      logged.status = LOGIN_FAIL;
      break;
    }
  }
  auth_ok = logged.status == LOGIN_OK;
  pthread_mutex_unlock(&logged.control.mutex);

  goto exit;

  jni_error:
  if((*env)->ExceptionCheck(env)) {
    (*env)->ExceptionDescribe(env);
    (*env)->ExceptionClear(env);
  }

  exit:
  clear_pending_secret();
  if(m)
    free_message(m);
  if(username)
    (*env)->ReleaseStringUTFChars(env, jusername, username);
  if(secret_hex)
    (*env)->ReleaseStringUTFChars(env, jsecret_hex, secret_hex);

  return auth_ok ? JNI_TRUE : JNI_FALSE;
}

/**
 * @brief answer an AUTH_CHALLENGE from the daemon (reader thread)
 * @returns 0 on success, -1 on error.
 */
int on_auth_challenge(message *m) {
  struct auth_challenge_info *challenge;
  struct auth_response_info *response;
  unsigned char secret[AUTH_SECRET_LEN];
  unsigned char prefix[sizeof(AUTH_DOMAIN) + AUTH_USERNAME_MAX + 1];
  size_t prefix_len;
  message *reply;
  int ret = -1;

  if(!message_has_size(m, sizeof(struct auth_challenge_info)) ||
     m->head.size != sizeof(struct auth_challenge_info)) {
    LOGE("%s: malformed AUTH_CHALLENGE", __func__);
    goto fail;
  }
  challenge = (struct auth_challenge_info *) m->data;

  pthread_mutex_lock(&pending_lock);
  if(!pending_secret_set || pending_responded) {
    pthread_mutex_unlock(&pending_lock);
    LOGE("%s: unexpected AUTH_CHALLENGE", __func__);
    goto fail;
  }
  memcpy(secret, pending_secret, sizeof(secret));
  memcpy(prefix, AUTH_DOMAIN, sizeof(AUTH_DOMAIN)); /* includes NUL */
  prefix_len = sizeof(AUTH_DOMAIN);
  memcpy(prefix + prefix_len, pending_user, strlen(pending_user) + 1);
  prefix_len += strlen(pending_user) + 1;
  pending_responded = 1;
  csploit_secure_zero(pending_secret, sizeof(pending_secret));
  pending_secret_set = 0;
  pthread_mutex_unlock(&pending_lock);

  reply = create_message(get_sequence(&ctrl_seq, &ctrl_seq_lock),
                         sizeof(struct auth_response_info), CTRL_ID);
  if(!reply) {
    LOGE("%s: cannot create message", __func__);
    csploit_secure_zero(secret, sizeof(secret));
    goto fail;
  }
  response = (struct auth_response_info *) reply->data;
  response->auth_code = (char) AUTH_RESPONSE;
  csploit_hmac_sha256(secret, AUTH_SECRET_LEN,
                      prefix, prefix_len,
                      challenge->nonce, AUTH_NONCE_LEN,
                      NULL, 0,
                      response->mac);
  csploit_secure_zero(secret, sizeof(secret));

  pthread_mutex_lock(&write_lock);
  ret = send_message(sockfd, reply);
  pthread_mutex_unlock(&write_lock);
  free_message(reply);

  if(ret)
    LOGE("%s: cannot send AUTH_RESPONSE", __func__);
  else
    return 0;

  fail:
  pthread_mutex_lock(&logged.control.mutex);
  if(logged.status == LOGIN_WAIT)
    logged.status = LOGIN_FAIL;
  pthread_mutex_unlock(&logged.control.mutex);
  pthread_cond_broadcast(&(logged.control.cond));
  return -1;
}

/**
 * @brief try to find and terminate the task that triggered this AUTH_FAIL
 * 
 * if we received AUTH_FAIL and we are not trying to login, 
 * some task has sent control data without checking login status.
 * this is a bug.
 */
void on_unexcpected_auth_fail() {
  LOGE("%s: received unexcpected AUTH_FAIL", __func__);
}

int on_auth_status(message *m) {
  struct auth_status_info *status_info;
  enum login_status previous_status;

  if(!message_has_size(m, sizeof(struct auth_status_info)))
    return -1;

  status_info = (struct auth_status_info *) m->data;

  if(status_info->auth_code != AUTH_OK &&
     status_info->auth_code != AUTH_FAIL) {
    LOGW("%s: unknown auth code: %02hhX", __func__, status_info->auth_code);
    return -1;
  }
  
  pthread_mutex_lock(&pending_lock);
  {
    int responded = pending_responded;
    pending_responded = 0;
    /* a daemon that says AUTH_OK without challenging us is not the
     * daemon we expect (or is the old replayable-hash protocol) */
    if(status_info->auth_code == AUTH_OK && !responded) {
      LOGE("%s: AUTH_OK without challenge, refusing", __func__);
      status_info->auth_code = AUTH_FAIL;
    }
  }
  pthread_mutex_unlock(&pending_lock);

  pthread_mutex_lock(&(logged.control.mutex));
  previous_status = logged.status;
  if(status_info->auth_code == AUTH_OK) {
    logged.status = LOGIN_OK;
  } else {
    logged.status = LOGIN_FAIL;
  }
  pthread_mutex_unlock(&(logged.control.mutex));
  
  pthread_cond_broadcast(&(logged.control.cond));
  
  if(status_info->auth_code != AUTH_OK && previous_status != LOGIN_WAIT) {
    on_unexcpected_auth_fail();
  }
  
  return 0;
}

/**
 * @brief check if we are authenticated into the server
 * @returns 1 if logged in, 0 if not.
 */
int authenticated() {
  register int ret;
  
  pthread_mutex_lock(&(logged.control.mutex));
  if (logged.control.active && logged.status == LOGIN_OK)
    ret = 1;
  else
    ret = 0;
  pthread_mutex_unlock(&(logged.control.mutex));
  
  return ret;
}

jboolean is_authenticated(JNIEnv *env _U_, jclass clazz _U_) {
  return (authenticated() ? JNI_TRUE : JNI_FALSE);
}

/**
 * @brief reset and enable auth data.
 */
void auth_on_connect() {
  pthread_mutex_lock(&(logged.control.mutex));
  logged.control.active = 1;
  logged.status = LOGIN_FAIL;
  pthread_mutex_unlock(&(logged.control.mutex));
}

/**
 * @brief reset and disable auth data.
 */
void auth_on_disconnect() {
  clear_pending_secret();
  pthread_mutex_lock(&pending_lock);
  pending_responded = 0;
  pthread_mutex_unlock(&pending_lock);
  pthread_mutex_lock(&(logged.control.mutex));
  logged.control.active = 0;
  logged.status = LOGIN_FAIL;
  pthread_mutex_unlock(&(logged.control.mutex));
  pthread_cond_broadcast(&(logged.control.cond));
}
