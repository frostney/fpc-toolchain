/* host.c LIBRARY: a C program that loads smokelib, for the smoke row <host>:library (scripts/smoke.sh and smoke.ps1).
   It checks that the library
   - leaves the floating-point control registers as they are: loaded, called and unloaded by a thread with the default
     settings and by one with settings of its own, and called by a thread other than the one that loaded it
   - runs its finalization once each time it is unloaded
   - gives its thread keys and its memory back when it is unloaded, also when the thread that loaded it has ended
   - has no text relocations (ELF)
   - works in threads that this program starts, whatever they call first, also when several call at once, and gives
     back what it kept for a thread that ended or detached
   - keeps many thread variables apart and, on x86_64 Linux, does not call the C library for them
   - on x86_64 Linux, takes almost nothing of the C library's reserve for thread variables, and gives back the memory of
     its own: when a thread ends, whatever other destructors do then, and of all threads when it is unloaded
   - returns a record that does not fit into registers and, on x86, its address, which a caller built with Microsoft's
     compiler reads it through
   - reports a stack overflow, on the main thread and on threads that this program starts with stacks of different
     sizes, and nothing else as one, also on a stack that is not the thread's. The routine that overflows has stack
     checking in every build. On Windows that adds no checks: the system finds the overflow at the stack's guard page
   - finds the callers of a raise and of a backtrace, on a thread's own stack and on a coroutine's, also when a frame
     points to the end of that stack, and does not change errno by that
   and prints "library ok". Before each check it prints its name, so that the log of a crash names the check. On Windows
   it also prints the place of most crashes, but not when the stack was full. */
#define _GNU_SOURCE
#ifdef __APPLE__
/* for ucontext.h */
#define _XOPEN_SOURCE 700
#define _DARWIN_C_SOURCE
#endif
#define _CRT_SECURE_NO_WARNINGS
#include <errno.h>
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
#include <signal.h>
#include <sys/mman.h>
#include <unistd.h>
#endif
#ifdef __linux__
#ifdef __x86_64__
#include <cpuid.h>
#endif
#include <link.h>
#include <sys/resource.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <ucontext.h>
#endif
#ifdef __APPLE__
#include <mach/mach.h>
#include <ucontext.h>
#endif

#if defined(__linux__) && defined(__x86_64__)
/* the library allocates its thread variables itself */
#define OWN_THREAD_BLOCKS
#endif

static const char *path;
/* the check that runs, printed at once: a crash can leave nothing else behind */
static const char *check = "none";
#define CHECK(call) (check = #call, printf("%s\n", check), fflush(stdout), call)

static void fail(const char *format, ...) {
  va_list arguments;
  va_start(arguments, format);
  printf("library FAIL in %s: ", check);
  vprintf(format, arguments);
  printf("\n");
  va_end(arguments);
  fflush(stdout);
  _Exit(1);
}

#ifdef _WIN32
/* ---- where the process crashes ---- */

/* where the library was loaded last */
static char *library_start, *library_end;

/* appends the address as module+offset. GetModuleHandleEx would take the loader's lock, which the thread that crashed
   or another one can hold */
static void add_place(char *text, size_t size, void *address) {
  size_t used = strlen(text);
  char name[MAX_PATH] = "";
  MEMORY_BASIC_INFORMATION memory;
  int loaded = VirtualQuery(address, &memory, sizeof memory) && memory.State == MEM_COMMIT && memory.Type == MEM_IMAGE;
  if (loaded && GetMappedFileNameA(GetCurrentProcess(), address, name, sizeof name))
    snprintf(text + used, size - used, " %s+0x%llx", strrchr(name, '\\') ? strrchr(name, '\\') + 1 : name,
             (unsigned long long)((char *)address - (char *)memory.AllocationBase));
  else
    snprintf(text + used, size - used, " %p%s", address,
             !loaded && (char *)address >= library_start && (char *)address < library_end
                 ? " (in the unloaded library)" : "");
}

