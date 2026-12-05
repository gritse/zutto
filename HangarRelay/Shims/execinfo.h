// musl has no backtrace(), which Swift Testing calls on Linux to say where an issue
// was recorded from. This one finds no frames: an issue is still reported with its
// source line. `build.sh` puts this folder on the include path of the tests' build
// alone.
static inline int backtrace(void **buffer, int size) {
    (void)buffer;
    (void)size;
    return 0;
}
