#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <time.h>
#include <sys/stat.h>
typedef uint64_t T;
T job(T, const char *, T, const char *, T) __asm__(U "Wyve$Async_workOf_path_text_");
T nap(double) __asm__(U "Wyve$Async_sleepForTimeInterval_");
void waitFor(T) __asm__(U "Wyve$Async_waitFor_");
void drop(T) __asm__(U "Wyve$Async_drop_");
extern T busy __asm__(U "wyve_work_busy"), threads __asm__(U "wyve_work_threads");
static T rd(const char *p) { return job(0, p, strlen(p), "", 0); }
static T wr(int k, const char *p, const char *t, T n) { return job(k, p, strlen(p), t, n); }
#define TEXT(t) (*(char **)((t) + 32))
#define LEN(t) (*(T *)((t) + 40))
static int bad; static void is(int ok, const char *what) { if (!ok) { bad++; printf("WRONG: %s\n", what); } }
int main(void) {
  char d[] = "/tmp/wyve-k-XXXXXX"; mkdtemp(d); char p[200], q[200]; snprintf(p, 200, "%s/a", d); snprintf(q, 200, "%s/none/b", d);
  T a = wr(1, p, "hello", 5); waitFor(a); is(LEN(a) == 1 && TEXT(a)[0] == 0, "write"); drop(a);
  a = wr(2, p, " you", 4); waitFor(a); is(TEXT(a)[0] == 0, "add"); drop(a);
  a = rd(p); waitFor(a); is(LEN(a) == 10 && !memcmp(TEXT(a), "\0hello you", 10), "read"); drop(a);
  a = rd(q); waitFor(a); is(LEN(a) == 1 && TEXT(a)[0] == 1, "no file"); drop(a);
  a = rd(d); waitFor(a); is(LEN(a) == 1 && TEXT(a)[0] == 1, "a folder"); drop(a);
  a = wr(1, q, "x", 1); waitFor(a); is(TEXT(a)[0] == 1, "no folder to write to"); drop(a);
  a = wr(1, p, "", 0); waitFor(a); drop(a); a = rd(p); waitFor(a); is(LEN(a) == 1 && TEXT(a)[0] == 0, "empty"); drop(a);
  a = rd("/dev/null"); waitFor(a); is(LEN(a) == 1 && TEXT(a)[0] == 0, "null"); drop(a);
  // sizes around the room, and a large one
  T sizes[] = {1, 65534, 65535, 65536, 65537, 131072, 30000000}; for (int i = 0; i < 7; i++) { T n = sizes[i]; char *b = malloc(n); for (T k = 0; k < n; k++) b[k] = (char)(k * 7 + i);
    a = wr(1, p, b, n); waitFor(a); drop(a); a = rd(p); waitFor(a); is(LEN(a) == n + 1 && !memcmp(TEXT(a) + 1, b, n), "size"); drop(a); free(b); }
  // one that does not say how long it is
  snprintf(q, 200, "%s/f", d); mkfifo(q, 0600); T f = rd(q); T timer = nap(0.01); waitFor(timer); drop(timer); is(*(T *)(f + 16) == 0, "the fifo waits, and the timer does not");
  char *big = malloc(200000); memset(big, 'z', 200000); T w = wr(1, q, big, 200000); waitFor(f); is(LEN(f) == 200001 && TEXT(f)[200000] == 'z', "fifo"); waitFor(w); drop(f); drop(w);
  // many at once, more than fit in the pipes, with timers between
  enum { N = 5000 }; static T all[N], naps[N]; char name[200];
  for (int i = 0; i < N; i++) { snprintf(name, 200, "%s/m%d", d, i % 100); char t[20]; int n = snprintf(t, 20, "%d", i % 100); all[i] = wr(1, name, t, n); naps[i] = nap(i % 7 * 0.0005); }
  for (int i = N - 1; i >= 0; i--) { waitFor(all[i]); is(TEXT(all[i])[0] == 0, "many written"); drop(all[i]); waitFor(naps[i]); drop(naps[i]); }
  for (int i = 0; i < N; i++) { snprintf(name, 200, "%s/m%d", d, i % 100); all[i] = rd(name); }
  for (int i = 0; i < N; i++) { if (i % 3 == 0) { drop(all[i]); all[i] = 0; } }   // nobody waits for these
  for (int i = 0; i < N; i++) { if (!all[i]) continue; waitFor(all[i]); is(atoi(strndup(TEXT(all[i]) + 1, LEN(all[i]) - 1)) == i % 100, "many read"); drop(all[i]); }
  while (busy) { T z = nap(0.001); waitFor(z); drop(z); }
  printf("%d wrong, %d threads, %d under way\n", bad, (int)threads, (int)busy);
  struct timespec s, e; snprintf(name, 200, "%s/m7", d);
  clock_gettime(CLOCK_MONOTONIC, &s); for (int i = 0; i < 20000; i++) { a = rd(name); waitFor(a); drop(a); } clock_gettime(CLOCK_MONOTONIC, &e); printf("one after the other: %.1f us\n", ((e.tv_sec - s.tv_sec) * 1e9 + e.tv_nsec - s.tv_nsec) / 20000 / 1e3);
  clock_gettime(CLOCK_MONOTONIC, &s); for (int r = 0; r < 20; r++) { for (int i = 0; i < 1000; i++) all[i] = rd(name); for (int i = 0; i < 1000; i++) { waitFor(all[i]); drop(all[i]); } } clock_gettime(CLOCK_MONOTONIC, &e); printf("1000 at once: %.1f us each\n", ((e.tv_sec - s.tv_sec) * 1e9 + e.tv_nsec - s.tv_nsec) / 20000 / 1e3);
  clock_gettime(CLOCK_MONOTONIC, &s); for (int i = 0; i < 20000; i++) { FILE *h = fopen(name, "r"); char b[100]; fread(b, 1, 100, h); fclose(h); } clock_gettime(CLOCK_MONOTONIC, &e); printf("without waiting: %.1f us\n", ((e.tv_sec - s.tv_sec) * 1e9 + e.tv_nsec - s.tv_nsec) / 20000 / 1e3);
  snprintf(name, 200, "rm -r %s", d); system(name); return bad != 0; }
