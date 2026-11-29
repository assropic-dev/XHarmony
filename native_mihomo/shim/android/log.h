#ifndef _OHOS_ANDROID_LOG_SHIM_H_
#define _OHOS_ANDROID_LOG_SHIM_H_
#include <stdarg.h>
#include <stdio.h>

enum {
    ANDROID_LOG_UNKNOWN = 0,
    ANDROID_LOG_DEFAULT,
    ANDROID_LOG_VERBOSE,
    ANDROID_LOG_DEBUG,
    ANDROID_LOG_INFO,
    ANDROID_LOG_WARN,
    ANDROID_LOG_ERROR,
    ANDROID_LOG_FATAL,
    ANDROID_LOG_SILENT
};

static inline int __android_log_vprint(int prio, const char* tag, const char* fmt, va_list ap) {
    (void)prio;
    (void)tag;
    (void)fmt;
    (void)ap;
    return 0;
}

static inline int __android_log_write(int prio, const char* tag, const char* text) {
    (void)prio;
    (void)tag;
    (void)text;
    return 0;
}

static inline int __android_log_print(int prio, const char* tag, const char* fmt, ...) {
    (void)prio;
    (void)tag;
    (void)fmt;
    return 0;
}
#endif
