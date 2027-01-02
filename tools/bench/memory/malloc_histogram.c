#define _GNU_SOURCE
#include <dlfcn.h>
#include <malloc.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <pthread.h>
#include <time.h>
#include <errno.h>
#include <stdint.h>
extern void*__libc_malloc(size_t);extern void __libc_free(void*);extern void*__libc_realloc(void*,size_t);extern void*__libc_calloc(size_t,size_t);extern void*__libc_memalign(size_t,size_t);
#define NB 4200
static _Atomic long cnt[NB];static _Atomic long big_n,big_b;
/* bucket by usable size/16; >=64K big */
#define SH 1024
#define SC 65536
static uintptr_t*tab[SH];static size_t tn[SH],tc[SH];static pthread_spinlock_t lk[SH];static int track=0;
static inline size_t hh(uintptr_t x){x>>=4;x*=0x9E3779B97F4A7C15ull;return x;}
static void grow(int s){size_t oc=tc[s],nc=oc?oc*2:4096;uintptr_t*n=__libc_calloc(nc,8),*o=tab[s];size_t m=0;for(size_t i=0;i<oc;i++)if(o[i]>1){size_t j=(hh(o[i])>>20)&(nc-1);while(n[j])j=(j+1)&(nc-1);n[j]=o[i];m++;}tab[s]=n;tc[s]=nc;tn[s]=m;if(o)__libc_free(o);}
static void ins(void*p){uintptr_t x=(uintptr_t)p;size_t h=hh(x);int s=h>>54;pthread_spin_lock(&lk[s]);if(tn[s]*3>=tc[s]*2)grow(s);size_t m=tc[s]-1,j=(h>>20)&m;while(tab[s][j]>1)j=(j+1)&m;if(tab[s][j]==0)tn[s]++;tab[s][j]=x;pthread_spin_unlock(&lk[s]);}
static void del(void*p){uintptr_t x=(uintptr_t)p;size_t h=hh(x);int s=h>>54;pthread_spin_lock(&lk[s]);if(tc[s]){size_t m=tc[s]-1,j=(h>>20)&m;while(tab[s][j]){if(tab[s][j]==x){tab[s][j]=1;break;}j=(j+1)&m;}}pthread_spin_unlock(&lk[s]);}
static inline void add(void*p,long s){if(p&&track){if(s>0)ins(p);else del(p);}if(!p)return;size_t u=malloc_usable_size(p);if(u>=65536){big_n+=s;big_b+=s*(long)u;}else cnt[u/16]+=s;}
void*malloc(size_t n){void*p=__libc_malloc(n);add(p,1);return p;}
void free(void*p){if(p)add(p,-1);__libc_free(p);}
void*calloc(size_t a,size_t b){void*p=__libc_calloc(a,b);add(p,1);return p;}
void*realloc(void*q,size_t n){if(q)add(q,-1);void*p=__libc_realloc(q,n);if(!p&&q&&n)add(q,1);else add(p,1);return p;}
void*memalign(size_t a,size_t n){void*p=__libc_memalign(a,n);add(p,1);return p;}
void*aligned_alloc(size_t a,size_t n){return memalign(a,n);}
int posix_memalign(void**o,size_t a,size_t n){void*p=memalign(a,n);if(!p)return ENOMEM;*o=p;return 0;}
static const int sc[]={0x20,0x30,0x40,0x50,0x60,0x70,0x80,0x90,0xa0,0xb0,0xc0,0xe0,0xf0,0x110,0x120,0x130,0x150,0x160,0x170,0x190,0x1d0,0x210,0x240,0x2a0,0x330,0x370,0x3a0,0x400,0x430,0x4a0,0x530,0x610,0x730,0x840,0x910,0x9c0,0xa60,0xb10,0xca0,0xe00,0xfb0,0x1030,0x1130,0x11f0,0x1490,0x1650,0x1930,0x2010,0x2190,0x2490,0x2850,0x2d50,0x3010,0x3210,0x3c90,0x4090,0x4510,0x4810,0x5c10,0x6f10,0x7310,0x8010,0xc010,0x10010};
typedef struct{uint64_t h;uint32_t n,len;uintptr_t p;}R;
static int cw(const void*a,const void*b){const R*x=a,*y=b;double u=(double)x->n*(x->len*4+40),v=(double)y->n*(y->len*4+40);return u<v?1:u>v?-1:0;}
static void scan(FILE*o){size_t cap=1<<23,used=0;R*t=__libc_calloc(cap,sizeof(R));long ns=0,nb=0;
 for(int s=0;s<SH;s++){pthread_spin_lock(&lk[s]);for(size_t i=0;i<tc[s];i++){uintptr_t p=tab[s][i];if(p<2)continue;size_t u=malloc_usable_size((void*)p);if(u<40||u>4200)continue;
  for(int off=48;off<=48;off+=8){int64_t sz=*(int64_t*)(p+32);if(u<56||sz<2||sz>1000||off+sz*4>(int64_t)u)continue;uint32_t*c=(uint32_t*)(p+off);if(c[sz-1]!=0)continue;int ok=1;uint64_t h=1469598103934665603ull;for(int k=0;k<sz-1;k++){if(c[k]<9||c[k]>0xffff){ok=0;break;}h=(h^c[k])*1099511628211ull;}if(!ok)continue;
   ns++;nb+=u+8;size_t j=h&(cap-1);while(t[j].n&&t[j].h!=h)j=(j+1)&(cap-1);if(!t[j].n){if(used>cap/2)break;used++;t[j].h=h;t[j].len=sz;t[j].p=p+off;}t[j].n++;break;}}
  pthread_spin_unlock(&lk[s]);}
 double w=0;for(size_t i=0;i<cap;i++)if(t[i].n>1)w+=(double)(t[i].n-1)*(t[i].len*4+40);
 fprintf(o,"SCAN strings %ld bytes %.0f unique %zu waste %.0f\n",ns,nb/1048576.,used,w/1048576.);qsort(t,cap,sizeof(R),cw);
 for(int i=0;i<260;i++){fprintf(o,"STR %u x%u ",t[i].n,t[i].len-1);uint32_t*c=(uint32_t*)t[i].p;for(int k=0;k<(int)t[i].len-1&&k<60;k++){uint32_t q=c[k];if(q<128)fputc(q<32?' ':q,o);else if(q<0x800)fprintf(o,"%c%c",0xC0|q>>6,0x80|(q&63));else fprintf(o,"%c%c%c",0xE0|q>>12,0x80|(q>>6&63),0x80|(q&63));}fputc('\n',o);}
 __libc_free(t);}
