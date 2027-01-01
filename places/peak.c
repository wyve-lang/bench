#include <stdio.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#include <fcntl.h>
int main(int c, char **v) { double best = 1e9; long m = 0; for (int i = 0; i < 15; i++) { struct timespec a, b; clock_gettime(CLOCK_MONOTONIC, &a); int p = fork(); if (!p) { dup2(open("/tmp/in", O_RDONLY), 0); dup2(open("/dev/null", O_WRONLY), 1); execv(v[1], v + 1); _exit(127); } int s; struct rusage r; wait4(p, &s, 0, &r); clock_gettime(CLOCK_MONOTONIC, &b); double t = (b.tv_sec - a.tv_sec) * 1e3 + (b.tv_nsec - a.tv_nsec) / 1e6; if (t < best) best = t; m = r.ru_maxrss; } printf("%6.1f MB %6.2f ms| ", m / 1024.0, best); }
