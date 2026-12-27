/* host.c LIBRARY: a C program that loads smokelib, for the smoke row <host>:library (scripts/smoke.sh and smoke.ps1).
   It checks that the library
   - leaves the floating-point control registers as they are: loaded, called and unloaded by a thread with the default
     settings and by one with settings of its own, and called by a thread other than the one that loaded it
   - runs its finalization once each time it is unloaded
   - gives its thread keys and its memory back when it is unloaded, also when the thread that loaded it has ended
   - has no text relocations (ELF)
   - works in threads that this program starts, whatever they call first, also when several call at once, and gives
     back what it kept for a thread that ended or detached
   - keeps many thread variables apart and, on x86_64 Linux, does not call the C library for them in a loop
   - returns a record that does not fit into registers and, on x86, its address, which a caller built with Microsoft's
     compiler reads it through
   - reports a stack overflow, with stack checking (-Ct), on the main thread and on threads that this program starts
     with stacks of different sizes, and nothing else as one, also on a stack that is not the thread's
   and prints "library ok". */
#define _GNU_SOURCE
#define _CRT_SECURE_NO_WARNINGS
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
#include <psapi.h>
#include <float.h>
#ifndef STACK_SIZE_PARAM_IS_A_RESERVATION
#define STACK_SIZE_PARAM_IS_A_RESERVATION 0x00010000
#endif
#else
#include <dlfcn.h>
#include <limits.h>
#include <pthread.h>
#include <sched.h>
#include <unistd.h>
#endif
#ifdef __linux__
#include <link.h>
#include <ucontext.h>
#endif
#ifdef __APPLE__
#include <mach/mach.h>
#endif

static const char *path;

static void fail(const char *format, ...) {
  va_list arguments;
  va_start(arguments, format);
  printf("library FAIL: ");
  vprintf(format, arguments);
  printf("\n");
  va_end(arguments);
  fflush(stdout);
  _Exit(1);
}

/* ---- floating-point control: everything but the flags that say what happened ---- */

#if defined(_WIN32)
typedef unsigned fp_control;
static fp_control get_fp(void) { return _controlfp(0, 0); }
static void set_fp(fp_control c) { _controlfp(c, _MCW_EM | _MCW_RC | _MCW_DN); }
/* round up, flush to zero */
#define own_fp ((_controlfp(0, 0) & ~(unsigned)(_MCW_RC | _MCW_DN)) | _RC_UP | _DN_FLUSH)
static int same_fp(fp_control a, fp_control b) { return a == b; }
static unsigned long show_fp(fp_control c) { return c; }
#elif defined(__x86_64__) || defined(__i386__)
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

/* ---- the system ---- */

typedef void (*thread_body)(void *argument);
typedef struct { thread_body body; void *argument; } thread_start;

