/* The C half of the smoke row <host>:crecord, see crecord.pas. For each type it has a function that crecord.pas calls,
   and one that calls a routine of crecord.pas. Both take the record in registers (way 0), behind seven numbers, so that
   the second half of 16 bytes has no register left (way 1), and on the stack behind a number of one byte (way 2). A
   number of one or two bytes follows each record. The result has one bit for each wrong argument. */
#include <string.h>

typedef unsigned char byte;

static void fill(void *p, int size, int first) {
  for (int i = 0; i < size; i++) ((byte *)p)[i] = (byte)(first + i);
}

static int differs(const void *p, int size, int first) {
  for (int i = 0; i < size; i++)
    if (((const byte *)p)[i] != (byte)(first + i)) return 1;
  return 0;
}

#define RECORD(name, ...) \
  typedef __VA_ARGS__ name; \
  typedef int name##_way0(name a, byte s, name b, short t, double f); \
  typedef int name##_way1(int, int, int, int, int, int, int, name a, byte s, name b, short t, double f); \
  typedef int name##_way2(int, int, int, int, int, int, int, int, double, double, double, double, double, double, \
    double, double, byte r, name a, byte s, name b, short t, float f, byte u); \
  static int name##_check(const name *a, byte s, const name *b, short t, double f) { \
    return differs(a, sizeof *a, 11) | (s != 101) << 1 | differs(b, sizeof *b, 41) << 2 | (t != 10203) << 3 | \
      (f != 2.5) << 4; \
  } \
  int name##_to0(name a, byte s, name b, short t, double f) { return name##_check(&a, s, &b, t, f); } \
  int name##_to1(int i0, int i1, int i2, int i3, int i4, int i5, int i6, name a, byte s, name b, short t, double f) { \
    return name##_check(&a, s, &b, t, f) | (i0 != 1 || i6 != 7) << 5; \
  } \
  int name##_to2(int i0, int i1, int i2, int i3, int i4, int i5, int i6, int i7, double d0, double d1, double d2, \
      double d3, double d4, double d5, double d6, double d7, byte r, name a, byte s, name b, short t, float f, \
      byte u) { \
    return name##_check(&a, s, &b, t, f) | (i0 != 1 || i7 != 8) << 5 | (d0 != 1 || d7 != 8) << 6 | (r != 102) << 7 | \
      (u != 103) << 8; \
  } \
  int name##_from(void *code, int way) { \
    name a, b; \
    fill(&a, sizeof a, 11); \
    fill(&b, sizeof b, 41); \
    if (way == 0) return ((name##_way0 *)code)(a, 101, b, 10203, 2.5); \
    if (way == 1) return ((name##_way1 *)code)(1, 2, 3, 4, 5, 6, 7, a, 101, b, 10203, 2.5); \
    return ((name##_way2 *)code)(1, 2, 3, 4, 5, 6, 7, 8, 1, 2, 3, 4, 5, 6, 7, 8, 102, a, 101, b, 10203, 2.5f, 103); \
  }

RECORD(bytes1, struct { byte a; })
RECORD(bytes3, struct { byte a, b, c; })
RECORD(bytes5, struct { byte a[5]; })
RECORD(bytes8, struct { byte a[8]; })
RECORD(bytes9, struct { byte a[9]; })
RECORD(bytes16, struct { byte a[16]; })
RECORD(bytes17, struct { byte a[17]; })
RECORD(words3, struct { short a, b, c; })
RECORD(longs1, struct { int a; })
RECORD(longs3, struct { int a, b, c; })
RECORD(range, struct { long long a, b; })
RECORD(singles1, struct { float a; })
RECORD(singles2, struct { float a, b; })
RECORD(singles3, struct { float a, b, c; })
RECORD(singles4, struct { float a[4]; })
RECORD(point, struct { double x, y; })
RECORD(rect, struct { point origin, size; })
RECORD(matrix, struct { double a[6]; })
RECORD(mixed8, struct { float a; int b; })
RECORD(mixed12, struct { int a; float b; short c, d; })
RECORD(packed9, struct __attribute__((packed)) { byte a; double b; })
RECORD(packed14, struct __attribute__((packed)) { short a; long long b; int c; })
RECORD(variants8, union { double a; int b[2]; })
RECORD(variants6, union { short a[3]; byte b[6]; })
RECORD(nested7, struct { bytes3 a; byte b; bytes3 c; })
