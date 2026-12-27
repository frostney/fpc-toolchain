{ smoke-withanon.pas: the smoke row <target>:withanon (SMOKE_WITHANON in toolchain.conf). An anonymous function inside a
  with statement used a wrong address for the members of the statement's variable (issue #166). Reads, writes and calls
  them through local and global variables, parameters and Self, also in a routine inside the anonymous function, and
  uses members that need no instance. Prints "withanon ok". }
{$mode objfpc}{$h+}
{$modeswitch advancedrecords}{$modeswitch anonymousfunctions}{$modeswitch functionreferences}
{$modeswitch nestedprocvars}
program withanon;

type
  TProc = reference to procedure;
  TNestedProc = procedure is nested;
  TPlainProc = procedure;

  TPoint = record
    X: LongInt;
    Name: string;
    procedure Move;
  end;

  TBase = class
    Depth: LongInt;
  end;

  TShape = class(TBase)
  private
    function GetSize: LongInt;
  public
    X: LongInt;
    Name: string;
    class var Total: LongInt;
    const Limit: LongInt = 7;
    procedure Grow;
    procedure Rename;
    class function Twice(A: LongInt): LongInt; static;
    class property All: LongInt read Total write Total;
    property Size: LongInt read GetSize write X;
  end;

  { an object of the old style with a virtual method: its static method, which is no class method, has a Self }
  PCounted = ^TCounted;
  TCounted = object
    X: LongInt;
    constructor Init;
    procedure Grow; virtual;
    procedure Report; static;
  end;

  generic THolder<T> = class
    class function First(A: T): LongInt; static;
  end;

var
  Failures: LongInt;
  GlobalShape: TShape;
  GlobalPoint: TPoint;
  Kept: TProc;

procedure Check(Right: Boolean; const What: string);
begin
  if Right then
    Exit;
  Inc(Failures);
  WriteLn('wrong: ', What);
end;

procedure Run(Proc: TProc);
begin
  Proc();
end;

procedure RunNested(Proc: TNestedProc);
begin
  Proc();
end;

procedure RunPlain(Proc: TPlainProc);
begin
  Proc();
end;

function MakeShape: TShape;
begin
  Result := TShape.Create;
end;

procedure TPoint.Move;
begin
  Inc(X);
end;

function TShape.GetSize: LongInt;
begin
  Result := X * 2;
end;

procedure TShape.Grow;
begin
  Inc(X, 10);
end;

var
  Reports: LongInt;

constructor TCounted.Init;
begin
  X := 1;
end;

procedure TCounted.Grow;
begin
  Inc(X);
end;

procedure TCounted.Report;
begin
  if TypeOf(Self) = TypeOf(TCounted) then
    Inc(Reports);
end;

class function TShape.Twice(A: LongInt): LongInt;
begin
  Result := A * 2;
end;

procedure TShape.Rename;
begin
  with Self do
    Run(procedure
      begin
        Name := 'self';
        Grow;
      end);
end;

generic class function THolder<T>.First(A: T): LongInt;
var
  Value: T;
begin
  Value := A;
  with Value do
    Run(procedure
      begin
        X := X + 1;
      end);
  Result := Value.X;
end;

procedure Test(Parameter: TShape);
var
  Shape: TShape;
  Point: TPoint;
  Points: array[0..2] of TPoint;
  Counted: TCounted;
  Any: TObject;
  Number: LongInt;
begin
  Shape := TShape.Create;
  Point := Default(TPoint);
  with Shape do
    Run(procedure
      begin
        X := 5;
        Size := Size + 1;
        Grow;
        Depth := 3;
        Name := 'shape' + Name;
      end);
  Check((Shape.X = 21) and (Shape.Depth = 3) and (Shape.Name = 'shape'), 'class');
  with Point do
    Run(procedure
      begin
        X := 5;
        Move;
        Name := 'point';
      end);
  Check((Point.X = 6) and (Point.Name = 'point'), 'record');
  with Shape do
    RunNested(procedure
      begin
        X := 1;
        Grow;
      end);
  Check(Shape.X = 11, 'class, nested');
  with Point do
    RunNested(procedure
      begin
        X := 1;
        Move;
      end);
  Check(Point.X = 2, 'record, nested');
  with Parameter do
    Run(procedure
      begin
        X := 9;
      end);
  Check(Parameter.X = 9, 'parameter');
  with GlobalShape do
    Run(procedure
      begin
        X := 8;
      end);
  Check(GlobalShape.X = 8, 'global class');
  with GlobalPoint do
    Run(procedure
      begin
        X := 8;
        Move;
      end);
  Check(GlobalPoint.X = 9, 'global record');
  with Shape do
    with Point do
      Run(procedure
        begin
          Run(procedure
            begin
              Move;
              Grow;
            end);
        end);
  Check((Point.X = 3) and (Shape.X = 21), 'two statements and two functions');
  with Shape do
    RunNested(procedure
      procedure Inner;
      begin
        X := X + 1;
      end;
      begin
        Inner;
      end);
  Check(Shape.X = 22, 'a routine in the function');
  Shape.X := 21;
  Points[1].X := 1;
  with Points[1] do
    Run(procedure
      begin
        Move;
      end);
  Check(Points[1].X = 2, 'element of an array');
  Counted.Init;
  Reports := 0;
  with Counted do
    Run(procedure
      begin
        Grow;
        Inc(X);
        Report;
      end);
  Check((Counted.X = 3) and (Reports = 1), 'object');
  Any := Shape;
  with TShape(Any) do
    Run(procedure
      begin
        Grow;
      end);
  Check(Shape.X = 31, 'typecast');
  Shape.X := 21;
  { a member that needs no instance, where the instance itself cannot be captured }
  TShape.Total := 0;
  with MakeShape do
  begin
    Run(procedure
      begin
        Inc(Total);
        All := All + Twice(Limit);
      end);
    Free;
  end;
  with TShape do
    Run(procedure
      begin
        Inc(Total);
      end);
  with Shape do
    RunPlain(procedure
      begin
        Inc(Total);
      end);
  Check(TShape.Total = 17, 'class variables');
  Number := 0;
  Run(procedure
    var
      Own: TShape;
    begin
      Own := TShape.Create;
      with Own do
        X := 3;
      with Own do
        Run(procedure
          begin
            X := X + 1;
          end);
      Number := Own.X;
      Own.Free;
      with TShape.Create do
      begin
        X := 7;
        Number := Number + X;
        Free;
      end;
    end);
  Check(Number = 11, 'statement in the function');
  Check(specialize THolder<TPoint>.First(Point) = 4, 'generic');
  Shape.Rename;
  Check((Shape.Name = 'self') and (Shape.X = 31), 'Self');
  with Shape do
    Kept := procedure
      begin
        Inc(X);
        Check((X = 32) and (Name = 'self'), 'after the routine has returned');
        Free;
      end;
end;

begin
  GlobalShape := TShape.Create;
  Test(GlobalShape);
  Kept();
  with GlobalShape do
    Run(procedure
      begin
        X := 4;
      end);
  Check(GlobalShape.X = 4, 'main block');
  GlobalShape.Free;
  if Failures = 0 then
    WriteLn('withanon ok')
  else
    Halt(1);
end.
