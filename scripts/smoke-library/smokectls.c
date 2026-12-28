/* thread variables of C code in smokelib, for the smoke row <host>:library on Linux */
static _Thread_local int initialized = 1000;
static _Thread_local char zeroed[100];

int smoke_c_variables(void) {
  initialized++;
  zeroed[99]++;
  return 1000 + zeroed[99] == initialized ? initialized : -1;
}
