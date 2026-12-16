//
//  ZuttoAgentNumber.c
//  zutto-session
//

#include "ZuttoAgentNumber.h"

// `ZUTTO_AGENT_NUMBER` is defined by the package's manifest from the environment
// `build.sh` sets, which refuses a missing or zero number.

long zutto_agent_number(void) {
#ifdef ZUTTO_AGENT_NUMBER
    return ZUTTO_AGENT_NUMBER;
#else
    return 0;
#endif
}
