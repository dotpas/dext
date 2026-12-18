unit Dext.Core.Debug.Segments.Tests;

// The program block and the initialization sections live in .itext (map
// segment 0002), not in .text (0001). The MAP resolver used to read only
// 0001, so a frame in .itext took the last .text symbol plus a large offset
// ("Program.Finalization + $B43B"). This unit captures the stack in its own
// initialization section, which runs in .itext.

interface

uses
  Dext.Testing,
  Dext.Core.Debug;

type
  [TestFixture]
  TStackSegmentTests = class
  public
    [Test]
    procedure Initialization_Frame_Is_Named_After_Its_Unit;
  end;

implementation

uses
  System.SysUtils;

var
  StackInInitialization: string;

procedure TStackSegmentTests.Initialization_Frame_Is_Named_After_Its_Unit;
begin
  // Delphi names an initialization section "Unit.Unit" in the map.
  Should(StackInInitialization)
    .Because('the frame in .itext must name the unit, not the last .text symbol')
    .Contain('Dext.Core.Debug.Segments.Tests.Dext.Core.Debug.Segments.Tests');
end;

initialization
  StackInInitialization := TStackTrace.Capture(0);

end.
