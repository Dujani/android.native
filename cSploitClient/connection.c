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

#define _GNU_SOURCE
#include <jni.h>
#include <string.h>
#include <errno.h>
#include <sys/types.h>
#include <sys/stat.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <pthread.h>
#include <fcntl.h>

#include <csploit/control.h>

#include "log.h"
#include "reader.h"
#include "notifier.h"
#include "handler.h"
#include "auth.h"
#include "child.h"
#include "command.h"

#include "connection.h"

int sockfd = -1;
char connected = 0;
pthread_mutex_t write_lock = PTHREAD_MUTEX_INITIALIZER;

void on_connect() {
  auth_on_connect();
}

void on_disconnect(JNIEnv *env) {
  auth_on_disconnect();
  cmd_on_disconnect();
  notifier_on_disconnect(env);
  
  free_all_childs();
  unload_handlers();
}

/**
 * @brief connect to a cSploitd UNIX socket
 * @param jsocket_path path to the UNIX socket
 * @returns true on success, false on error.
 */
jboolean connect_unix(JNIEnv *env, jclass clazz _U_, jstring jsocket_path) {
  const char *socket_path;
  jboolean ret;
  struct sockaddr_un addr;
  
  socket_path = NULL;

  if(!env || !jsocket_path)
    return JNI_FALSE;

  if(connected)
    disconnect_unix(env, clazz);

  sockfd=-1;
  ret = JNI_FALSE;

  socket_path = (*env)->GetStringUTFChars(env, jsocket_path, NULL);
  
  if(!socket_path) goto jni_error;
  
  /* the daemon socket lives in the app-private core dir; a relative
   * path would depend on the process cwd, refuse it */
  if(socket_path[0] != '/') {
    LOGE("%s: socket path must be absolute", __func__);
    goto cleanup;
  }

#ifdef SOCK_CLOEXEC
  sockfd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
#else
  sockfd = socket(AF_UNIX, SOCK_STREAM, 0);
  if(sockfd >= 0)
    fcntl(sockfd, F_SETFD, FD_CLOEXEC);
#endif
  
  if(sockfd<0) {
    LOGE("%s: socket: %s", __func__, strerror(errno));
    goto cleanup; // nothing to close
  }
  
  /* reject instead of silently truncating to a different socket */
  if(strlen(socket_path) >= sizeof(addr.sun_path)) {
    LOGE("%s: socket path too long", __func__);
    goto error;
  }

  memset(&addr, 0, sizeof(struct sockaddr_un));
  addr.sun_family = AF_UNIX;
  strcpy(addr.sun_path, socket_path);

  {
    /* a stuck daemon must not block send_message() forever; reads stay
     * blocking because the connection is idle most of the time */
    struct timeval send_timeout = { 10, 0 };
    setsockopt(sockfd, SOL_SOCKET, SO_SNDTIMEO,
               &send_timeout, sizeof(send_timeout));
  }
  
  if(connect(sockfd, (struct sockaddr *) &addr, sizeof(addr))) {
    LOGE("%s: connect: %s", __func__, strerror(errno));
    goto error;
  }

  {
    /* The peer must be the root daemon.  Anything else squatting on
     * the socket path (another app, a stale fake) is refused before
     * we send it a username or answer its challenge: answering would
     * hand it a valid HMAC for its chosen nonce. */
    struct ucred cred;
    socklen_t cred_len = sizeof(cred);
    cred.uid = (uid_t) -1;
    if(getsockopt(sockfd, SOL_SOCKET, SO_PEERCRED, &cred, &cred_len) ||
       cred_len != sizeof(cred) || cred.uid != 0) {
      LOGE("%s: daemon peer uid is %d, expected 0; refusing",
           __func__, (int) cred.uid);
      goto error;
    }
  }
  
  if(start_reader()) {
    LOGE("%s: cannot start reader", __func__);
    goto error;
  }
  
  if(start_notifier()) {
    LOGE("%s: cannot start notifier", __func__);
    goto error;
  }
  
  connected = 1;
  
  on_connect();
  
  ret = JNI_TRUE;
  
  goto cleanup;
  
  jni_error:
  
  if((*env)->ExceptionCheck(env)) {
    (*env)->ExceptionDescribe(env);
    (*env)->ExceptionClear(env);
  }
  
  error:

  stop_notifier();

  if(sockfd >= 0)
    shutdown(sockfd, SHUT_WR);

  stop_reader();

  if(sockfd >= 0)
    close(sockfd);
  sockfd = -1;
  
  cleanup:
  
  if(socket_path)
    (*env)->ReleaseStringUTFChars(env, jsocket_path, socket_path);
  
  return ret;
}

/**
 * @brief check if we are connected to a UNIX socket
 * @returns true if already connected, false if not.
 */
jboolean is_unix_connected(JNIEnv *env _U_, jclass clazz _U_) {
  return (connected ? JNI_TRUE : JNI_FALSE);
}

/**
 * @brief disconnect from UNIX socket
 */
void disconnect_unix(JNIEnv *env, jclass clazz _U_) {
  
  if(!connected)
    return;
  
  stop_notifier();

  pthread_mutex_lock(&write_lock);
  if(sockfd >= 0)
    shutdown(sockfd, SHUT_RDWR);
  pthread_mutex_unlock(&write_lock);

  stop_reader();

  if(sockfd >= 0)
    close(sockfd);
  sockfd = -1;
  
  connected = 0;
  
  on_disconnect(env);
}