static LONG CALLBACK report_crash(EXCEPTION_POINTERS *crash) {
  /* not on the stack, which can be almost full */
  static char text[8000];
  static void *frames[60];
  static volatile LONG reporter;
  EXCEPTION_RECORD *record = crash->ExceptionRecord;
  size_t used;
  DWORD written;
  LONG reported_by;
  int count;
  switch (record->ExceptionCode) {
    /* a stack overflow is not here: the library handles it, and without room for that no handler runs at all */
    case EXCEPTION_ACCESS_VIOLATION: case EXCEPTION_IN_PAGE_ERROR:
    case EXCEPTION_ILLEGAL_INSTRUCTION: case EXCEPTION_PRIV_INSTRUCTION: case EXCEPTION_DATATYPE_MISALIGNMENT:
    case EXCEPTION_INT_DIVIDE_BY_ZERO: case EXCEPTION_INT_OVERFLOW: case EXCEPTION_FLT_DENORMAL_OPERAND:
    case EXCEPTION_FLT_DIVIDE_BY_ZERO: case EXCEPTION_FLT_INEXACT_RESULT: case EXCEPTION_FLT_INVALID_OPERATION:
    case EXCEPTION_FLT_OVERFLOW: case EXCEPTION_FLT_STACK_CHECK: case EXCEPTION_FLT_UNDERFLOW:
    case 0xC00002B4: case 0xC00002B5: /* the same from SSE instructions */
      break;
    default:
      return EXCEPTION_CONTINUE_SEARCH;
  }
  reported_by = InterlockedCompareExchange(&reporter, (LONG)GetCurrentThreadId(), 0);
  /* when a second thread crashes, it would end the process before the first has written its report. But that one goes
     on if it crashes in here */
  if (reported_by != 0 && reported_by != (LONG)GetCurrentThreadId()) Sleep(2000);
  if (reported_by != 0) return EXCEPTION_CONTINUE_SEARCH;
  snprintf(text, sizeof text, "library CRASH: exception %08lx in thread %lu during %s, at", record->ExceptionCode,
           GetCurrentThreadId(), check);
  add_place(text, sizeof text, record->ExceptionAddress);
  used = strlen(text);
  if (record->ExceptionCode == EXCEPTION_ACCESS_VIOLATION || record->ExceptionCode == EXCEPTION_IN_PAGE_ERROR)
    snprintf(text + used, sizeof text - used, ", %s %p",
             record->ExceptionInformation[0] == 8   ? "executing"
             : record->ExceptionInformation[0] == 0 ? "reading"
                                                    : "writing",
             (void *)record->ExceptionInformation[1]);
  strcat(text, "; stack:");
  count = CaptureStackBackTrace(0, sizeof frames / sizeof *frames, frames, NULL);
  for (int i = 0; i < count; i++) add_place(text, sizeof text, frames[i]);
  if (strlen(text) + 2 < sizeof text) strcat(text, "\n");
  WriteFile(GetStdHandle(STD_OUTPUT_HANDLE), text, (DWORD)strlen(text), &written, NULL);
  return EXCEPTION_CONTINUE_SEARCH;
}
#endif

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
  int (*stack_checking)(void);
  int (*walk)(int depth, int kind);
  int (*c_variables)(void);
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
  {
    MODULEINFO info;
    if (!GetModuleInformation(GetCurrentProcess(), (HMODULE)l.handle, &info, sizeof info)) fail("GetModuleInformation");
    library_start = info.lpBaseOfDll;
    library_end = library_start + info.SizeOfImage;
  }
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
  *(void **)&l.stack_checking = symbol(l.handle, "SmokeStackChecking");
  *(void **)&l.walk = symbol(l.handle, "SmokeWalk");
#ifdef OWN_THREAD_BLOCKS
  *(void **)&l.c_variables = symbol(l.handle, "SmokeCVariables");
#endif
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

#ifdef OWN_THREAD_BLOCKS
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
#ifdef OWN_THREAD_BLOCKS
  l.loop(1);
  tls_calls = 0;
  l.loop(1000);
  if (tls_calls != 0) fail("a loop over thread variables called __tls_get_addr %ld times", tls_calls);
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

/* The stack check keeps 16 or 32 KB free, but on a small stack less. On Windows, the room
   that the library asks for is not smaller on a small stack. 32 KB are too small for some systems */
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
  /* A program that calls the library on a fiber of its own asks for the room to handle an overflow. On threads the
     library does. Without it, Windows leaves about 12 KB, and one exception takes more than that where the system uses
     AMX: the saved registers alone then take more than 11 KB, and the process ends without a message */
  ULONG room = 32 << 10;
  (void)unused;
  if (!SetThreadStackGuarantee(&room)) fail("SetThreadStackGuarantee: error %lu", GetLastError());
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

