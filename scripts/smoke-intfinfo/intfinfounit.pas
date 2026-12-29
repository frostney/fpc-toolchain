unit intfinfounit;

{$mode objfpc}
{$interfaces corba}
{$M+}

interface

type
  IEmpty = interface
  end;

  IFirst = interface
    procedure Send(const A: LongInt);
    function Double(const A: LongInt): LongInt;
  end;

  INameOf46CharactersNameOf46CharactersWhichIsAL = interface
  end;

  generic IPair<A, B> = interface
    ['{3C1D8E1B-52B0-4F0C-9C32-6E3C2C5F9A05}']
    function Join(const X: A; const Y: B): A;
  end;

  generic IValue<const N: LongInt> = interface
    function Get: LongInt;
  end;

  generic IText<const S: string> = interface
    function Get: LongInt;
  end;

{$interfaces com}
  generic IBox<T> = interface
    ['{3C1D8E1B-52B0-4F0C-9C32-6E3C2C5F9A04}']
    function Add(const A, B: T): T;
  end;

implementation

end.