#ifdef _WIN32
typedef HANDLE thread;
typedef DWORD thread_key;
#define KEY_CREATE(k) ((*(k) = TlsAlloc()) != TLS_OUT_OF_INDEXES)
#define KEY_DELETE(k) TlsFree(k)
static DWORD WINAPI thread_main(LPVOID data) {
#else
typedef pthread_t thread;
typedef pthread_key_t thread_key;
#define KEY_CREATE(k) (pthread_key_create(k, NULL) == 0)
#define KEY_DELETE(k) pthread_key_delete(k)
static void *thread_main(void *data) {
#endif
  thread_start start = *(thread_start *)data;
  free(data);
  start.body(start.argument);
  return 0;
}

/* stack: its size in bytes, 0 for the system's default */
static thread begin_thread_with(size_t stack, thread_body body, void *argument) {
  thread t;
  thread_start *start = malloc(sizeof *start);
  start->body = body;
  start->argument = argument;
#ifdef _WIN32
  if (!(t = CreateThread(NULL, stack, thread_main, start, STACK_SIZE_PARAM_IS_A_RESERVATION, NULL)))
    fail("CreateThread");
#else
  pthread_attr_t attributes;
  if (pthread_attr_init(&attributes) != 0) fail("pthread_attr_init");
  if (stack && pthread_attr_setstacksize(&attributes, stack) != 0) fail("pthread_attr_setstacksize");
  if (pthread_create(&t, &attributes, thread_main, start) != 0) fail("pthread_create");
  pthread_attr_destroy(&attributes);
#endif
  return t;
}

static thread begin_thread(thread_body body, void *argument) { return begin_thread_with(0, body, argument); }

static void end_thread(thread t) {
#ifdef _WIN32
  if (WaitForSingleObject(t, INFINITE) != WAIT_OBJECT_0) fail("WaitForSingleObject");
  CloseHandle(t);
#else
  if (pthread_join(t, NULL) != 0) fail("pthread_join");
#endif
}

static void run_thread(thread_body body, void *argument) { end_thread(begin_thread(body, argument)); }

/* a flag that threads wait for */
#ifdef _WIN32
typedef volatile LONG flag;
static void set_flag(flag *f) { InterlockedIncrement(f); }
static LONG get_flag(flag *f) { return InterlockedCompareExchange(f, 0, 0); }
static void wait_flag(flag *f, int value) { while (get_flag(f) < value) Sleep(0); }
#else
typedef int flag;
static void set_flag(flag *f) { __atomic_add_fetch(f, 1, __ATOMIC_SEQ_CST); }
static void wait_flag(flag *f, int value) { while (__atomic_load_n(f, __ATOMIC_SEQ_CST) < value) sched_yield(); }
#endif

static int free_keys(void) {
  static thread_key keys[4096];
  int count = 0;
  while (count < 4096 && KEY_CREATE(&keys[count])) count++;
  for (int i = 0; i < count; i++) KEY_DELETE(keys[i]);
  return count;
}

/* memory of the process in KB */
static long memory_level(void) {
#if defined(_WIN32)
  PROCESS_MEMORY_COUNTERS_EX counters;
  if (!GetProcessMemoryInfo(GetCurrentProcess(), (PROCESS_MEMORY_COUNTERS *)&counters, sizeof counters))
    fail("GetProcessMemoryInfo");
  return (long)(counters.PrivateUsage / 1024);
#elif defined(__APPLE__)
  task_vm_info_data_t info;
  mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
  if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count) != KERN_SUCCESS) fail("task_info");
  return (long)(info.phys_footprint / 1024);
#else
  long pages;
  FILE *f = fopen("/proc/self/statm", "r");
  if (!f || fscanf(f, "%ld", &pages) != 1) fail("/proc/self/statm");
  fclose(f);
  return pages * (sysconf(_SC_PAGESIZE) / 1024);
#endif
}

static void expect_level(long before, long allowed, const char *what) {
  long now = memory_level();
  if (getenv("SMOKE_VERBOSE")) printf("%s: %ld KB, then %ld KB\n", what, before, now);
  if (now - before > allowed) fail("%s took the process from %ld KB to %ld KB", what, before, now);
}

/* ---- the library ---- */

typedef struct { int64_t a, b, c; } record;

typedef struct {
  void *handle;
  int (*work)(int count);
  void (*watch_finalization)(int *counter);
  int (*raise)(void);
  int (*convert)(void);
  record (*make_record)(int64_t value);
  int (*write_error)(void);
  void (*share)(int count);
  int (*shared_count)(void);
  void (*allocate)(int count);
  void (*leak)(int size);
  void (*grow)(void);
  void (*fill)(void);
  void (*attach)(void);
  void (*detach)(void);
  int (*count)(void);
  int (*thread_vars)(int value);
  int (*loop)(int count);
  int (*overflow)(void);
  int (*thread_overflow)(void);
  int (*descend)(int kilobytes);
} library;

static void *symbol(void *handle, const char *name) {
#ifdef _WIN32
  void *address = (void *)GetProcAddress((HMODULE)handle, name);
#else
  void *address = dlsym(handle, name);
#endif
  if (!address) fail("no symbol %s", name);
  return address;
}

