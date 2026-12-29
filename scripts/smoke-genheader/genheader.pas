{ genheader.pas: the smoke row <host>:genheader (scripts/smoke.sh). Compiled in the same run as its unit, whose generic
  function has a generic function reference in its header. The compiler read that type after it had freed it (issue
  #231). }
{$mode delphi}
{$modeswitch functionreferences}
program genheader;

uses
  genheaderunit;

var
  Get: TGet<LongInt>;

begin
  Get := Make<LongInt>;
  if Get() = 0 then
    WriteLn('genheader ok');
end.
