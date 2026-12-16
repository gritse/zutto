//
//  ZuttoAgentNumber.c
//  zutto-session
//

#include "ZuttoAgentNumber.h"

// `ZUTTO_AGENT_NUMBER` and `ZUTTO_AGENT_VERSION` are defined by the package's manifest
// from the environment `build.sh` sets, which refuses a missing or zero number and a
// missing version. The version is a word of digits and dots, made a text here.

#define ZUTTO_TEXT(word) #word
#define ZUTTO_TEXT_OF(word) ZUTTO_TEXT(word)

long zutto_agent_number(void) {
#ifdef ZUTTO_AGENT_NUMBER
    return ZUTTO_AGENT_NUMBER;
#else
    return 0;
#endif
}

const char *zutto_agent_version(void) {
#ifdef ZUTTO_AGENT_VERSION
    return ZUTTO_TEXT_OF(ZUTTO_AGENT_VERSION);
#else
    return "";
#endif
}
