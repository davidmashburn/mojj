#include <stdint.h>
#include <stddef.h>
static int64_t reads,maps,next_index,order_failures,depth,peak_depth,leaves,fallbacks,joins;
static int active;
static int64_t allocations,frees,total_bytes,live_bytes,peak_bytes;
static void *ptrs[64]; static int64_t sizes[64];
int64_t count_read(int64_t i){ ++reads; if(i!=next_index) ++order_failures; ++next_index; return reads; }
int64_t count_map(void){return ++maps;}
int64_t count_leaf(int64_t n){(void)n;return ++leaves;}
int64_t count_fallback(void){return ++fallbacks;}
int64_t count_join(void){return ++joins;}
int64_t count_enter(void){++depth;if(depth>peak_depth)peak_depth=depth;return depth;}
int64_t count_exit(void){return --depth;}
int64_t count_reset(void){reads=maps=next_index=order_failures=depth=peak_depth=leaves=fallbacks=joins=0;
 allocations=frees=total_bytes=live_bytes=peak_bytes=0;for(int i=0;i<64;i++)ptrs[i]=0; active=1; return 0;}
int64_t count_stop(void){active=0;return 0;}
int64_t count_get(int64_t which){switch(which){case 0:return reads;case 1:return maps;case 2:return order_failures;case 3:return peak_depth;case 4:return leaves;case 5:return fallbacks;case 6:return joins;case 7:return allocations;case 8:return frees;case 9:return total_bytes;case 10:return peak_bytes;case 11:return live_bytes;default:return -1;}}
static void alloc_seen(void *p,size_t n){if(!active)return;++allocations;total_bytes+=n;live_bytes+=n;if(live_bytes>peak_bytes)peak_bytes=live_bytes;for(int i=0;i<64;i++)if(!ptrs[i]){ptrs[i]=p;sizes[i]=n;return;}}
static void free_seen(void *p){if(!active)return;for(int i=0;i<64;i++)if(ptrs[i]==p){++frees;live_bytes-=sizes[i];ptrs[i]=0;return;}}
#ifdef __APPLE__
extern void *KGEN_CompilerRT_AlignedAlloc(size_t,size_t);
extern void KGEN_CompilerRT_AlignedFree(void *);
static void *observed_alloc(size_t a,size_t n){void *p=KGEN_CompilerRT_AlignedAlloc(a,n);alloc_seen(p,n);return p;}
static void observed_free(void *p){free_seen(p);KGEN_CompilerRT_AlignedFree(p);}
__attribute__((used)) static struct { const void *replacement,*replacee; } interposers[] __attribute__((section("__DATA,__interpose")))={
{(const void*)observed_alloc,(const void*)KGEN_CompilerRT_AlignedAlloc},
{(const void*)observed_free,(const void*)KGEN_CompilerRT_AlignedFree}};
#else
extern void *__real_KGEN_CompilerRT_AlignedAlloc(size_t,size_t);
extern void __real_KGEN_CompilerRT_AlignedFree(void *);
void *__wrap_KGEN_CompilerRT_AlignedAlloc(size_t a,size_t n){void *p=__real_KGEN_CompilerRT_AlignedAlloc(a,n);alloc_seen(p,n);return p;}
void __wrap_KGEN_CompilerRT_AlignedFree(void *p){free_seen(p);__real_KGEN_CompilerRT_AlignedFree(p);}
#endif
