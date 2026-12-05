// The static Linux SDK's musl comes without <linux/fs.h>, which Swift Testing includes
// on Linux for one constant: the ioctl that clones a file, used when a test attaches
// one. `build.sh` puts this folder on the include path of the tests' build alone.
#include <sys/ioctl.h>

#ifndef FICLONE
#define FICLONE _IOW(0x94, 9, int)
#endif