static library load(void) {
  library l;
#ifdef _WIN32
  l.handle = (void *)LoadLibraryA(path);
  if (!l.handle) fail("LoadLibrary: error %lu", GetLastError());
#else
  l.handle = dlopen(path, RTLD_NOW | RTLD_LOCAL);
  if (!l.handle) fail("%s", dlerror());
#endif
  *(void **)&l.work = symbol(l.handle, "SmokeWork");
  *(void **)&l.watch_finalization = symbol(l.handle, "SmokeWatchFinalization");
  *(void **)&l.raise = symbol(l.handle, "SmokeRaise");
  *(void **)&l.convert = symbol(l.handle, "SmokeConvert");
  *(void **)&l.make_record = symbol(l.handle, "SmokeRecord");
  *(void **)&l.write_error = symbol(l.handle, "SmokeWriteError");
  *(void **)&l.share = symbol(l.handle, "SmokeShare");
  *(void **)&l.shared_count = symbol(l.handle, "SmokeSharedCount");
  *(void **)&l.allocate = symbol(l.handle, "SmokeAllocate");
  *(void **)&l.leak = symbol(l.handle, "SmokeLeak");
  *(void **)&l.grow = symbol(l.handle, "SmokeGrow");
  *(void **)&l.fill = symbol(l.handle, "SmokeFill");
  *(void **)&l.attach = symbol(l.handle, "SmokeAttach");
  *(void **)&l.detach = symbol(l.handle, "SmokeDetach");
  *(void **)&l.count = symbol(l.handle, "SmokeCount");
  *(void **)&l.thread_vars = symbol(l.handle, "SmokeUseThreadVars");
  *(void **)&l.loop = symbol(l.handle, "SmokeLoop");
  *(void **)&l.overflow = symbol(l.handle, "SmokeOverflow");
  *(void **)&l.thread_overflow = symbol(l.handle, "SmokeThreadOverflow");
  *(void **)&l.descend = symbol(l.handle, "SmokeDescend");
  return l;
}

static void work(library *l) {
  int done = l->work(20);
  if (done != 20) fail("SmokeWork(20) returned %d", done);
}

static void unload(library *l) {
  int finalized = 0;
  l->watch_finalization(&finalized);
#ifdef _WIN32
  if (!FreeLibrary((HMODULE)l->handle)) fail("FreeLibrary: error %lu", GetLastError());
#else
  if (dlclose(l->handle) != 0) fail("%s", dlerror());
#endif
  if (finalized != 1) fail("the finalization ran %d times", finalized);
}

/* ---- a record that does not fit into registers ---- */

static void check_record(void) {
  library l = load();
  record r = l.make_record(12345);
  if (r.a != 12345 || r.b != 12346 || r.c != 5) fail("SmokeRecord gave %d, %d, %d", (int)r.a, (int)r.b, (int)r.c);
  /* i386 Linux is not among the hosts: there the routine would take the address off the stack */
#if defined(__x86_64__) || (defined(_WIN32) && defined(__i386__))
  {
    record *(*make_record_at)(record *address, int64_t value);
    record *returned;
    memset(&r, 0, sizeof r);
    *(void **)&make_record_at = *(void **)&l.make_record;
    returned = make_record_at(&r, 67);
    if (returned != &r) fail("SmokeRecord returned the address %p for %p", (void *)returned, (void *)&r);
    if (r.a != 67 || r.c != 2) fail("SmokeRecord wrote %d, %d", (int)r.a, (int)r.c);
  }
#endif
  unload(&l);
}

/* ---- floating-point settings, finalization, keys ---- */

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

static void own_settings(void *unused) {
  (void)unused;
  set_fp(own_fp);
  load_and_unload("the host's own");
}

/* what a thread starts with while no library is loaded */
static fp_control thread_fp;
static void get_thread_fp(void *unused) { (void)unused; thread_fp = get_fp(); }

static void work_in_thread(void *l) {
  fp_control own = own_fp;
  expect_fp(thread_fp, "starting a thread");
  work(l);
  expect_fp(thread_fp, "the first call of a thread");
  set_fp(own);
  work(l);
  expect_fp(own, "calling from another thread");
}

static void load_in_thread(void *l) { *(library *)l = load(); }

/* the settings that the library then takes for its own threads must not reach a thread of this program */
static void load_with_own_settings(void *l) {
  set_fp(own_fp);
  load_in_thread(l);
}

