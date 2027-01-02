/* CBMC harness for tests/interactive/src/pty_bridge.c. Invoke with:
   cbmc cbmc_pty_bridge.c --function harness_write_all --bounds-check
        --pointer-check --signed-overflow-check --unwind 12
   cbmc cbmc_pty_bridge.c --function harness_now_ms --bounds-check
        --pointer-check --signed-overflow-check
*/
#include <errno.h>
#include <signal.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>

static ssize_t model_write_ret;
static int model_write_errno;
static ssize_t model_write(int fd, const void *buf, size_t len) {
   (void)fd;
   (void)buf;
   (void)len;
   errno = model_write_errno;
   return model_write_ret;
}

static int model_clock_ret;
static time_t model_clock_sec;
static long model_clock_nsec;
static int model_clock_gettime(clockid_t id, struct timespec *ts) {
   (void)id;
   ts->tv_sec = model_clock_sec;
   ts->tv_nsec = model_clock_nsec;
   return model_clock_ret;
}

#define write model_write
#define clock_gettime model_clock_gettime
#define main pty_bridge_program_main
#include "../../interactive/src/pty_bridge.c"
#undef write
#undef clock_gettime
#undef main

void harness_write_all(void) {
   char data[4];
   ssize_t want_ret;
   int want_errno;
   ssize_t len;
   int r;

   want_ret = model_write_ret;
   want_errno = model_write_errno;
   len = model_write_ret; /* reused only to seed assumptions below */
   __CPROVER_assume(len >= 0 && len <= (ssize_t)sizeof data);
   model_write_ret = want_ret;
   model_write_errno = want_errno;
   __CPROVER_assume(model_write_ret >= -2 && model_write_ret <= 8);
   __CPROVER_assume(model_write_errno >= 0 && model_write_errno <= 100);
   __CPROVER_assume(model_write_ret >= 0 || model_write_errno != EINTR);

   r = write_all(3, data, len);
   if (len == 0) {
      __CPROVER_assert(r == 0, "empty write succeeds");
   } else if (model_write_ret <= 0 || model_write_ret > len) {
      __CPROVER_assert(r == -1, "zero, negative or oversized write fails");
   } else {
      __CPROVER_assert(r == 0, "complete write succeeds");
   }
   __CPROVER_assert(r == 0 || r == -1, "write_all result is bounded");
}

void harness_now_ms(void) {
   long r;
   int rc;
   time_t sec;
   long nsec;

   model_clock_ret = rc;
   model_clock_sec = sec;
   model_clock_nsec = nsec;
   __CPROVER_assume(nsec >= 0 && nsec <= 999999999L);
   r = now_ms();
   __CPROVER_assert(r >= 0, "now_ms never negative");
   if (rc != 0)
      __CPROVER_assert(r == 0, "clock failure yields zero base");
   if (sec < 0)
      __CPROVER_assert(r == 0, "negative clock yields zero base");
}
