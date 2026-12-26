unit smokethreadvars;

{ Many thread variables, used in every kind of statement: see smokevars.inc. }
{$mode objfpc}{$H+}{$Q-}{$R-}{$goto on}{$macro on}
interface

function Run(N: LongInt): LongInt;

implementation

uses
  SysUtils;

{$define VarKind := threadvar}
{$i smokevars.inc}

end.
