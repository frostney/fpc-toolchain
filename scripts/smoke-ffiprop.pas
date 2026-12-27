{ smoke-ffiprop.pas: the smoke row <target>:ffiprop (SMOKE_FFIPROP in toolchain.conf). The program of the row rttiprop
  with ffi.manager, which makes the Rtti unit's calls and callbacks with libffi (issue #165). Prints "ffiprop ok". }
{$define FFI_MANAGER}
{$I smoke-rttiprop.pas}