/* ---- the frames of the callers ---- */

/* a raise finds at most 16 callers, so only the one with few calls goes to the end of the stack */
static void walk(library *l, const char *where) {
  for (int kind = 0; kind < 3; kind++)
    for (int depth = 0; depth <= 20; depth += 20) {
      int found = l->walk(depth, kind), expected = depth + 1;
      if (kind == 0 && expected > 16) expected = 16;
      if (found < expected) fail("walk %d of %d calls %s returned %d", kind, depth, where, found);
    }
}

static library *walk_library;
/* the end of the stack that walk_to_end runs on */
static char *walk_end;

/* A frame has its caller's address, but in C code anything can be there, and in the first routine on a coroutine's
   stack it is up to who made the stack */
static void walk_to_end(void) {
  void *volatile *frame = __builtin_frame_address(0);
  void *saved = *frame;
  walk(walk_library, "near the end of a stack");
#if !defined(_WIN64)
  *frame = walk_end;
  walk(walk_library, "to the end of a stack");
  *frame = walk_end - sizeof(void *);
  walk(walk_library, "to the last word of a stack");
#endif
  *frame = saved;
}

#ifdef _WIN32
static void *walk_fiber;
static VOID CALLBACK find_end(PVOID unused) {
  (void)unused;
  walk_end = ((NT_TIB *)NtCurrentTeb())->StackBase;
  SwitchToFiber(walk_fiber);
}
#ifdef __x86_64__
/* Goes on at the end of the stack in walk_at_end. It has no unwind data, so a walk takes the words up to the stack's end
   for return addresses. The fiber's first routine is overwritten and can't be returned to */
void walk_from_end(void *end);
__asm__(".text\n"
        ".globl walk_from_end\n"
        "walk_from_end:\n"
        "  leaq -48(%rcx), %rsp\n"
        "  call walk_at_end\n"
        "  int3\n");
void walk_at_end(void) {
  for (int i = 1; i <= 6; i++) ((void *volatile *)walk_end)[-i] = (void *)(uintptr_t)(0x1230 + i);
  walk(walk_library, "from a routine without unwind data");
  SwitchToFiber(walk_fiber);
}
#endif
static VOID CALLBACK walk_on_fiber(PVOID unused) {
  (void)unused;
  walk_to_end();
#ifdef __x86_64__
  walk_from_end(walk_end);
#endif
  SwitchToFiber(walk_fiber);
}
static void walk_elsewhere(void) {
  void *fibers[100], *fiber;
  int count = 0;
  if (!(walk_fiber = ConvertThreadToFiber(NULL))) fail("no fiber");
  /* until one lies below memory that can't be read. The next one of this size gets its place */
  for (;;) {
    MEMORY_BASIC_INFORMATION above;
    if (!(fiber = CreateFiber(65536, find_end, NULL))) fail("no fiber");
    SwitchToFiber(fiber);
    if (!VirtualQuery(walk_end, &above, sizeof above)) fail("VirtualQuery");
    if (above.State != MEM_COMMIT || count == 100) break;
    fibers[count++] = fiber;
  }
  DeleteFiber(fiber);
  if (!(fiber = CreateFiber(65536, walk_on_fiber, NULL))) fail("no fiber");
  SwitchToFiber(fiber);
  DeleteFiber(fiber);
  while (count > 0) DeleteFiber(fibers[--count]);
  ConvertFiberToThread();
}
#elif defined(__GLIBC__) || defined(__APPLE__)
static void walk_elsewhere(void) {
  static ucontext_t from, coroutine;
  size_t size = 1 << 20, page = (size_t)sysconf(_SC_PAGESIZE);
  char *stack = mmap(NULL, size + 2 * page, PROT_NONE, MAP_PRIVATE | MAP_ANON, -1, 0);
  if (stack == MAP_FAILED || mprotect(stack + page, size, PROT_READ | PROT_WRITE) != 0) fail("no stack");
  walk_end = stack + page + size;
  if (getcontext(&coroutine) != 0) fail("getcontext");
  coroutine.uc_stack.ss_sp = stack + page;
  coroutine.uc_stack.ss_size = size;
  coroutine.uc_link = &from;
  makecontext(&coroutine, walk_to_end, 0);
  if (swapcontext(&from, &coroutine) != 0) fail("swapcontext");
  munmap(stack, size + 2 * page);
}
#else
static void walk_elsewhere(void) { }
#endif

