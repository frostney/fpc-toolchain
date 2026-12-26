unit smokeplainvars;

{ The routines of smokevars.inc with variables that all threads share. }
{$mode objfpc}{$H+}{$Q-}{$R-}{$goto on}{$macro on}
interface

function Run(N: LongInt): LongInt;

implementation

uses
  SysUtils;

{$define VarKind := var}
{$i smokevars.inc}

end.
