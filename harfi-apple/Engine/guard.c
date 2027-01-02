#include "guard.h"
#include <execinfo.h>
#include <fcntl.h>
#include <mach-o/dyld.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static char g_path[1024], g_head[256];
static const char *volatile g_step = "start";

static void put(int fd, const char *s) { (void)!write(fd, s, strlen(s)); }

static void on_signal(int sig) {
    signal(sig, SIG_DFL);
    int fd = open(g_path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd >= 0) {
        char n[3] = {(char)('0' + sig / 10), (char)('0' + sig % 10), 0};
        put(fd, g_head); put(fd, "signal "); put(fd, n);
        put(fd, "\nstep "); put(fd, g_step); put(fd, "\n");
        void *f[40];
        int c = backtrace(f, 40);
        backtrace_symbols_fd(f, c, fd);
        close(fd);
    }
    raise(sig);
}

void hf_guard(const char *path, const char *version) {
    strlcpy(g_path, path, sizeof g_path);
    snprintf(g_head, sizeof g_head, "%s base %p\n", version, (const void *)_dyld_get_image_header(0));
    void *warm[2]; backtrace(warm, 2);   // يحمّل المكتبة قبل الحاجة لها
    int s[] = {SIGTRAP, SIGILL, SIGABRT, SIGSEGV, SIGBUS, SIGFPE};
    for (int i = 0; i < 6; i++) signal(s[i], on_signal);
}
void hf_mark(const char *step) { g_step = step; }
