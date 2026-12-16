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

#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <regex.h>
#include <arpa/inet.h>
#include <stdio.h>
#include <stdlib.h>
#include <stddef.h>

#include <csploit/logger.h>
#include <csploit/message.h>
#include <csploit/str_array.h>

#include "handler.h"
#include "parse_util.h"
#include "nmap.h"
#include "common_regex.h"

handler handler_info = {
  NULL,                   // next
  2,                      // handler id
  0,                      // have_stdin
  1,                      // have_stdout
  1,                      // enabled
  NULL,                   // raw_output_parser
  &nmap_output_parser,    // output_parser
  NULL,                   // input_parser
  "tools/nmap/nmap",      // argv[0]
  NULL,                   // workdir
  "nmap"                  // handler name
};

static regex_t hop_pattern, port_pattern, xml_port_pattern, xml_os_pattern;
static int patterns_ready;

__attribute__((constructor))
static void nmap_init() {
  int ret;

  /* the old log lines passed ret for "%s" and nothing for "%d" */
  if((ret = regcomp(&hop_pattern, "^([0-9]+) +(\\.\\.\\.|\\.\\.\\. [0-9]+|--|[0-9\\.]+ m?s) +(([^ ]+) +\\()?(" IPv4_REGEX ")", REG_EXTENDED | REG_ICASE))) {
    print( ERROR, "regcomp(hop_pattern): %d, handler disabled", ret);
    handler_info.enabled = 0;
    return;
  }
  if((ret = regcomp(&port_pattern, "^Discovered open port ([0-9]+)/([a-z]+)", REG_EXTENDED | REG_ICASE))) {
    print( ERROR, "regcomp(port_pattern): %d, handler disabled", ret);
    regfree(&hop_pattern);
    handler_info.enabled = 0;
    return;
  }
  if((ret = regcomp(&xml_port_pattern, "<port protocol=\"([^\"]+)\" portid=\"([^\"]+)\"><state state=\"open\"[^>]+><service(.+(product|name)=\"([^\"]+)\")?(.+version=\"([^\"]+)\")?", REG_EXTENDED | REG_ICASE))) {
    print( ERROR, "regcomp(xml_port_pattern): %d, handler disabled", ret);
    regfree(&hop_pattern);
    regfree(&port_pattern);
    handler_info.enabled = 0;
    return;
  }
  if((ret = regcomp(&xml_os_pattern, "<osclass type=\"([^\"]+)\".+osfamily=\"([^\"]+)\".+accuracy=\"([^\"]+)\"", REG_EXTENDED | REG_ICASE))) {
    print( ERROR, "regcomp(xml_os_pattern): %d, handler disabled", ret);
    regfree(&hop_pattern);
    regfree(&port_pattern);
    regfree(&xml_port_pattern);
    handler_info.enabled = 0;
    return;
  }
  patterns_ready = 1;
}

__attribute__((destructor))
static void nmap_fini() {
  if(patterns_ready) {
    regfree(&hop_pattern);
    regfree(&port_pattern);
    regfree(&xml_port_pattern);
    regfree(&xml_os_pattern);
  }
  patterns_ready = 0;
}

/**
 * @brief search for HOP in an nmap trace scan.
 * @returns a ::message on success, NULL on error.
 */
