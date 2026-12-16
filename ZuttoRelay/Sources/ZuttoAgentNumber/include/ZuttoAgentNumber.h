//
//  ZuttoAgentNumber.h
//  zutto-session
//

#pragma once

/// Zutto Agent's build number the program was built with (`CURRENT_PROJECT_VERSION`
/// of the `Zutto Agent` target), which `build.sh` hands the Linux build, or 0 for a
/// build that was handed none, as Xcode's.
long zutto_agent_number(void);

/// Zutto's version the program was built with (the project's `MARKETING_VERSION`),
/// which `build.sh` hands the Linux build, or an empty text for a build that was
/// handed none.
const char *zutto_agent_version(void);
