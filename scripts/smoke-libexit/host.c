/* host.c LIBRARY [notextrel]: a C program that loads libexit, for the smoke row <host>:libexit (scripts/smoke.sh).
   The handler that the library gives to atexit has to run when the library is unloaded. When it counts as this
   program's, it runs at the end of the program instead, when the library is gone, and the program crashes.
   With notextrel, the library must not have text relocations. Prints "libexit ok". */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <link.h>
#include <stdio.h>

int main(int count, char **arguments) {
  int calls = 0;
  struct link_map *map;
  const ElfW(Dyn) *entry;
  void *library = count > 1 ? dlopen(arguments[1], RTLD_NOW) : NULL;
  int (*setup)(int *);
  if (!library) return printf("not loaded: %s\n", dlerror()), 1;
  if (dlinfo(library, RTLD_DI_LINKMAP, &map)) return printf("dlinfo: %s\n", dlerror()), 1;
  for (entry = map->l_ld; count > 2 && entry->d_tag != DT_NULL; entry++)
    if (entry->d_tag == DT_TEXTREL || (entry->d_tag == DT_FLAGS && (entry->d_un.d_val & DF_TEXTREL)))
      return puts("the library has text relocations"), 1;
  *(void **)&setup = dlsym(library, "SmokeSetup");
  if (!setup || setup(&calls) || calls) return puts("no handler was set"), 1;
  if (dlclose(library)) return printf("dlclose: %s\n", dlerror()), 1;
  if (calls != 1) return printf("the handler ran %d times when the library was unloaded\n", calls), fflush(stdout), 1;
  puts("libexit ok");
  return 0;
}
