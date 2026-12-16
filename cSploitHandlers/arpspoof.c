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

#include <string.h>
#include <regex.h>

#include <csploit/message.h>
#include <csploit/logger.h>

#include "handler.h"
#include "parse_util.h"
#include "arpspoof.h"


handler handler_info = {
  NULL,                       // next
  5,                          // handler id
  0,                          // have_stdin
  1,                          // have_stdout
  1,                          // enabled
  NULL,                       // raw_output_parser
  &arpspoof_output_parser,    // output_parser
  NULL,                       // input_parser
  "tools/arpspoof/arpspoof",  // argv[0]
  NULL,                       // workdir
  "arpspoof"                  // handler name
};

static regex_t error_pattern;
static int error_pattern_ready;

__attribute__((constructor))
static void arpspoof_init() {
  int ret;

  if((ret = regcomp(&error_pattern, "^\\[ERROR\\] ", REG_ICASE))) {
    /* abort this handler: never regexec() an uncompiled pattern */
    print(ERROR, "regcomp(error_pattern): %d, handler disabled", ret);
    handler_info.enabled = 0;
    return;
  }
  error_pattern_ready = 1;
}

__attribute__((destructor))
static void arpspoof_fini() {
  if(error_pattern_ready)
    regfree(&error_pattern);
  error_pattern_ready = 0;
}

/**
 * @brief search for error messages and report them back if present
 * @param line the line to parse
 * @returns a message to send or NULL
 */
message *arpspoof_output_parser(char *line) {
  message *m;
  size_t len;
  
  if(!error_pattern_ready || !handler_line_ok(line))
    return NULL;

  len = strlen(line);

  m = NULL;

  if(regexec(&error_pattern, line, 0, NULL, 0))
    return NULL;
  
  // isn't so readable, but is faster
  
  m = create_message(0, (len - 6), 0);
  
  if(!m) {
    print(ERROR, "cannot create messages");
    return NULL;
  }
  
  m->data[0] = ARPSPOOF_ERROR;
  memcpy(m->data + 1, line + 8, len - 7);
  
  return m;
}
