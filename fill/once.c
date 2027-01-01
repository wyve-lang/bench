#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <fcntl.h>
#include <sys/wait.h>
#include <sys/resource.h>
extern char**environ;
static int c(const void*a,const void*b){double x=*(double*)a-*(double*)b;return x<0?-1:x>0;}
int main(int n,char**v){ // once TIMES program args
 int k=atoi(v[1]); double*t=malloc(k*8); long rss=0,flt=0; posix_spawn_file_actions_t f; posix_spawn_file_actions_init(&f); posix_spawn_file_actions_addopen(&f,1,"/dev/null",O_WRONLY,0);
 for(int i=0;i<k;i++){struct timespec a,b;pid_t p;int s;struct rusage u;clock_gettime(CLOCK_MONOTONIC,&a);posix_spawn(&p,v[2],&f,0,v+2,environ);wait4(p,&s,0,&u);clock_gettime(CLOCK_MONOTONIC,&b);t[i]=(b.tv_sec-a.tv_sec)*1e3+(b.tv_nsec-a.tv_nsec)/1e6;rss=u.ru_maxrss;flt=u.ru_minflt;}
 qsort(t,k,8,c);printf("%.2f ms (fastest %.2f)  %.1f MB  %ld page faults  %s %s\n",t[k/2],t[0],rss/1024.0,flt,v[2],n>3?v[3]:"");}
