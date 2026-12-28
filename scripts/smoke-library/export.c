/* export.c: a C program linked with smokeexport.pas, whose thread variable it reads, for the smoke row <host>:library
   on x86_64 Linux. Prints "export ok". */
#include <pthread.h>
#include <stdio.h>

extern _Thread_local int shown __asm__("U_$P$SMOKEEXPORT_$$_SHOWN");
void *SmokeShown(void);
int SmokeChange(void);

static void *use(void *unused) {
  for (int i = 1; i <= 3; i++)
    if (SmokeChange() != 6 * i || shown != 5 * i || SmokeShown() != (void *)&shown) return "FAIL";
  return unused;
}

int main(void) {
  pthread_t thread;
  void *first = use(NULL), *second = NULL;
  if (pthread_create(&thread, NULL, use, NULL) != 0 || pthread_join(thread, &second) != 0) return 1;
  puts(first == NULL && second == NULL ? "export ok" : "export FAIL: a thread variable is not the library's");
  return 0;
}
