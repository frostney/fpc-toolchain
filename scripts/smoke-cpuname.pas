{ %OPT=-Cparmv8.1-a-lse }
{ smoke-cpuname.pas: the smoke row <target>:cpuname (SMOKE_CPUNAME in toolchain.conf), compiled with the options of
  its first line. -Cp refused a processor name with a "-" of its own, and added a feature that "-" takes away
  (patch 0226, issue #134). Prints "cpuname ok". }
program cpuname;

begin
{$ifdef CPUAARCH64_HAS_LSE}
  writeln('cpuname FAIL: -lse added the atomic instructions');
{$else}
  writeln('cpuname ok');
{$endif}
end.