#ifndef _WIN32
static void *walk_in_own_stack(void *unused) {
  walk_to_end();
  return unused;
}
#endif

/* a thread whose own stack has nothing readable after it */
static void walk_to_end_in_thread(void) {
#ifndef _WIN32
  size_t size = 1 << 20, page = (size_t)sysconf(_SC_PAGESIZE);
  char *stack = mmap(NULL, size + page, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
  pthread_attr_t attributes;
  thread t;
  if (stack == MAP_FAILED || mprotect(stack + size, page, PROT_NONE) != 0) fail("no stack");
  walk_end = stack + size;
  if (pthread_attr_init(&attributes) != 0 || pthread_attr_setstack(&attributes, stack, size) != 0) fail("setstack");
  if (pthread_create(&t, &attributes, walk_in_own_stack, NULL) != 0) fail("pthread_create");
  pthread_attr_destroy(&attributes);
  end_thread(t);
  munmap(stack, size + page);
#endif
}

static void walk_in_thread(void *l) {
  walk_elsewhere();
  walk(l, "after a coroutine");
}

static void check_walks(void) {
  library l = load();
  walk_library = &l;
  walk(&l, "on the main thread");
  run_thread(walk_in_thread, &l);
  walk_in_thread(&l);
  walk_to_end_in_thread();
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

/* ---- the memory of thread variables ---- */

#ifdef OWN_THREAD_BLOCKS

/* the library uses 28 KB for each thread */

/* threads that are there before the library is loaded and after it is unloaded, again and again. The last one never
   calls it */
enum { ROUNDS = 200, STAYING = 4 };
static library comes_and_goes;
static flag stay_turn, stay_done;

static void stay(void *number) {
  for (int i = 1; i <= ROUNDS; i++) {
    wait_flag(&stay_turn, i);
    if ((intptr_t)number < STAYING) {
      for (int n = 1; n <= 3; n++) {
        int count = comes_and_goes.count();
        if (count != n) fail("load %d: a new thread variable has the value %d instead of %d", i, count, n);
      }
      /* a thread that has not detached leaves its part of the heap behind, so this is not repeated */
      if (i <= 10) work(&comes_and_goes);
    }
    set_flag(&stay_done);
  }
  wait_flag(&stay_turn, ROUNDS + 1);
}

static void check_unloading_under_threads(void) {
  thread threads[STAYING];
  long level = 0;
  stay_turn = stay_done = 0;
  for (int i = 0; i < STAYING; i++) threads[i] = begin_thread(stay, (void *)(intptr_t)(i + 1));
  for (int i = 1; i <= ROUNDS; i++) {
    comes_and_goes = load();
    set_flag(&stay_turn);
    wait_flag(&stay_done, i * STAYING);
    unload(&comes_and_goes);
    if (i == 20) level = memory_level();
  }
  expect_level(level, 1024, "unloading 180 times under 3 threads that used the library");
  set_flag(&stay_turn);
  for (int i = 0; i < STAYING; i++) end_thread(threads[i]);
}

/* destructors of the program that use the library at the end of a thread: they run before the library's and after it,
   up to four times */
static library ending;
static pthread_key_t end_keys[2];
static _Thread_local int ends, last_count;

static void use_at_end(void *key) {
  int count = ending.count();
  ends++;
  if (ends <= 2 && count != last_count + 1)
    fail("the end of a thread: a thread variable has the value %d instead of %d", count, last_count + 1);
  last_count = count;
  if (ending.raise() != 1) fail("the end of a thread: an exception");
  ending.allocate(10);
  if (ends <= 6 && pthread_setspecific(*(pthread_key_t *)key, key) != 0) fail("pthread_setspecific");
}

static void use_and_end(void *unused) {
  (void)unused;
  pthread_setspecific(end_keys[0], &end_keys[0]);
  pthread_setspecific(end_keys[1], &end_keys[1]);
  ending.allocate(10);
  for (int i = 0; i < 10; i++) last_count = ending.count();
}

/* threads that use the library's variables and nothing else of it */
static void only_count(void *l) { ((library *)l)->count(); }

static void check_ends_of_threads(void) {
  long level = 0;
  if (pthread_key_create(&end_keys[0], use_at_end) != 0) fail("pthread_key_create");
  ending = load();
  if (pthread_key_create(&end_keys[1], use_at_end) != 0) fail("pthread_key_create");
  for (int i = 0; i < 300; i++) {
    if (i == 50) level = memory_level();
    run_thread(use_and_end, NULL);
  }
  expect_level(level, 2048, "250 threads whose destructors used the library");
  for (int i = 0; i < 1000; i++) {
    if (i == 200) level = memory_level();
    run_thread(only_count, &ending);
  }
  expect_level(level, 2048, "800 threads that used a thread variable only");
  pthread_key_delete(end_keys[0]);
  pthread_key_delete(end_keys[1]);
  unload(&ending);
}

/* two libraries that have the same names for everything */
static library twins[2];
static flag twins_ready, twin_gone;

static void use_twins(void *unused) {
  (void)unused;
  for (int i = 1; i <= 50; i++)
    for (int k = 0; k < 2; k++) {
      int count = twins[k].count();
      if (count != i) fail("two libraries: number %d counted %d calls instead of %d", k + 1, count, i);
    }
  work(&twins[0]);
  work(&twins[1]);
  set_flag(&twins_ready);
  wait_flag(&twin_gone, 1);
  work(&twins[1]);
}

static void check_two_libraries(void) {
  char other[4096], command[9000];
  const char *first = path;
  thread threads[4];
  snprintf(other, sizeof other, "%s.%ld", path, (long)getpid());
  snprintf(command, sizeof command, "cp '%s' '%s'", path, other);
  if (system(command) != 0) fail("%s", command);
  twins[0] = load();
  path = other;
  twins[1] = load();
  path = first;
  if (twins[0].handle == twins[1].handle) fail("two libraries: loaded only one");
  for (int i = 0; i < 4; i++) threads[i] = begin_thread(use_twins, NULL);
  wait_flag(&twins_ready, 4);
  unload(&twins[0]);
  set_flag(&twin_gone);
  for (int i = 0; i < 4; i++) end_thread(threads[i]);
  work(&twins[1]);
  unload(&twins[1]);
  remove(other);
}

/* waits for a child process that ran body and returns its exit code */
static int run_process(void (*body)(library *), library *l) {
  int status;
  pid_t child;
  fflush(stdout);
  child = fork();
  if (child < 0) fail("fork");
  if (child == 0) {
    body(l);
    fflush(stdout);
    _exit(0);
  }
  if (waitpid(child, &status, 0) != child) fail("waitpid");
  if (WIFSIGNALED(status)) fail("a child process ended with signal %d", WTERMSIG(status));
  return WEXITSTATUS(status);
}

static int count_before_fork;

static void live_in_child(library *l) {
  int count = l->count();
  if (count != count_before_fork + 1) fail("a child process: a thread variable has the value %d instead of %d", count,
    count_before_fork + 1);
  work(l);
  for (int i = 0; i < 50; i++) run_thread(short_life, l);
  unload(l);
  *l = load();
  if ((count = l->count()) != 1) fail("a child process: a new thread variable has the value %d", count);
  unload(l);
}

static void fork_here(void *l) {
  for (int i = 0; i < 5; i++) count_before_fork = ((library *)l)->count();
  if (run_process(live_in_child, l) != 0) fail("a child process");
  if (((library *)l)->count() != count_before_fork + 1) fail("a child process changed its parent's thread variable");
}

static flag no_memory_ready, no_memory;
static void use_without_memory(void *l) {
  set_flag(&no_memory_ready);
  wait_flag(&no_memory, 1);
  ((library *)l)->count();
}

/* a thread's first use when there is no memory for its variables */
static void run_out_of_memory(library *l) {
  struct rlimit limit = { 4096, 4096 };
  thread t = begin_thread(use_without_memory, l);
  wait_flag(&no_memory_ready, 1);
  if (setrlimit(RLIMIT_AS, &limit) != 0) fail("setrlimit");
  set_flag(&no_memory);
  pthread_join(t, NULL);
}

/* A child process unloads the library while threads of its parent, which the child does not have, are ending. They do
   not use the heap: the child would wait for a lock that one of them held, as it does with the C library's */
static flag crowd_ready, crowd_end;
static void end_with_others(void *l) {
  ((library *)l)->count();
  set_flag(&crowd_ready);
  wait_flag(&crowd_end, 1);
}

static void unload_in_child(library *l) {
  alarm(20);
  if (dlclose(l->handle) != 0) fail("%s", dlerror());
}

static void check_fork_while_threads_end(void) {
  enum { THREADS = 16 };
  library l = load();
  for (int i = 0; i < 100; i++) {
    thread threads[THREADS];
    crowd_ready = crowd_end = 0;
    for (int k = 0; k < THREADS; k++) threads[k] = begin_thread(end_with_others, &l);
    wait_flag(&crowd_ready, THREADS);
    set_flag(&crowd_end);
    if (run_process(unload_in_child, &l) != 0) fail("a child process while threads end");
    for (int k = 0; k < THREADS; k++) end_thread(threads[k]);
  }
  unload(&l);
}

static void check_processes(void) {
  library l = load();
  int code;
  fork_here(&l);
  run_thread(fork_here, &l);
  if (freopen("/dev/null", "w", stderr) == NULL) fail("/dev/null");
  code = run_process(run_out_of_memory, &l);
  if (code != 226) fail("without memory for a thread's variables, the process ended with the code %d", code);
  work(&l);
  unload(&l);
}

/* a signal handler that uses the library, also before its thread did, and while the thread does so for the first
   time */
static library interrupted;
static flag handled;
static void on_signal(int signal) {
  int saved = errno;
  (void)signal;
  interrupted.loop(3);
  interrupted.count();
  set_flag(&handled);
  errno = saved;
}

static flag signal_ready;
static void wait_for_signal(void *unused) {
  int count;
  (void)unused;
  set_flag(&signal_ready);
  wait_flag(&handled, 1);
  count = interrupted.count();
  if (count != 2) fail("a thread variable has the value %d after a signal handler used it", count);
  work(&interrupted);
}

static void first_use_under_signals(void *unused) {
  int first, second;
  (void)unused;
  first = interrupted.count();
  second = interrupted.count();
  if (first < 1 || second <= first) fail("under signals, a thread variable had the values %d and %d", first, second);
}

/* The same after every single instruction of the call that allocates a thread's variables: with the processor's trap
   flag, each one ends with a signal. The handler uses the library after the instruction step.at. It also compares the
   registers before and after that call, which the compiler does not expect to change any */
static _Thread_local int allocating_variables;

/* the C library calls these two for itself as well. A signal handler must not */
extern void *__libc_malloc(size_t size);
extern void *__libc_calloc(size_t count, size_t size);
void *malloc(size_t size) {
  if (allocating_variables) fail("a thread's first use called malloc");
  return __libc_malloc(size);
}
void *calloc(size_t count, size_t size) {
  if (allocating_variables) fail("a thread's first use called calloc");
  return __libc_calloc(count, size);
}

typedef struct {
  greg_t general[REG_RSP + 1];
  char x87[136], xmm[256], extended[4096];
} registers;

static struct {
  int at, now, first, last, count;
  greg_t returns;
  registers before;
} step;

static void read_registers(const ucontext_t *context, registers *r) {
  const char *state = (const char *)context->uc_mcontext.fpregs;
  uint32_t extended, size, offset, c, d;
  uint64_t parts = 0;
  memset(r, 0, sizeof *r);
  memcpy(r->general, context->uc_mcontext.gregs, sizeof r->general);
  /* the kernel's layout: the state as fxsave writes it, with a mark at 464 when the rest of xsave's follows */
  memcpy(&extended, state + 464, sizeof extended);
  if (extended == 0x46505853) memcpy(&parts, state + 512, sizeof parts);
  /* control, status and tags, then the registers. Behind them is the last instruction of the FPU */
  memcpy(r->x87, state, 6);
  memcpy(r->x87 + 8, state + 32, 128);
  memcpy(r->xmm, state + 160, sizeof r->xmm);
  /* the upper halves of ymm0 to ymm15 and what AVX-512 adds, as far as the thread uses it */
  for (unsigned i = 2; i < 8; i++)
    if (parts >> i & 1) {
      __cpuid_count(13, i, size, offset, c, d);
      if (offset < 576 || offset - 576 + size > sizeof r->extended) fail("the processor's part %u is at %u", i, offset);
      memcpy(r->extended + offset - 576, state + offset, size);
    }
}

static void on_step(int signal, siginfo_t *info, void *context) {
  int saved = errno;
  greg_t next = ((ucontext_t *)context)->uc_mcontext.gregs[REG_RIP];
  const unsigned char *code = (const unsigned char *)next;
  (void)signal;
  (void)info;
  allocating_variables = 0;
  step.now++;
  if (!step.first && code[0] == 0xe8 && (code[5] == 0xeb || code[5] == 0xe9)) {
    /* the call, and the jump back into the routine behind it */
    read_registers(context, &step.before);
    step.first = step.now;
    step.returns = next + 5;
  } else if (step.first && !step.last && next == step.returns) {
    registers after;
    read_registers(context, &after);
    if (memcmp(&after, &step.before, sizeof after) != 0) fail("a thread's first use changed a register");
    step.last = step.now;
  }
  if (step.now == step.at) step.count = interrupted.count();
  allocating_variables = step.first && !step.last;
  errno = saved;
}

static void first_use_by_steps(void *unused) {
  static const char values[32] = "thread variables in a library";
  int count;
  (void)unused;
  __asm__ volatile("fld1\n\tfldpi");
  if (__builtin_cpu_supports("avx512f"))
    __asm__ volatile("vbroadcasti64x4 %0, %%zmm0\n\tvmovdqa64 %%zmm0, %%zmm15\n\tvmovdqa64 %%zmm0, %%zmm31\n\t"
      "kmovw %1, %%k1\n\tkmovw %1, %%k7" : : "m"(values), "r"(0x5a5a) : "xmm0", "xmm15");
  else if (__builtin_cpu_supports("avx"))
    __asm__ volatile("vmovdqu %0, %%ymm0\n\tvmovdqu %0, %%ymm7\n\tvmovdqu %0, %%ymm15" : : "m"(values)
      : "xmm0", "xmm7", "xmm15");
  else
    __asm__ volatile("movdqu %0, %%xmm0\n\tmovdqu %0, %%xmm7\n\tmovdqu %0, %%xmm15" : : "m"(values)
      : "xmm0", "xmm7", "xmm15");
  __asm__ volatile("lea -128(%%rsp), %%rsp\n\tpushfq\n\torq $0x100, (%%rsp)\n\tpopfq\n\tlea 128(%%rsp), %%rsp"
    : : : "cc", "memory");
  interrupted.count();
  __asm__ volatile("lea -128(%%rsp), %%rsp\n\tpushfq\n\tandq $~0x100, (%%rsp)\n\tpopfq\n\tlea 128(%%rsp), %%rsp"
    : : : "cc", "memory");
  __asm__ volatile("fstp %st(0)\n\tfstp %st(0)");
  count = interrupted.count();
  if (count != 2 + (step.count > 0))
    fail("a thread variable has the value %d after a signal handler used it at step %d", count, step.at);
}

static void check_every_step(void) {
  struct sigaction action = { .sa_sigaction = on_step, .sa_flags = SA_SIGINFO }, old;
  int first, last, overlaps = 0;
  long level;
  sigaction(SIGTRAP, &action, &old);
  memset(&step, 0, sizeof step);
  run_thread(first_use_by_steps, NULL);
  first = step.first;
  last = step.last;
  if (!last) fail("a thread's first use did not allocate its variables");
  level = memory_level();
  for (int at = first; at <= last; at++) {
    memset(&step, 0, sizeof step);
    step.at = at;
    run_thread(first_use_by_steps, NULL);
    /* the handler was the first, and the thread went on with its own first use */
    if (step.count == 1 && step.last) overlaps++;
  }
  sigaction(SIGTRAP, &old, NULL);
  if (getenv("SMOKE_VERBOSE")) printf("a signal handler was first at %d of %d steps\n", overlaps, last - first + 1);
  if (overlaps < 100) fail("a signal handler was first at only %d of %d steps", overlaps, last - first + 1);
  expect_level(level, 2048, "a signal at every step of an allocation");
}

static void check_signals(void) {
  struct sigaction action = { .sa_handler = on_signal, .sa_flags = SA_RESTART }, ignore = { .sa_handler = SIG_IGN };
  struct itimerval often = { { 0, 100 }, { 0, 100 } }, never = { { 0, 0 }, { 0, 0 } };
  thread t;
  long level;
  signal_ready = handled = 0;
  interrupted = load();
  sigaction(SIGUSR1, &action, NULL);
  sigaction(SIGPROF, &action, NULL);
  t = begin_thread(wait_for_signal, NULL);
  wait_flag(&signal_ready, 1);
  pthread_kill(t, SIGUSR1);
  end_thread(t);
  check_every_step();
  /* with stack checking, a thread's first call asks the C library for the thread's stack. That can allocate memory, so
     it must not be in a handler that interrupted malloc */
  if (!interrupted.stack_checking()) {
    level = memory_level();
    setitimer(ITIMER_PROF, &often, NULL);
    for (int i = 0; i < 3000; i++) run_thread(first_use_under_signals, NULL);
    setitimer(ITIMER_PROF, &never, NULL);
    sigaction(SIGPROF, &ignore, NULL);
    expect_level(level, 2048, "3000 threads under signals");
  }
  work(&interrupted);
  unload(&interrupted);
}

/* the thread variables of C code in the library, and what the library takes of the C library's reserve */
static void use_c_variables(void *l) {
  for (int i = 1; i <= 5; i++) {
    int value = ((library *)l)->c_variables();
    if (value != 1000 + i) fail("a thread variable of C code has the value %d instead of %d", value, 1000 + i);
  }
}

static int find_library(struct dl_phdr_info *info, size_t size, void *base) {
  (void)size;
  if (info->dlpi_addr != ((struct link_map *)base)->l_addr) return 0;
  for (int i = 0; i < info->dlpi_phnum; i++)
    if (info->dlpi_phdr[i].p_type == PT_TLS) return (int)info->dlpi_phdr[i].p_memsz + 1;
  return 1;
}

static void check_other_thread_variables(void) {
  struct link_map *map;
  library l = load();
  int size;
  for (int i = 0; i < 4; i++) run_thread(use_c_variables, &l);
  use_c_variables(&l);
  if (dlinfo(l.handle, RTLD_DI_LINKMAP, &map) != 0) fail("dlinfo");
  size = dl_iterate_phdr(find_library, map) - 1;
  if (size < 8 || size > 256) fail("the library needs %d bytes of the C library's thread variables", size);
  unload(&l);
}

/* the program has all keys when it loads the library, so the library gets none */
static void check_without_key(void) {
  static pthread_key_t keys[4096];
  int count = 0;
  long level = 0;
  library l;
  while (count < 4096 && pthread_key_create(&keys[count], NULL) == 0) count++;
  l = load();
  for (int i = 0; i < 1000; i++) {
    if (i == 200) level = memory_level();
    run_thread(only_count, &l);
  }
  expect_level(level, 2048, "800 threads of a program that has all thread keys");
  unload(&l);
  while (count > 0) pthread_key_delete(keys[--count]);
}

static void check_blocks(void) {
  /* the C library allocates memory for the value of a key when there are 32 before it */
  static pthread_key_t keys[40];
  check_other_thread_variables();
  check_unloading_under_threads();
  check_two_libraries();
  check_processes();
  check_fork_while_threads_end();
  check_ends_of_threads();
  check_signals();
  for (int i = 0; i < 40; i++)
    if (pthread_key_create(&keys[i], NULL) != 0) fail("pthread_key_create");
  check_unloading_under_threads();
  check_ends_of_threads();
  check_signals();
  for (int i = 0; i < 40; i++) pthread_key_delete(keys[i]);
  check_without_key();
}

#else
static void check_blocks(void) { }
#endif

int main(int argc, char **argv) {
  if (argc != 2) return 2;
  path = argv[1];
#ifdef _WIN32
  AddVectoredExceptionHandler(1, report_crash);
#endif
  CHECK(expect_no_text_relocations());
  CHECK(load_and_unload("the default"));
  CHECK(run_thread(own_settings, NULL));
  CHECK(check_keys());
  CHECK(check_first_calls());
  CHECK(check_record());
  CHECK(check_standard_error());
  CHECK(check_crowd());
  CHECK(check_passing_on());
  CHECK(check_thread_vars());
  CHECK(check_overflow());
  CHECK(check_walks());
  CHECK(check_levels());
  CHECK(check_detached_threads());
  CHECK(check_blocks());
  printf("library ok\n");
  return 0;
}
