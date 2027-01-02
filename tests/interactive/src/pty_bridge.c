/* pty_bridge: run a program on a real pseudo-terminal and relay its I/O to
   the current stdin/stdout. GNAT.Expect itself only pipes stdio, which leaves
   the child without a tty (isatty false, TIOCGWINSZ fails). The driver spawns
   this bridge through GNAT.Expect, so the subject sees a 24x80 tty while the
   driver stays headless. */

#define _XOPEN_SOURCE 600 /* NOLINT(bugprone-reserved-identifier, cert-dcl37-c, cert-dcl51-cpp) */
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>

static volatile sig_atomic_t child_pid = -1;
static volatile sig_atomic_t got_signal = 0;

/* Kill the whole subject process group. Even after the leader has been
   reaped, a surviving grandchild (for example an orphaned sleeper) can
   still be in the group and hold the pty slave open, which leaks the
   process and can block teardown. ESRCH only means the group is already
   gone. */
static void kill_group(pid_t pid) {
   if (pid > 0 && kill(-pid, SIGKILL) != 0 && errno != ESRCH) {
      /* Best effort: teardown still proceeds. */
   }
}

static long now_ms(void) {
   struct timespec ts;
   long ms;
   memset(&ts, 0, sizeof ts);
   if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0)
      return 0;
   if (ts.tv_sec < 0)
      return 0;
   if (ts.tv_sec > (time_t) ((LONG_MAX - 999L) / 1000L))
      return LONG_MAX;
   ms = (long) ts.tv_sec * 1000L + (long) (ts.tv_nsec / 1000000L);
   return ms;
}

static void on_signal(int sig) {
   int saved_errno = errno;
   got_signal = sig;
   if (child_pid > 0)
      (void) kill(-(pid_t) child_pid, SIGKILL);
   errno = saved_errno;
}

static int write_all(int fd, const char *buf, ssize_t len) {
   while (len > 0) {
      ssize_t n = write(fd, buf, (size_t) len);
      if (n < 0) {
         if (errno == EINTR)
            continue;
         return -1;
      }
      if (n == 0 || n > len)
         return -1;
      buf += n;
      len -= n;
   }
   return 0;
}