static void check_keys(void) {
  int keys = free_keys(), now;
  run_thread(get_thread_fp, NULL);
  for (int i = 0; i < 50; i++) {
    library l;
    if (i % 3 == 0) l = load(); else run_thread(i % 3 == 1 ? load_in_thread : load_with_own_settings, &l);
    work(&l);
    run_thread(work_in_thread, &l);
    unload(&l);
  }
  now = free_keys();
  if (now != keys) fail("%d thread keys were free, and %d after loading and unloading 50 times", keys, now);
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

/* ---- this program's own threads ---- */

typedef struct { int (*call)(void); const char *name; } first_call;

static void make_first_call(void *data) {
  first_call *first = data;
  if (first->call() != 1) fail("%s failed as the first call of a thread", first->name);
}

static void check_first_calls(void) {
  library l = load();
  first_call raise = { l.raise, "an exception" }, convert = { l.convert, "a conversion" };
  run_thread(make_first_call, &raise);
  run_thread(make_first_call, &convert);
  unload(&l);
}

/* the library writes to the standard error file from a thread that has not called it before */
static void check_standard_error(void) {
  char text[100] = "";
  size_t length;
  FILE *file = tmpfile();
#ifdef _WIN32
  char name[MAX_PATH], folder[MAX_PATH];
  HANDLE before = GetStdHandle(STD_ERROR_HANDLE);
  SECURITY_ATTRIBUTES inherit = { sizeof inherit, NULL, TRUE };
  HANDLE to;
  if (file) fclose(file);
  GetTempPathA(sizeof folder, folder);
  GetTempFileNameA(folder, "fpc", 0, name);
  to = CreateFileA(name, GENERIC_WRITE, FILE_SHARE_READ, &inherit, CREATE_ALWAYS, 0, NULL);
  if (to == INVALID_HANDLE_VALUE) fail("CreateFile: error %lu", GetLastError());
  SetStdHandle(STD_ERROR_HANDLE, to);
#else
  int before = dup(2);
  if (!file) fail("tmpfile");
  dup2(fileno(file), 2);
#endif
  library l = load();
  first_call write_error = { l.write_error, "writing to the standard error file" };
  run_thread(make_first_call, &write_error);
  unload(&l);
#ifdef _WIN32
  SetStdHandle(STD_ERROR_HANDLE, before);
  CloseHandle(to);
  if (!(file = fopen(name, "r"))) fail("fopen");
#else
  dup2(before, 2);
  close(before);
  rewind(file);
#endif
  length = fread(text, 1, sizeof text - 1, file);
  text[length] = 0;
  fclose(file);
#ifdef _WIN32
  DeleteFileA(name);
#endif
  if (strcmp(text, "smoke error 1\n") != 0) fail("the standard error file got \"%s\"", text);
}

enum { CROWD = 8 };
static library crowd_library;
static flag crowd_ready;

static void one_of_the_crowd(void *unused) {
  (void)unused;
  set_flag(&crowd_ready);
  wait_flag(&crowd_ready, CROWD);
  crowd_library.share(200000);
  crowd_library.allocate(20000);
}

static void short_life(void *l) {
  ((library *)l)->allocate(30);
  ((library *)l)->count();
}

/* threads that come and go while others do */
static void churn(void *l) {
  for (int i = 0; i < 60; i++) run_thread(short_life, l);
}

static void check_crowd(void) {
  thread threads[CROWD];
  int count;
  crowd_library = load();
  for (int i = 0; i < CROWD; i++) threads[i] = begin_thread(one_of_the_crowd, NULL);
  for (int i = 0; i < CROWD; i++) end_thread(threads[i]);
  count = crowd_library.shared_count();
  if (count != 1) fail("a string that threads shared has the reference count %d instead of 1", count);
  crowd_library.detach();
  for (int i = 0; i < CROWD; i++) threads[i] = begin_thread(churn, &crowd_library);
  for (int i = 0; i < CROWD; i++) end_thread(threads[i]);
  work(&crowd_library);
  unload(&crowd_library);
}

#if defined(__linux__) && defined(__x86_64__)
/* stands in for the C library's own, as the program's symbols come first (it is linked with -rdynamic) */
static _Thread_local long tls_calls;
void *__tls_get_addr(void *index) {
  static void *(*real)(void *);
  if (!real) *(void **)&real = dlsym(RTLD_NEXT, "__tls_get_addr");
  tls_calls++;
  return real(index);
}
#endif

static void use_thread_vars(void *data) {
  library *l = data;
  for (int i = 0; i < 40; i++)
    if (l->thread_vars(i) != 1) fail("thread variables: the wrong result for %d", i);
}

static void check_thread_vars(void) {
  thread threads[CROWD];
  library l = load();
  for (int i = 0; i < CROWD; i++) threads[i] = begin_thread(use_thread_vars, &l);
  use_thread_vars(&l);
  for (int i = 0; i < CROWD; i++) end_thread(threads[i]);
#if defined(__linux__) && defined(__x86_64__)
  l.loop(1);
  tls_calls = 0;
  l.loop(1000);
  if (tls_calls != 1) fail("a loop over thread variables called __tls_get_addr %ld times", tls_calls);
#endif
  unload(&l);
}

/* ---- stack checking ---- */

static void overflow(void *data) {
  library *l = data;
  for (int i = 1; i <= 3; i++)
    if (l->overflow() != 1) fail("stack overflow %d of a thread was not reported", i);
  if (l->descend(16) != 1) fail("16 KB of the stack were taken for an overflow");
}

static void descend_far(void *data) {
  library *l = data;
  if (l->descend(40000) != 1) fail("40 MB of a stack of 64 MB were taken for an overflow");
  overflow(l);
}

/* The stack check keeps 16 or 32 KB free, but on a small stack less. 32 KB are too small for some systems */
static size_t small_stack(void) {
#ifdef _WIN32
  return 64 << 10;
#else
  return PTHREAD_STACK_MIN > (32 << 10) ? PTHREAD_STACK_MIN : 32 << 10;
#endif
}

static void small_overflow(void *data) {
  library *l = data;
  for (int i = 0; i < 2; i++) {
    if (l->descend(4) != 1) fail("4 KB of a small stack were taken for an overflow");
    if (l->overflow() != 1) fail("the overflow of a small stack");
  }
}

static library *other_stack_library;

/* on Windows a fiber's stack is known to the system, a coroutine's elsewhere is not */
#if defined(_WIN32)
static void *main_fiber;
static VOID CALLBACK other_stack(PVOID unused) {
  (void)unused;
  overflow(other_stack_library);
  SwitchToFiber(main_fiber);
}
static void run_on_other_stack(void) {
  void *fiber = CreateFiber(300000, other_stack, NULL);
  if (!fiber || !(main_fiber = ConvertThreadToFiber(NULL))) fail("no fiber");
  SwitchToFiber(fiber);
  DeleteFiber(fiber);
  ConvertFiberToThread();
}
#elif defined(__linux__) && defined(__GLIBC__)
static ucontext_t main_context, other_context;
static void other_stack(void) {
  if (other_stack_library->descend(500) != 1) fail("500 KB of a coroutine's stack were taken for an overflow");
}
static void run_on_other_stack(void) {
  size_t size = 1 << 20;
  char *stack = malloc(size);
  if (!stack || getcontext(&other_context) != 0) fail("no coroutine");
  other_context.uc_stack.ss_sp = stack;
  other_context.uc_stack.ss_size = size;
  other_context.uc_link = &main_context;
  makecontext(&other_context, other_stack, 0);
  if (swapcontext(&main_context, &other_context) != 0) fail("swapcontext");
  free(stack);
}
#else
static void run_on_other_stack(void) { }
#endif

static void other_stack_first(void *l) {
  run_on_other_stack();
  overflow(l);
}

static void check_overflow(void) {
  library l = load();
  other_stack_library = &l;
  overflow(&l);
  run_thread(overflow, &l);
  end_thread(begin_thread_with(256 << 10, overflow, &l));
  end_thread(begin_thread_with(64 << 20, descend_far, &l));
  end_thread(begin_thread_with(small_stack(), small_overflow, &l));
  if (l.thread_overflow() != 1) fail("the stack of a thread that the library starts");
  run_on_other_stack();
  overflow(&l);
  run_thread(other_stack_first, &l);
  unload(&l);
}

/* a conversion right after detaching, while the memory of the converters that the thread had is in use for something
   else */
static void convert_after_detaching(library *l) {
  void *blocks[64];
  for (int i = 0; i < 64; i++) {
    size_t size = 16 * (size_t)(i + 1);
    if (!(blocks[i] = malloc(size))) fail("malloc");
    memset(blocks[i], 0xff, size);
  }
  if (l->convert() != 1) fail("a conversion failed after detaching");
  for (int i = 0; i < 64; i++) free(blocks[i]);
}

static void attach_and_detach(void *data) {
  library *l = data;
  for (int i = 0; i < 2000; i++) {
    if (i & 1) l->attach();
    short_life(l);
    l->detach();
    convert_after_detaching(l);
    l->detach();
  }
}

enum { IDLE = 100 };
static library idle_library;
static flag idle_ready, idle_turn, idle_end;

/* uses the library when its turn comes, detaches and lives on */
static void use_and_stay(void *turn) {
  /* a thread's first use of C's heap can reserve a lot */
  free(malloc(1));
  set_flag(&idle_ready);
  wait_flag(&idle_turn, (int)(intptr_t)turn);
  idle_library.fill();
  idle_library.count();
  idle_library.detach();
  set_flag(&idle_turn);
  wait_flag(&idle_end, 1);
}

static void check_detached_threads(void) {
  thread threads[IDLE];
  long level;
  idle_library = load();
  for (int i = 0; i < IDLE; i++) threads[i] = begin_thread(use_and_stay, (void *)(intptr_t)(i + 1));
  wait_flag(&idle_ready, IDLE);
  level = memory_level();
  set_flag(&idle_turn);
  wait_flag(&idle_turn, IDLE + 1);
  expect_level(level, 4096, "100 threads that used the library and detached");
  set_flag(&idle_end);
  for (int i = 0; i < IDLE; i++) end_thread(threads[i]);
  unload(&idle_library);
}

static void grow(void *l) { ((library *)l)->grow(); }

static library left;
static flag leaked, gone;
static int round_number;

/* leaves memory allocated in the library and stays, but detached */
static void leak_and_stay(void *unused) {
  (void)unused;
  left.leak(1000000);
  left.leak(100000);
  left.detach();
  set_flag(&leaked);
  wait_flag(&gone, round_number);
}

static void unload_under_detached_thread(void) {
  thread other;
  round_number++;
  left = load();
  other = begin_thread(leak_and_stay, NULL);
  wait_flag(&leaked, round_number);
  unload(&left);
  set_flag(&gone);
  end_thread(other);
}

static void check_levels(void) {
  library l = load();
  long level;
  for (int i = 0; i < 50; i++) run_thread(short_life, &l);
  level = memory_level();
  for (int i = 0; i < 500; i++) run_thread(short_life, &l);
  expect_level(level, 4096, "starting 500 threads");
  for (int i = 0; i < 500; i++) run_thread(grow, &l);
  expect_level(level, 4096, "growing a string in 500 threads");
  run_thread(attach_and_detach, &l);
  level = memory_level();
  run_thread(attach_and_detach, &l);
  expect_level(level, 4096, "attaching and detaching 2000 times");
  unload(&l);
  for (int i = 0; i < 220; i++) {
    if (i == 20) level = memory_level();
    l = load();
    l.leak(100000);
    run_thread(short_life, &l);
    unload(&l);
  }
  expect_level(level, 4096, "loading and unloading 200 times");
  unload_under_detached_thread();
  level = memory_level();
  for (int i = 0; i < 20; i++) unload_under_detached_thread();
  expect_level(level, 4096, "unloading 20 times under a thread that detached");
}

/* one thread loads the library and ends, another uses it, a third unloads it while a fourth is still attached */
static library passed_on;
static flag attached, unloaded;

static void load_only(void *unused) { (void)unused; passed_on = load(); work(&passed_on); }
static void unload_only(void *unused) { (void)unused; unload(&passed_on); }
static void outlive(void *unused) {
  (void)unused;
  short_life(&passed_on);
  set_flag(&attached);
  wait_flag(&unloaded, 1);
}

static void check_passing_on(void) {
  thread survivor;
  run_thread(load_only, NULL);
  work(&passed_on);
  survivor = begin_thread(outlive, NULL);
  wait_flag(&attached, 1);
  run_thread(unload_only, NULL);
  set_flag(&unloaded);
  end_thread(survivor);
}

int main(int argc, char **argv) {
  if (argc != 2) return 2;
  path = argv[1];
  expect_no_text_relocations();
  load_and_unload("the default");
  run_thread(own_settings, NULL);
  check_keys();
  check_first_calls();
  check_record();
  check_standard_error();
  check_crowd();
  check_passing_on();
  check_thread_vars();
  check_overflow();
  check_levels();
  check_detached_threads();
  printf("library ok\n");
  return 0;
}
