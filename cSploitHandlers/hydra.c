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
 */

#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <regex.h>
#include <arpa/inet.h>
#include <stdio.h>
#include <stdlib.h>
#include <stddef.h>
#include <math.h>

#include <csploit/message.h>
#include <csploit/str_array.h>
#include <csploit/logger.h>

#include "handler.h"
#include "parse_util.h"
#include "hydra.h"

handler handler_info = {
  NULL,                   // next
  4,                      // handler id
  0,                      // have_stdin
  1,                      // have_stdout
  1,                      // enabled
  NULL,                   // raw_output_parser
  &hydra_output_parser,   // output_parser
  NULL,                   // input_parser
  "tools/hydra/hydra",    // argv[0]
  NULL,                   // workdir
  "hydra"                 // handler name
};

static regex_t status_pattern, alert_pattern, login_pattern;
static int patterns_ready;

__attribute__((constructor))
static void hydra_init() {
  int ret;

  if((ret = regcomp(&status_pattern, "^\\[STATUS\\] [0-9,]+ tries/min, ([0-9]+) tries in ([0-9]{2}):([0-9]{2})h, ([0-9]+) todo in ([0-9]{2}):([0-9]{2})h", REG_EXTENDED))) {
    print( ERROR, "regcomp(status_pattern): %d, handler disabled", ret);
    handler_info.enabled = 0;
    return;
  }
  if((ret = regcomp(&alert_pattern, "^\\[(ERROR|WARNING)\\] ", REG_EXTENDED | REG_ICASE))) {
    print( ERROR, "regcomp(alert_pattern): %d, handler disabled", ret);
    regfree(&status_pattern);
    handler_info.enabled = 0;
    return;
  }
  if((ret = regcomp(&login_pattern, "^\\[([0-9]+)\\]\\[[^]]+\\] (host: ([^ ]+)( +|$))?(login: ([^ ]+)( +|$))?(password: ([^ ]+)( +|$))?", REG_EXTENDED))) {
    print( ERROR, "regcomp(login_pattern): %d, handler disabled", ret);
    regfree(&status_pattern);
    regfree(&alert_pattern);
    handler_info.enabled = 0;
    return;
  }
  patterns_ready = 1;
}

__attribute__((destructor))
static void hydra_fini() {
  if(patterns_ready) {
    regfree(&status_pattern);
    regfree(&alert_pattern);
    regfree(&login_pattern);
  }
  patterns_ready = 0;
}

/**
 * @brief parse hydra status message
 * @returns a ::message on success, NULL on error.
 */
static message *parse_hydra_status(char *line) {
  regmatch_t pmatch[7];
  struct hydra_attempts_info *status_info;
  message *m;
  
  if(regexec(&status_pattern, line, 7, pmatch, 0))
    return NULL;

  if(pmatch[1].rm_so < 0 || pmatch[2].rm_so < 0 || pmatch[3].rm_so < 0 ||
     pmatch[4].rm_so < 0 || pmatch[5].rm_so < 0 || pmatch[6].rm_so < 0)
    return NULL;
  
  m = create_message(0, sizeof(struct hydra_attempts_info), 0);
  if(!m) {
    print( ERROR, "cannot create messages");
    return NULL;
  }
  
  // terminate parts
  *(line + pmatch[1].rm_eo) = '\0';
  *(line + pmatch[2].rm_eo) = '\0';
  *(line + pmatch[3].rm_eo) = '\0';
  *(line + pmatch[4].rm_eo) = '\0';
  *(line + pmatch[5].rm_eo) = '\0';
  *(line + pmatch[6].rm_eo) = '\0';
  
  
  status_info = (struct hydra_attempts_info *) m->data;
  status_info->hydra_action = HYDRA_ATTEMPTS;

  {
    unsigned long sent, left, eh, em, th, tm;

    if(parse_ulong(line + pmatch[1].rm_so, &sent) ||
       parse_ulong(line + pmatch[4].rm_so, &left) ||
       parse_ulong(line + pmatch[2].rm_so, &eh) ||
       parse_ulong(line + pmatch[3].rm_so, &em) ||
       parse_ulong(line + pmatch[5].rm_so, &th) ||
       parse_ulong(line + pmatch[6].rm_so, &tm) ||
       eh > 100000 || th > 100000 || em > 59 || tm > 59) {
      free_message(m);
      return NULL;
    }

    status_info->sent = sent;
    status_info->left = left;
    status_info->elapsed = (unsigned int) (eh * 60 + em);
    status_info->eta = (unsigned int) (th * 60 + tm);
  }

  return m;
}