static message *parse_nmap_hop(char *line) {
  regmatch_t pmatch[6];
  struct nmap_hop_info *hop_info;
  unsigned long tousec;
  float time;
  message *m;
  
  if(regexec(&hop_pattern, line, 6, pmatch, 0))
    return NULL;

  if(pmatch[1].rm_so < 0 || pmatch[2].rm_so < 0 || pmatch[5].rm_so < 0)
    return NULL;
  
  m = create_message(0, sizeof(struct nmap_hop_info), 0);
  if(!m) {
    print( ERROR, "cannot create messages" );
    return NULL;
  }
  
  // terminate single parts
  *(line + pmatch[1].rm_eo) = '\0';
  *(line + pmatch[2].rm_eo) = '\0';
  *(line + pmatch[5].rm_eo) = '\0';
  
  hop_info = (struct nmap_hop_info *) m->data;
  hop_info->nmap_action = HOP;

  {
    /* parse into locals first: hop/address are packed members and
     * taking their address can produce an unaligned pointer */
    uint16_t hop;
    in_addr_t address;

    if(parse_u16(line + pmatch[1].rm_so, &hop) ||
       parse_ipv4(line + pmatch[5].rm_so, &address)) {
      free_message(m);
      return NULL;
    }
    hop_info->hop = hop;
    hop_info->address = address;
  }

  if(pmatch[2].rm_eo > pmatch[2].rm_so &&
     *(line + pmatch[2].rm_eo - 1) == 's') {
    double usec;

    tousec = (pmatch[2].rm_eo - pmatch[2].rm_so >= 2 &&
              *(line + pmatch[2].rm_eo - 2) == 'm') ? 1000 : 1000000;
    if(sscanf(line + pmatch[2].rm_so, "%f", &(time)) == 1 &&
       isfinite(time) && time >= 0) {
      usec = (double) tousec * (double) time;
      hop_info->usec = usec > (double) UINT32_MAX ?
                       UINT32_MAX : (uint32_t) usec;
    }
  }

  if(pmatch[4].rm_so >= 0) {
    *(line + pmatch[4].rm_eo) = '\0';
    if(string_array_add(m, offsetof(struct nmap_hop_info, name), (line + pmatch[4].rm_so))) {
      print( ERROR, "cannot add string to message");
      free_message(m);
      m = NULL;
    }
  }
  
  return m;
}

/**
 * @brief search for discovered open ports after a SYN scan.
 * @param line the line to parse
 * @returns a ::message on success, NULL on error.
 */
static message *parse_nmap_port(char *line) {
  regmatch_t pmatch[3];
  struct nmap_port_info *port_info;
  message *m;
  
  if(regexec(&port_pattern, line, 3, pmatch, 0))
    return NULL;

  if(pmatch[1].rm_so < 0 || pmatch[2].rm_so < 0)
    return NULL;
  
  m = create_message(0, sizeof(struct nmap_port_info), 0);
  
  if(!m) {
    print( ERROR, "cannot create messages" );
    return NULL;
  }
  
  // terminate substrings
  *(line + pmatch[1].rm_eo) = '\0';
  *(line + pmatch[2].rm_eo) = '\0';
  
  port_info = (struct nmap_port_info *)m->data;
  port_info->nmap_action = PORT;

  if(parse_u16(line + pmatch[1].rm_so, &(port_info->port))) {
    free_message(m);
    return NULL;
  }
  
  if(!strncmp(line + pmatch[2].rm_so, "tcp", 4)) {
    port_info->proto = TCP;
  } else if(!strncmp(line + pmatch[2].rm_so, "udp", 4)) {
    port_info->proto = UDP;
  } else if(!strncmp(line + pmatch[2].rm_so, "icmp", 5)) {
    port_info->proto = ICMP;
  } else if(!strncmp(line + pmatch[2].rm_so, "igmp", 5)) {
    port_info->proto = IGMP;
  } else {
    port_info->proto = UNKNOWN;
  }
  
  return m;
}

/**
 * @brief search for service informations in nmap XML output.
 * @returns a ::message on success, NULL on error.
 */
