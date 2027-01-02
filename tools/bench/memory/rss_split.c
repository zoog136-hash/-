#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <malloc.h>
#include <pthread.h>
#include <dlfcn.h>
#include <time.h>
static struct mallinfo2 (*mi)(void);static int (*tr)(size_t);static char*mark;
static void row(const char*tag,FILE*o,double t){
 long heap=0,arena=0,anon=0,file=0,shm=0,stack=0,gpu=0,n=0,arenas=0;FILE*s=fopen("/proc/self/smaps","r");char l[1024];long*c=&anon;
 while(s&&fgets(l,1024,s)){unsigned long a,b;char pm[8],nm[800]="";
  if(strchr(l,'-')&&sscanf(l,"%lx-%lx %7s %*s %*s %*s %799[^\n]",&a,&b,pm,nm)>=3&&strlen(pm)==4){n++;
   if(!strcmp(nm,"[heap]"))c=&heap;else if(!strncmp(nm,"[stack",6))c=&stack;else if(strstr(nm,"llvmpipe")||strstr(nm,"memfd")||strstr(nm,"/dev/shm")||strstr(nm,"SYSV"))c=&shm;
   else if(nm[0]=='/')c=&file;else if(!nm[0]&&(a&0x3ffffff)==0&&b-a<=0x4000000){c=&arena;arenas++;}else c=&anon;}
  else if(!strncmp(l,"Rss:",4))*c+=atol(l+4);}
 if(s)fclose(s);struct mallinfo2 m=mi();
 fprintf(o,"%s %.0f rss %ld heap %ld arena %ld/%ld anon %ld shm %ld file %ld stack %ld maps %ld | live %.0f free %.0f mmap %.0f/%zu top %.0f\n",tag,t,(heap+arena+anon+file+shm+stack)/1024,heap/1024,arena/1024,arenas,anon/1024,shm/1024,file/1024,stack/1024,n,m.uordblks/1048576.,m.fordblks/1048576.,m.hblkhd/1048576.,m.hblks,m.keepcost/1048576.);}
static void*loop(void*x){struct timespec a,b;clock_gettime(CLOCK_MONOTONIC,&a);const char*f=getenv("MTOUT");char trig[600],mk[600];snprintf(trig,600,"%s.trim",f);snprintf(mk,600,"%s.mark",f);int k=0;
 for(;;){usleep(500000);k++;clock_gettime(CLOCK_MONOTONIC,&b);double t=b.tv_sec-a.tv_sec;int e=!access(trig,F_OK),q=!access(mk,F_OK);if(k%20&&!e&&!q)continue;FILE*o=fopen(f,"a");if(!o)continue;
  if(q){char w[100]="";FILE*g=fopen(mk,"r");if(g){fgets(w,99,g);fclose(g);}unlink(mk);char z[130];snprintf(z,130,"LAP[%s]",w);row(z,o,t);}
  else if(e){unlink(trig);row("TRIM0",o,t);tr(0);row("TRIM1",o,t);}else row("row",o,t);fclose(o);}return 0;}
__attribute__((constructor))static void st(){char n[64]={0};FILE*c=fopen("/proc/self/comm","r");if(c){fgets(n,63,c);fclose(c);}if(!getenv("MTOUT")||!strstr(n,"odot"))return;mi=dlsym(RTLD_DEFAULT,"mallinfo2");tr=dlsym(RTLD_DEFAULT,"malloc_trim");pthread_t p;pthread_create(&p,0,loop,0);}