int main(int argc, char **argv) {
   if (argc < 2) {
      fputs("usage: pty_bridge program [args...]\n", stderr);
      return 2;
   }

   int master = posix_openpt(O_RDWR | O_NOCTTY);
   if (master < 0) {
      perror("posix_openpt");
      return 2;
   }
   if (grantpt(master) != 0 || unlockpt(master) != 0) {
      perror("grantpt/unlockpt");
      close(master);
      return 2;
   }
   char *sname = ptsname(master);
   if (sname == NULL) {
      perror("ptsname");
      close(master);
      return 2;
   }

   struct winsize ws;
   memset(&ws, 0, sizeof(ws));
   ws.ws_row = 24;
   ws.ws_col = 80;
   ioctl(master, TIOCSWINSZ, &ws);

   pid_t pid = fork();
   if (pid < 0) {
      perror("fork");
      close(master);
      return 2;
   }
   if (pid == 0) {
      if (setsid() < 0)
         _exit(127);
      int slave = open(sname, O_RDWR);
      if (slave < 0)
         _exit(127);
      if (ioctl(slave, TIOCSCTTY, 0) != 0) {
         close(slave);
         _exit(127);
      }
      if (dup2(slave, STDIN_FILENO) < 0 ||
          dup2(slave, STDOUT_FILENO) < 0 ||
          dup2(slave, STDERR_FILENO) < 0) {
         close(slave);
         _exit(127);
      }
      if (slave > STDERR_FILENO)
         close(slave);
      close(master);
      /* The test driver supplies the subject argv; no shell is used. */
      /* flawfinder: ignore */
      execvp(argv[1], &argv[1]);
      _exit(127);
   }

   child_pid = (sig_atomic_t) pid;
   struct sigaction sa;
   memset(&sa, 0, sizeof sa);
   sa.sa_handler = on_signal;
   sigemptyset(&sa.sa_mask);
   sa.sa_flags = 0;
   if (sigaction(SIGINT, &sa, NULL) != 0 ||
       sigaction(SIGTERM, &sa, NULL) != 0 ||
       sigaction(SIGHUP, &sa, NULL) != 0) {
      perror("sigaction");
      kill_group(pid);
      int reap_status = 0;
      while (waitpid(pid, &reap_status, 0) < 0 && errno == EINTR)
         ;
      close(master);
      return 2;
   }

   int stdin_open = 1;
   int master_open = 1;
   int child_done = 0;
   int status = 0;

   while (master_open || !child_done) {
      if (got_signal)
         break;

      struct pollfd fds[2];
      int nfds = 0;
      if (master_open) {
         fds[nfds].fd = master;
         fds[nfds].events = POLLIN;
         nfds++;
      }
      if (stdin_open) {
         fds[nfds].fd = STDIN_FILENO;
         fds[nfds].events = POLLIN;
         nfds++;
      }

      int ready = poll(fds, (nfds_t) nfds, 50);
      if (ready < 0 && errno != EINTR)
         break;
      if (ready == 0) {
         if (!child_done) {
            pid_t r = waitpid(pid, &status, WNOHANG);
            if (r == pid || (r < 0 && errno == ECHILD))
               child_done = 1;
         }
         continue;
      }

      for (int i = 0; i < nfds; i++) {
         if (!(fds[i].revents & (POLLIN | POLLHUP | POLLERR)))
            continue;
         char buf[4096];
         if (fds[i].fd == STDIN_FILENO) {
            ssize_t n = read(STDIN_FILENO, buf, sizeof(buf));
            if (n > 0) {
               if (write_all(master, buf, n) != 0) {
                  stdin_open = 0;
                  kill_group(pid);
               }
            } else if (n == 0 || errno != EINTR) {
               /* Parent closed our stdin (or it failed): tear the whole
                  subject process group down, even if the leader was
                  already reaped, so no grandchild survives. */
               stdin_open = 0;
               kill_group(pid);
            }
         } else {
            ssize_t n = read(master, buf, sizeof(buf));
            if (n > 0) {
               if (write_all(STDOUT_FILENO, buf, n) != 0)
                  master_open = 0;
            } else if (n == 0 || (errno != EAGAIN && errno != EINTR)) {
               master_open = 0;
            }
         }
      }

      if (!child_done) {
         pid_t r = waitpid(pid, &status, WNOHANG);
         if (r == pid || (r < 0 && errno == ECHILD))
            child_done = 1;
      }
   }

   /* Teardown for any exit path: always kill the subject process group,
      even when the leader was already reaped, so grandchildren in the
      group cannot survive or keep the pty slave open. Then reap the
      leader if needed, preserving its exit status. */
   kill_group(pid);
   if (!child_done) {
      while (waitpid(pid, &status, 0) < 0 && errno == EINTR)
         ;
   }

   /* Drain remaining buffered output, but bound the wait: a process
      that still holds the slave open (or a platform that keeps the
      master readable after exit) must not hang teardown forever. Poll
      in 200 ms slices with a 1 s total cap, read only when poll signals,
      and stop on timeout, EOF, or error. */
   long start_ms = now_ms();
   long drain_deadline =
     (start_ms > LONG_MAX - 1000L) ? LONG_MAX : start_ms + 1000L;
   for (;;) {
      long remaining = drain_deadline - now_ms();
      if (remaining <= 0)
         break;
      int slice = remaining < 200 ? (int) remaining : 200;
      struct pollfd pfd;
      pfd.fd = master;
      pfd.events = POLLIN;
      pfd.revents = 0;
      int r = poll(&pfd, 1, slice);
      if (r < 0) {
         if (errno == EINTR)
            continue;
         break;
      }
      if (r == 0)
         break; /* timeout: nothing more to drain */
      if (!(pfd.revents & (POLLIN | POLLHUP | POLLERR)))
         break;
      char buf[4096];
      ssize_t n = read(master, buf, sizeof(buf));
      if (n > 0) {
         if (write_all(STDOUT_FILENO, buf, n) != 0)
            break;
         continue;
      }
      if (n < 0 && errno == EINTR)
         continue;
      break; /* EOF or error */
   }
   close(master);

   if (got_signal)
      return 128 + (int) got_signal;
   if (WIFEXITED(status))
      return WEXITSTATUS(status);
   if (WIFSIGNALED(status))
      return 128 + WTERMSIG(status);
   return 1;
}