static message *parse_nmap_xml_port(char *line) {
  regmatch_t pmatch[8];
  struct nmap_service_info *service_info;
  message *m;
  
  if(regexec(&xml_port_pattern, line, 8, pmatch, 0))
    return NULL;

  if(pmatch[1].rm_so < 0 || pmatch[2].rm_so < 0)
    return NULL;

  /* never log the raw XML line: service/version banners come from
   * the network */
  m = create_message(0, sizeof(struct nmap_service_info), 0);

  if(!m) {
    print( ERROR, "cannot create messages" );
    return NULL;
  }
  
  service_info = (struct nmap_service_info *) m->data;
  
  // terminate parts
  *(line + pmatch[1].rm_eo) = '\0';
  *(line + pmatch[2].rm_eo) = '\0';
  if(pmatch[5].rm_so >= 0)
    *(line + pmatch[5].rm_eo) = '\0';
  if(pmatch[7].rm_so >= 0)
    *(line + pmatch[7].rm_eo) = '\0';

  if(!strncmp(line + pmatch[1].rm_so, "tcp", 4)) {
    service_info->proto = TCP;
  } else if(!strncmp(line + pmatch[1].rm_so, "udp", 4)) {
    service_info->proto = UDP;
  } else if(!strncmp(line + pmatch[1].rm_so, "icmp", 5)) {
    service_info->proto = ICMP;
  } else if(!strncmp(line + pmatch[1].rm_so, "igmp", 5)) {
    service_info->proto = IGMP;
  } else {
    service_info->proto = UNKNOWN;
  }
  
  if(parse_u16(line + pmatch[2].rm_so, &(service_info->port)))
    goto error;

  if(pmatch[5].rm_so >= 0) {

    service_info->nmap_action = SERVICE;
    if(string_array_add(m, offsetof(struct nmap_service_info, service), (line + pmatch[5].rm_so)) ||
      (pmatch[7].rm_so >= 0 && string_array_add(m, offsetof(struct nmap_service_info, service), (line + pmatch[7].rm_so)))) {
      print( ERROR, "cannot add string to message");
      goto error;
    }
  } else {
    service_info->nmap_action = PORT;
  }
  
  return m;
  
  error:
  free_message(m);
  return NULL;
}

/**
 * @brief search for os info in nmap xml output
 * @param line the line to scan
 * @returns a ::message to send or NULL if not found.
 */
static message *parse_nmap_xml_os(char *line) {
  regmatch_t pmatch[4];
  struct nmap_os_info *os_info;
  message *m;
  
  if(regexec(&xml_os_pattern, line, 4, pmatch, 0))
    return NULL;

  if(pmatch[1].rm_so < 0 || pmatch[2].rm_so < 0 || pmatch[3].rm_so < 0)
    return NULL;
  
  m = create_message(0, sizeof(struct nmap_os_info), 0);
  
  if(!m) {
    print( ERROR, "cannot create messages" );
    return NULL;
  }
  
  // terminate strings
  *(line + pmatch[1].rm_eo) = '\0';
  *(line + pmatch[2].rm_eo) = '\0';
  *(line + pmatch[3].rm_eo) = '\0';
  
  os_info = (struct nmap_os_info*) m->data;
  
  os_info->nmap_action = OS;

  if(parse_u8(line + pmatch[3].rm_so, &(os_info->accuracy)) ||
     os_info->accuracy > 100) {
    free_message(m);
    return NULL;
  }
  if(string_array_add(m, offsetof(struct nmap_os_info, os), line + pmatch[2].rm_so) ||
      string_array_add(m, offsetof(struct nmap_os_info, os), line + pmatch[1].rm_so)) {
    print( ERROR, "cannot add string to message");
    free_message(m);
    return NULL;
  }
  return m;
}

/**
 * @brief function that call all nmap output parsers on @p line
 * @param line the line to parse
 * @returns a message to send or NULL
 */
message *nmap_output_parser(char *line) {
  static message *(*parsers[4])(char *) = {
    &parse_nmap_hop,
    &parse_nmap_port,
    &parse_nmap_xml_port,
    &parse_nmap_xml_os
  };
  message *m;
  register int i;
    
  if(!patterns_ready || !handler_line_ok(line)) {
    return NULL;
  }
  
  for(m=NULL,i=0;i <4 && !m;i++) {
    m = (*parsers[i])(line);
  }
  
  return m;
}
