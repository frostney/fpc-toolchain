{ smoke-fficdecl.pas: the smoke row <target>:fficdecl (SMOKE_FFICDECL in toolchain.conf). The program of the row
  fficall with functions and methods that are cdecl, which pass and return some values another way (issue #165). Prints
  "fficdecl ok". }
{$define FFI_MANAGER}
{$define C_CONVENTION}
{$I smoke-rtticall.pas}
