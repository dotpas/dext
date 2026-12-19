unit Dext.CLI.RSVars.Tests;

// dext test --delphi=<version> must build with that Delphi or fail. Before
// the fix, a version missing from ~/.dext/config.yaml fell back to a fixed
// list (23.0, 22.0, 21.0) and silently built with an older compiler.

interface

uses
  System.SysUtils,
  Dext.Testing,
  Dext.Hosting.CLI.Config;

type
  [TestFixture]
  TRSVarsResolverTests = class
  private
    function Install(const Version, Root: string): TDelphiInstall;
    function ExistsIn(const Files: array of string): TFunc<string, Boolean>;
  public
    [Test]
    procedure Desired_Version_Is_Never_Replaced_By_Another;
    [Test]
    procedure Desired_Version_Comes_From_The_Registry;
    [Test]
    procedure Desired_Version_Comes_From_The_Default_Folder;
    [Test]
    procedure Configured_Environment_Wins;
    [Test]
    procedure Without_Version_The_BDS_Variable_Wins;
    [Test]
    procedure Without_Version_The_Newest_Installed_Wins;
  end;

implementation

const
  Studio21 = 'C:\Program Files (x86)\Embarcadero\Studio\21.0';
  Studio37 = 'C:\Program Files (x86)\Embarcadero\Studio\37.0';
  Custom37 = 'D:\Delphi13';

function TRSVarsResolverTests.Install(const Version, Root: string): TDelphiInstall;
begin
  Result.Version := Version;
  Result.RootDir := Root;
end;

function TRSVarsResolverTests.ExistsIn(const Files: array of string): TFunc<string, Boolean>;
var
  Known: TArray<string>;
  I: Integer;
begin
  SetLength(Known, Length(Files));
  for I := 0 to High(Files) do
    Known[I] := Files[I];
  Result :=
    function(FileName: string): Boolean
    var
      Item: string;
    begin
      Result := False;
      for Item in Known do
        if SameText(Item, FileName) then
          Exit(True);
    end;
end;

procedure TRSVarsResolverTests.Desired_Version_Is_Never_Replaced_By_Another;
begin
  Should(TRSVarsResolver.Resolve('37.0', '', '',
    [Install('21.0', Studio21)],
    ExistsIn([Studio21 + '\bin\rsvars.bat'])))
    .Because('a missing Delphi 37.0 must fail the build, not use 21.0')
    .BeEmpty;
end;

procedure TRSVarsResolverTests.Desired_Version_Comes_From_The_Registry;
begin
  Should(TRSVarsResolver.Resolve('37.0', '', '',
    [Install('21.0', Studio21), Install('37.0', Custom37)],
    ExistsIn([Studio21 + '\bin\rsvars.bat', Custom37 + '\bin\rsvars.bat'])))
    .Be(Custom37 + '\bin\rsvars.bat');
end;

procedure TRSVarsResolverTests.Desired_Version_Comes_From_The_Default_Folder;
begin
  Should(TRSVarsResolver.Resolve('37.0', '', '', [],
    ExistsIn([Studio37 + '\bin\rsvars.bat'])))
    .Be(Studio37 + '\bin\rsvars.bat');
end;

procedure TRSVarsResolverTests.Configured_Environment_Wins;
begin
  Should(TRSVarsResolver.Resolve('37.0', Custom37, '',
    [Install('37.0', Studio37)],
    ExistsIn([Custom37 + '\bin\rsvars.bat', Studio37 + '\bin\rsvars.bat'])))
    .Be(Custom37 + '\bin\rsvars.bat');
end;

procedure TRSVarsResolverTests.Without_Version_The_BDS_Variable_Wins;
begin
  Should(TRSVarsResolver.Resolve('', '', Studio21,
    [Install('37.0', Studio37)],
    ExistsIn([Studio21 + '\bin\rsvars.bat', Studio37 + '\bin\rsvars.bat'])))
    .Be(Studio21 + '\bin\rsvars.bat');
end;

procedure TRSVarsResolverTests.Without_Version_The_Newest_Installed_Wins;
begin
  Should(TRSVarsResolver.Resolve('', '', '',
    [Install('21.0', Studio21), Install('37.0', Studio37)],
    ExistsIn([Studio21 + '\bin\rsvars.bat', Studio37 + '\bin\rsvars.bat'])))
    .Be(Studio37 + '\bin\rsvars.bat');
end;

end.
