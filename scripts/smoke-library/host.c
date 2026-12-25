/* host.c LIBRARY: a C program that loads smokelib, for the smoke row <host>:library (scripts/smoke.sh). It checks that
   the library
   - leaves the floating-point control registers as they are: loaded, called and unloaded by a thread with the default
     settings and by one with settings of its own, and called by a thread other than the one that loaded it
   - runs its finalization once each time it is unloaded
   - gives its thread keys back when it is unloaded, also when the thread that loaded it has ended
   - has no text relocations (ELF)
   and prints "library ok". */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#ifdef __linux__
#include <link.h>
#endif

static const char *path;

static void fail(const char *format, ...) {
  va_list arguments;
  va_start(arguments, format);
  printf("library FAIL: ");
  vprintf(format, arguments);
  printf("\n");
  va_end(arguments);
  exit(1);
}

/* ---- floating-point control: everything but the flags that say what happened ---- */

#if defined(__x86_64__) || defined(__i386__)
typedef struct { uint32_t mxcsr; uint16_t x87; } fp_control;
static fp_control get_fp(void) {
  fp_control c;
  __asm__ volatile("stmxcsr %0" : "=m"(c.mxcsr));
  __asm__ volatile("fnstcw %0" : "=m"(c.x87));
  c.mxcsr &= ~0x3fu;
  return c;
}
static void set_fp(fp_control c) {
  __asm__ volatile("ldmxcsr %0" : : "m"(c.mxcsr));
  __asm__ volatile("fldcw %0" : : "m"(c.x87));
}
/* round up, flush to zero, denormals are zero; x87: round up, double precision */
static const fp_control own_fp = { 0x1f80 | 0x4000 | 0x8000 | 0x0040, 0x0a7f };
static int same_fp(fp_control a, fp_control b) { return a.mxcsr == b.mxcsr && a.x87 == b.x87; }
static unsigned long show_fp(fp_control c) { return ((unsigned long)c.x87 << 16 << 4) | c.mxcsr; }
#elif defined(__aarch64__)
typedef uint64_t fp_control;
static fp_control get_fp(void) { fp_control c; __asm__ volatile("mrs %0, fpcr" : "=r"(c)); return c; }
static void set_fp(fp_control c) { __asm__ volatile("msr fpcr, %0" : : "r"(c)); }
/* round up, flush to zero */
static const fp_control own_fp = (1u << 22) | (1u << 24);
static int same_fp(fp_control a, fp_control b) { return a == b; }
static unsigned long show_fp(fp_control c) { return (unsigned long)c; }
#elif defined(__arm__) && defined(__ARM_FP)
typedef uint32_t fp_control;
static fp_control get_fp(void) { fp_control c; __asm__ volatile("vmrs %0, fpscr" : "=r"(c)); return c & 0x07ffff00u; }
static void set_fp(fp_control c) { __asm__ volatile("vmsr fpscr, %0" : : "r"(c)); }
/* round up, flush to zero */
static const fp_control own_fp = (1u << 22) | (1u << 24);
static int same_fp(fp_control a, fp_control b) { return a == b; }
static unsigned long show_fp(fp_control c) { return c; }
#else
#error no floating-point control for this processor
#endif

static void expect_fp(fp_control want, const char *when) {
  fp_control now = get_fp();
  volatile double zero = 0.0;
  if (!same_fp(now, want)) fail("%s changed the floating-point control from %lx to %lx", when, show_fp(want), show_fp(now));
  /* ends the process if the library left the exception on */
  if (!(1.0 / zero > 1e308)) fail("%s: 1/0 is not infinite", when);
}

/* ---- the library ---- */

typedef struct {
  void *handle;
  int (*work)(int count);
  void (*watch_finalization)(int *counter);
} library;

static void *symbol(void *handle, const char *name) {
  void *address = dlsym(handle, name);
  if (!address) fail("no symbol %s", name);
  return address;
}

static library load(void) {
  library l;
  l.handle = dlopen(path, RTLD_NOW | RTLD_LOCAL);
  if (!l.handle) fail("%s", dlerror());
  *(void **)&l.work = symbol(l.handle, "SmokeWork");
  *(void **)&l.watch_finalization = symbol(l.handle, "SmokeWatchFinalization");
  return l;
}

static void work(library *l) {
  int done = l->work(20);
  if (done != 20) fail("SmokeWork(20) returned %d", done);
}

static void unload(library *l) {
  int finalized = 0;
  l->watch_finalization(&finalized);
  if (dlclose(l->handle) != 0) fail("%s", dlerror());
  if (finalized != 1) fail("the finalization ran %d times", finalized);
}

static void load_and_unload(const char *settings) {
  char when[80];
  fp_control before = get_fp();
  library l = load();
  snprintf(when, sizeof when, "loading with %s settings", settings);
  expect_fp(before, when);
  work(&l);
  snprintf(when, sizeof when, "calling with %s settings", settings);
  expect_fp(before, when);
  unload(&l);
  snprintf(when, sizeof when, "unloading with %s settings", settings);
  expect_fp(before, when);
}

/* ---- threads ---- */

static void run_thread(void *(*body)(void *), void *argument) {
  pthread_t thread;
  if (pthread_create(&thread, NULL, body, argument) != 0) fail("pthread_create");
  if (pthread_join(thread, NULL) != 0) fail("pthread_join");
}

static void *own_settings(void *unused) {
  set_fp(own_fp);
  load_and_unload("the host's own");
  return unused;
}

static void *work_in_thread(void *l) {
  set_fp(own_fp);
  work(l);
  expect_fp(own_fp, "calling from another thread");
  return NULL;
}

static void *load_in_thread(void *l) {
  *(library *)l = load();
  work(l);
  return NULL;
}

static int free_keys(void) {
  static pthread_key_t keys[4096];
  int count = 0;
  while (count < 4096 && pthread_key_create(&keys[count], NULL) == 0) count++;
  for (int i = 0; i < count; i++) pthread_key_delete(keys[i]);
  return count;
}

/* ---- text relocations ---- */

static void expect_no_text_relocations(void) {
#ifdef __linux__
  library l = load();
  struct link_map *map;
  if (dlinfo(l.handle, RTLD_DI_LINKMAP, &map) != 0) fail("dlinfo: %s", dlerror());
  for (const ElfW(Dyn) *d = map->l_ld; d->d_tag != DT_NULL; d++)
    if (d->d_tag == DT_TEXTREL || (d->d_tag == DT_FLAGS && (d->d_un.d_val & DF_TEXTREL)))
      fail("the library has text relocations");
  unload(&l);
#endif
}

int main(int argc, char **argv) {
  if (argc != 2) return 2;
  path = argv[1];
  expect_no_text_relocations();
  load_and_unload("the default");
  run_thread(own_settings, NULL);

  int keys = free_keys();
  for (int i = 0; i < 50; i++) {
    library l;
    if (i & 1) run_thread(load_in_thread, &l); else l = load();
    work(&l);
    run_thread(work_in_thread, &l);
    unload(&l);
  }
  int now = free_keys();
  if (now != keys) fail("%d thread keys were free, and %d after loading and unloading 50 times", keys, now);
  printf("library ok\n");
  return 0;
}