/**
 * @brief search for an error or warning message in hydra output
 * @param line the line to parse
 * @returns a ::message on success, NULL on error.
 */
static message *parse_hydra_alert(char *line) {
  regmatch_t pmatch[1];
  struct hydra_warning_info *alert_info;  // warning and error info differ only by hydra_action
  message *m;
  size_t len;
  
  if(regexec(&alert_pattern, line, 1, pmatch, 0))
    return NULL;
  
  len = strlen(line + pmatch[0].rm_eo);
  
  m = create_message(0, sizeof(struct hydra_warning_info) + len + 1, 0);
  
  if(!m) {
    print( ERROR, "cannot craete messages");
    return NULL;
  }
  
  alert_info = (struct hydra_warning_info *) m->data;
  
  if(line[1] == 'E' || line[1] == 'e') // ERROR (pattern is case-insensitive)
    alert_info->hydra_action = HYDRA_ERROR;
  else
    alert_info->hydra_action = HYDRA_WARNING;
  
  memcpy(alert_info->text, line + pmatch[0].rm_eo, len);
  *(alert_info->text + len) = '\0';
  
  return m;
}

/**
 * @brief search for login in hydra output
 * @param line the line to parse
 * @returns a ::message on success, NULL on error.
 */
static message *parse_hydra_login(char *line) {
  regmatch_t pmatch[11];
  struct hydra_login_info *login_info;
  message *m;
  
  if(regexec(&login_pattern, line, 11, pmatch, 0))
    return NULL;

  if(pmatch[1].rm_so < 0)
    return NULL;

  m = create_message(0, sizeof(struct hydra_login_info), 0);
  
  if(!m) {
    print( ERROR, "cannot create messages");
    return NULL;
  }

  *(line + pmatch[1].rm_eo) = '\0';

  login_info = (struct hydra_login_info *)m->data;
  login_info->hydra_action = HYDRA_LOGIN;
  login_info->contents = 0;

  if(parse_u16(line + pmatch[1].rm_so, &(login_info->port))) {
    free_message(m);
    return NULL;
  }

  if(pmatch[3].rm_so >= 0) {
    *(line + pmatch[3].rm_eo) = '\0';

    /* group 3 is already the host value ("host: " is group 2): the old
     * +6 offset skipped into the address and corrupted it.  Only flag
     * HAVE_ADDRESS when it really parses as an IPv4 address; the
     * captured credentials are still reported either way. */
    if(!parse_ipv4(line + pmatch[3].rm_so, &(login_info->address)))
      login_info->contents |= HAVE_ADDRESS;
  }
  
  if(pmatch[6].rm_so >= 0) {
    *(line + pmatch[6].rm_eo) = '\0';

    login_info->contents |= HAVE_LOGIN;
    if(string_array_add(m, offsetof(struct hydra_login_info, data), line + pmatch[6].rm_so)) {
      print( ERROR, "cannot add string to message");
      goto error;
    }
  }
  
  if(pmatch[9].rm_so >= 0) {
    *(line + pmatch[9].rm_eo) = '\0';

    login_info->contents |= HAVE_PASSWORD;
    if(string_array_add(m, offsetof(struct hydra_login_info, data), line + pmatch[9].rm_so)) {
      print( ERROR, "cannot add string to message");
      goto error;
    }
  }
  
  return m;
  
  error:
  free_message(m);
  return NULL;
}

/**
 * @brief function that call all hydra output parsers on @p line
 * @param line the line to parse
 * @returns a message to send or NULL
 */
message *hydra_output_parser(char *line) {
  static message *(*parsers[3])(char *) = {
    &parse_hydra_status,
    &parse_hydra_alert,
    &parse_hydra_login
  };
  message *m;
  register int i;
    
  if(!patterns_ready || !handler_line_ok(line)) {
    return NULL;
  }
  
  for(m=NULL,i=0;i <3 && !m;i++) {
    m = (*parsers[i])(line);
  }
  
  return m;
}