static void*loop(void*x){const char*f=getenv("MHOUT");struct timespec t0,t;clock_gettime(CLOCK_MONOTONIC,&t0);
 int k=0;for(;;){usleep(getenv("MHMS")?atoi(getenv("MHMS"))*1000:1000000);k++;clock_gettime(CLOCK_MONOTONIC,&t);FILE*o=fopen(f,"a");if(!o)continue;
  long n=0,b=0,sb=0,bn[6]={0},bb[6]={0};for(int i=0;i<4096;i++){long c=cnt[i];if(c<=0)continue;long req=i*16+8;n+=c;b+=c*req;int w=req+16;long z=w;for(int j=0;j<(int)(sizeof sc/sizeof*sc);j++)if(sc[j]>=w){z=sc[j];break;}sb+=c*z;int q=req<=40?0:req<=72?1:req<=136?2:req<=520?3:req<=4104?4:5;bn[q]+=c;bb[q]+=c*req;}
  struct mallinfo2 m=mallinfo2();
  fprintf(o,"%.1f live %ldk usable %.0f scudo~ %.0f big %ld/%.0f arena_used %.0f free %.0f mmap %.0f |",(t.tv_sec-t0.tv_sec)+(t.tv_nsec-t0.tv_nsec)/1e9,n/1000,(b+big_b)/1048576.,(sb+big_b)/1048576.,(long)big_n,big_b/1048576.,m.uordblks/1048576.,m.fordblks/1048576.,m.hblkhd/1048576.);
  for(int q=0;q<6;q++)fprintf(o," %ldk:%.0f",bn[q]/1000,bb[q]/1048576.);
  if(k%20==0){fprintf(o,"\nTOP");for(int r=0;r<14;r++){int bi=0;long bv=0;static long seen[NB];if(r==0)memset(seen,0,sizeof seen);for(int i=0;i<4096;i++)if(!seen[i]&&cnt[i]*(i*16+8)>bv){bv=cnt[i]*(i*16+8);bi=i;}seen[bi]=1;fprintf(o," %d:%ldk=%.0f",bi*16+8,cnt[bi]/1000,bv/1048576.);}}
  fprintf(o,"\n");if(access(getenv("MHGO")?getenv("MHGO"):"/nonexist",F_OK)==0){unlink(getenv("MHGO"));scan(o);}fclose(o);}return 0;}
__attribute__((constructor))static void st(){for(int i=0;i<SH;i++)pthread_spin_init(&lk[i],0);if(!getenv("MHOUT"))return;char n[64]={0};FILE*c=fopen("/proc/self/comm","r");if(c){fgets(n,63,c);fclose(c);}if(!strstr(n,"odot"))return;track=getenv("MHGO")!=0;pthread_t p;pthread_create(&p,0,loop,0);}
