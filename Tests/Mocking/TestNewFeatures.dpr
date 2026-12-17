program TestNewFeatures;

{$APPTYPE CONSOLE}
{$RTTI EXPLICIT METHODS([vcPublic, vcPublished, vcProtected])}

uses
  Dext.MM,
  Winapi.Windows,
  System.SysUtils,
  System.IOUtils,
  Dext.Assertions,
  Dext.Mocks,
  Dext.Mocks.Auto,
  Dext.Testing.Console,
  Dext.Utils;

type
  {$M+}
  IDependency = interface
    ['{89107954-2D44-4286-9790-2B16B45A2576}']
    function GetValue: Integer;
  end;
  {$M-}

  TSystemUnderTest = class
  private
    FDep: IDependency;
  public
    constructor Create(Dep: IDependency);
    property Dep: IDependency read FDep;
    function DoWork: Integer;
  end;

  TCustomerRepository = class
  public
    function GetCount: Integer; virtual;
  end;

  TServiceWithClass = class
  private
    FRepo: TCustomerRepository;
  public
    constructor Create(Repo: TCustomerRepository);
    destructor Destroy; override;
    function GetCountX2: Integer;
    property Repo: TCustomerRepository read FRepo;
  end;

{ TSystemUnderTest }

constructor TSystemUnderTest.Create(Dep: IDependency);
begin
  FDep := Dep;
end;

function TSystemUnderTest.DoWork: Integer;
begin
  Result := FDep.GetValue * 2;
end;

{ TCustomerRepository }

function TCustomerRepository.GetCount: Integer;
begin
  Result := 0;
end;

{ TServiceWithClass }

constructor TServiceWithClass.Create(Repo: TCustomerRepository);
begin
  FRepo := Repo;
end;

destructor TServiceWithClass.Destroy;
begin
  FRepo.Free; // SUT owns dependency
  inherited;
end;

function TServiceWithClass.GetCountX2: Integer;
begin
  Result := FRepo.GetCount * 2;
end;

{ Tests }

procedure TestAutoMocker;
var
  Mocker: TAutoMocker;
  Sut: TSystemUnderTest;
  Res: Integer;
begin
  Mocker := TAutoMocker.Create;
  try
    Sut := Mocker.CreateInstance<TSystemUnderTest>;
    try
      Should(Sut).NotBeNil;
      Should(Sut.Dep).NotBeNil;
      
      // Setup Mock
      Mocker.GetMock<IDependency>.Setup.Returns(21).When.GetValue;
      
      // Execute
      Res := Sut.DoWork;
      
      Should(Res).Be(42);
    finally
      Sut.Free;
    end;
  finally
    Mocker.Free;
  end;
end;


procedure TestClassMocking;
var
  MockRepo: Mock<TCustomerRepository>;
  Res: Integer;
begin
  MockRepo := Mock<TCustomerRepository>.Create;
  MockRepo.Setup.Returns(100).When.GetCount;
  
  Res := MockRepo.Instance.GetCount;
  Should(Res).Be(100);
end;

procedure TestAutoMockerWithClass;
var
  Mocker: TAutoMocker;
  Svc: TServiceWithClass;
begin
  Mocker := TAutoMocker.Create;
  try
    Svc := Mocker.CreateInstance<TServiceWithClass>;
    Should(TObject(Svc)).NotBeNil;
    Should(TObject(Svc.Repo)).NotBeNil;
    
    // Setup Class Mock behavior
    Mocker.GetMock<TCustomerRepository>.Setup.Returns(50).When.GetCount;
    
    Should(Svc.GetCountX2).Be(100);
    
    Svc.Free; // Destroys Repo too
  finally
    Mocker.Free;
  end;
end;

procedure TestSnapshot;
var
  JsonStr: string;
  Path: string;
  Received: string;
  Failed: Boolean;
begin
  JsonStr := '{"name": "John", "age": 30}';
  Path := TPath.Combine(TPath.Combine(ExtractFilePath(ParamStr(0)), 'Snapshots'), 'UserSnapshot.json');
  Received := ChangeFileExt(Path, '.received.json');
  if FileExists(Path) then
    DeleteFile(Path);
  if FileExists(Received) then
    DeleteFile(Received);

  // A missing snapshot fails and leaves the received content for review
  Failed := False;
  try
    Should(JsonStr).MatchSnapshot('UserSnapshot');
  except
    on E: Exception do
      Failed := Pos('does not exist yet', E.Message) > 0;
  end;
  if not Failed then
    raise Exception.Create('A missing snapshot must fail the test');
  if FileExists(Path) then
    raise Exception.Create('A missing snapshot must not be approved automatically');
  if not FileExists(Received) then
    raise Exception.Create('The received file was not written at ' + Received);

  // SNAPSHOT_UPDATE=1 approves it explicitly
  SetEnvironmentVariable('SNAPSHOT_UPDATE', '1');
  try
    Should(JsonStr).MatchSnapshot('UserSnapshot');
  finally
    SetEnvironmentVariable('SNAPSHOT_UPDATE', nil);
  end;
  if not FileExists(Path) then
    raise Exception.Create('SNAPSHOT_UPDATE=1 did not write ' + Path);
  if FileExists(Received) then
    raise Exception.Create('Approving must remove the received file');

  // From now on the content matches
  Should(JsonStr).MatchSnapshot('UserSnapshot');
end;

begin
  try
    TTestRunner.Run('AutoMocker (Interface)', TestAutoMocker);
    TTestRunner.Run('Class Mocking', TestClassMocking);
    TTestRunner.Run('AutoMocker (Class)', TestAutoMockerWithClass);
    TTestRunner.Run('Snapshot Testing', TestSnapshot);

    TTestRunner.PrintSummary;
  except
    on E: Exception do
      WriteLn('Unhandled Exception: ', E.ClassName, ': ', E.Message);
  end;
  ConsolePause;
end.
