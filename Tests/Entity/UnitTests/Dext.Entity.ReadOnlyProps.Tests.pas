unit Dext.Entity.ReadOnlyProps.Tests;

{***************************************************************************}
{  Regression: an entity whose properties are read-only (the state changes  }
{  only through its methods) could be saved but not loaded. Hydration       }
{  called the property setter and failed with "Property is read-only".     }
{  The backing field is used when the mapping asks for it: [Field] or      }
{  [Field('FName')] on the property, or Prop('X').UseField /               }
{  HasFieldName('FName') in OnModelCreating. [Field] and UseField without  }
{  a name use F + property name. Without the opt-in the old error stays,   }
{  now with a hint that names the fix.                                      }
{                                                                           }
{  Also: Prop<TGUID> / Prop<TUUID> round-trip through SQLite. Bare TGUID    }
{  used TGuidConverter; Prop<> went through TPropConverter which did not   }
{  call the inner GUID converter and raised "Invalid class typecast".      }
{***************************************************************************}

interface

uses
  System.SysUtils,
  Dext.Testing.Attributes,
  Dext.Assertions,
  Dext.Collections,
  Dext.Core.SmartTypes,
  Dext.Types.UUID,
  Dext.Entity,
  Dext.Entity.Attributes,
  Dext.Entity.Core,
  Dext.Entity.Mapping,
  Dext.Entity.Setup,
  Dext.Specifications.Base,
  Dext.Specifications.Interfaces,
  FireDAC.Phys.SQLite;

type
  TReadOnlyStatus = (rsOpen, rsPaid);

  [Table('readonly_items')]
  TReadOnlyItem = class
  private
    FId: Integer;
    FName: string;
    FCode: TGUID;
    FToken: Prop<TGUID>;
    FUuid: Prop<TUUID>;
    FStatus: TReadOnlyStatus;
    FAmount: CurrencyType;
  public
    class function New(AId: Integer; const AName: string;
      AAmount: Currency): TReadOnlyItem; static;
    procedure Pay;
    [PK, FieldAttribute]
    property Id: Integer read FId;
    [FieldAttribute]
    property Name: string read FName;
    [FieldAttribute]
    property Code: TGUID read FCode;
    [FieldAttribute]
    property Token: Prop<TGUID> read FToken;
    [FieldAttribute]
    property Uuid: Prop<TUUID> read FUuid;
    [FieldAttribute]
    property Status: TReadOnlyStatus read FStatus;
    [FieldAttribute('FAmount')]
    property Amount: CurrencyType read FAmount;
  end;

  // No attributes: the mapping is in TReadOnlyDb.OnModelCreating.
  TFluentItem = class
  private
    FId: Integer;
    FName: string;
    FHiddenNote: string;
  public
    class function New(AId: Integer; const AName, ANote: string): TFluentItem; static;
    property Id: Integer read FId;
    property Name: string read FName;
    property Note: string read FHiddenNote;
  end;

  // Prop<TGUID> as the primary key, queried while still tracked.
  [Table('guid_key_items')]
  TGuidKeyItem = class
  private
    FId: Prop<TGUID>;
    FName: StringType;
  public
    [PK]
    property Id: Prop<TGUID> read FId write FId;
    property Name: StringType read FName write FName;
  end;

  // A read-only property and no opt-in: loading keeps failing.
  [Table('bare_items')]
  TBareItem = class
  private
    FId: Integer;
    FCode: TGUID;
  public
    [PK]
    property Id: Integer read FId write FId;
    property Code: TGUID read FCode;
  end;

  TReadOnlyDb = class(TDbContext)
  private
    function GetItems: IDbSet<TReadOnlyItem>;
  protected
    procedure OnModelCreating(Builder: TModelBuilder); override;
  public
    function Fluent: IDbSet<TFluentItem>;
    function Bare: IDbSet<TBareItem>;
    function GuidKeys: IDbSet<TGuidKeyItem>;
    property Items: IDbSet<TReadOnlyItem> read GetItems;
  end;

  [TestFixture('Read-only properties are loaded through the backing field')]
  TReadOnlyPropsTests = class
  private
    FDb: TReadOnlyDb;
    function SaveAndReload: TReadOnlyItem;
  public
    [Setup]
    procedure CreateDb;
    [TearDown]
    procedure FreeDb;

    [Test]
    [Description('A read-only string is read back')]
    procedure ReadOnly_String_Is_Loaded;

    [Test]
    [Description('A read-only TGUID is read back')]
    procedure ReadOnly_Guid_Is_Loaded;

    [Test]
    [Description('A read-only Prop<TGUID> is read back from SQLite')]
    procedure ReadOnly_PropGuid_Is_Loaded;

    [Test]
    [Description('A read-only Prop<TUUID> is read back from SQLite')]
    procedure ReadOnly_PropUuid_Is_Loaded;

    [Test]
    [Description('Prop<TGUID> loads through Specification.Where.ToList')]
    procedure Spec_Where_ToList_Loads_PropGuid;

    [Test]
    [Description('A read-only enum is read back')]
    procedure ReadOnly_Enum_Is_Loaded;

    [Test]
    [Description('A read-only Smart Property is read back')]
    procedure ReadOnly_SmartProp_Is_Loaded;

    [Test]
    [Description('Fluent UseField and HasFieldName load read-only properties')]
    procedure Fluent_UseField_Loads_ReadOnly_Properties;

    [Test]
    [Description('Without [Field] or UseField a read-only property still fails, with a hint')]
    procedure ReadOnly_Without_OptIn_Fails_With_Hint;

    [Test]
    [Description('A query returns the tracked instance for a Prop<TGUID> key')]
    procedure PropGuid_Key_Query_Returns_The_Tracked_Instance;

    [Test]
    [Description('Two tracked entities with Prop<TGUID> keys stay distinct')]
    procedure PropGuid_Keys_Stay_Distinct_While_Tracked;
  end;

implementation

{ TReadOnlyItem }

class function TReadOnlyItem.New(AId: Integer; const AName: string;
  AAmount: Currency): TReadOnlyItem;
begin
  Result := TReadOnlyItem.Create;
  Result.FId := AId;
  Result.FName := AName;
  Result.FCode := StringToGUID('{6F9619FF-8B86-D011-B42D-00CF4FC964FF}');
  Result.FToken := StringToGUID('{AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE}');
  Result.FUuid := TUUID.FromString('11111111-2222-3333-4444-555555555555');
  Result.FStatus := rsOpen;
  Result.FAmount := AAmount;
end;

class function TFluentItem.New(AId: Integer; const AName, ANote: string): TFluentItem;
begin
  Result := TFluentItem.Create;
  Result.FId := AId;
  Result.FName := AName;
  Result.FHiddenNote := ANote;
end;

procedure TReadOnlyItem.Pay;
begin
  FStatus := rsPaid;
end;

{ TReadOnlyDb }

function TReadOnlyDb.GetItems: IDbSet<TReadOnlyItem>;
begin
  Result := Entities<TReadOnlyItem>;
end;

function TReadOnlyDb.Fluent: IDbSet<TFluentItem>;
begin
  Result := Entities<TFluentItem>;
end;

function TReadOnlyDb.Bare: IDbSet<TBareItem>;
begin
  Result := Entities<TBareItem>;
end;

function TReadOnlyDb.GuidKeys: IDbSet<TGuidKeyItem>;
begin
  Result := Entities<TGuidKeyItem>;
end;

procedure TReadOnlyDb.OnModelCreating(Builder: TModelBuilder);
begin
  Builder.Entity<TFluentItem>
    .Table('fluent_items')
    .HasKey('Id')
    .Prop('Id').UseField
    .Prop('Name').UseField
    .Prop('Note').HasFieldName('FHiddenNote');
  // Registered so EnsureCreated builds the table; no field opt-in.
  Builder.Entity<TBareItem>.Table('bare_items');
  Builder.Entity<TGuidKeyItem>.Table('guid_key_items');
end;

{ TReadOnlyPropsTests }

procedure TReadOnlyPropsTests.CreateDb;
begin
  FDb := TReadOnlyDb.Create(DbContextOptions.UseSQLite(':memory:'));
  FDb.EnsureCreated;
end;

procedure TReadOnlyPropsTests.FreeDb;
begin
  FDb.Free;
end;

function TReadOnlyPropsTests.SaveAndReload: TReadOnlyItem;
var
  Item: TReadOnlyItem;
begin
  Item := TReadOnlyItem.New(7, 'Invoice 7', 1250.50);
  Item.Pay;
  FDb.Items.Add(Item);
  FDb.SaveChanges;
  // Drop the tracked instance: the next query must read the database.
  FDb.Clear;
  Result := FDb.Items.ToList[0];
end;

procedure TReadOnlyPropsTests.ReadOnly_String_Is_Loaded;
begin
  Should(SaveAndReload.Name).Be('Invoice 7');
end;

procedure TReadOnlyPropsTests.ReadOnly_Guid_Is_Loaded;
begin
  Should(SaveAndReload.Code).Be(
    StringToGUID('{6F9619FF-8B86-D011-B42D-00CF4FC964FF}'));
end;

procedure TReadOnlyPropsTests.ReadOnly_PropGuid_Is_Loaded;
begin
  Should(TGUID(SaveAndReload.Token)).Be(
    StringToGUID('{AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE}'));
end;

procedure TReadOnlyPropsTests.ReadOnly_PropUuid_Is_Loaded;
begin
  Should(TUUID(SaveAndReload.Uuid)).Be(
    TUUID.FromString('11111111-2222-3333-4444-555555555555'));
end;

procedure TReadOnlyPropsTests.Spec_Where_ToList_Loads_PropGuid;
var
  Item: TReadOnlyItem;
  Spec: ISpecification<TReadOnlyItem>;
  Rows: IList<TReadOnlyItem>;
begin
  Item := TReadOnlyItem.New(7, 'Invoice 7', 1250.50);
  Item.Pay;
  FDb.Items.Add(Item);
  FDb.SaveChanges;
  FDb.Clear;

  Spec := TSpecification<TReadOnlyItem>.Create;
  Rows := FDb.Items.Where(Spec).ToList;
  Should(Rows.Count).Be(1);
  Should(TGUID(Rows[0].Token)).Be(
    StringToGUID('{AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE}'));
end;

procedure TReadOnlyPropsTests.ReadOnly_Enum_Is_Loaded;
begin
  Should.Enum<TReadOnlyStatus>(SaveAndReload.Status).Be(rsPaid);
end;

procedure TReadOnlyPropsTests.ReadOnly_SmartProp_Is_Loaded;
begin
  Should(SaveAndReload.Amount).Be(1250.50);
end;

procedure TReadOnlyPropsTests.Fluent_UseField_Loads_ReadOnly_Properties;
var
  Loaded: TFluentItem;
begin
  FDb.Fluent.Add(TFluentItem.New(3, 'Fluent 3', 'hidden note'));
  FDb.SaveChanges;
  FDb.Clear;
  Loaded := FDb.Fluent.ToList[0];
  Should(Loaded.Name).Be('Fluent 3');
  Should(Loaded.Note).Be('hidden note');
end;

procedure TReadOnlyPropsTests.PropGuid_Key_Query_Returns_The_Tracked_Instance;
var
  Item: TGuidKeyItem;
  Spec: ISpecification<TGuidKeyItem>;
  Rows: IList<TGuidKeyItem>;
begin
  Item := TGuidKeyItem.Create;
  Item.Id := StringToGUID('{AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE}');
  Item.Name := 'Tracked';
  FDb.GuidKeys.Add(Item);
  FDb.SaveChanges;

  // No Clear: the row read back must resolve to the tracked instance.
  Spec := TSpecification<TGuidKeyItem>.Create;
  Rows := FDb.GuidKeys.Where(Spec).ToList;
  Should(Rows.Count).Be(1);
  Should(TObject(Rows[0]) = TObject(Item))
    .Because('the identity map must find the tracked entity by its key')
    .BeTrue;
end;

procedure TReadOnlyPropsTests.PropGuid_Keys_Stay_Distinct_While_Tracked;
var
  First, Second: TGuidKeyItem;
  Spec: ISpecification<TGuidKeyItem>;
  Rows: IList<TGuidKeyItem>;
begin
  First := TGuidKeyItem.Create;
  First.Id := StringToGUID('{11111111-1111-1111-1111-111111111111}');
  First.Name := 'First';
  Second := TGuidKeyItem.Create;
  Second.Id := StringToGUID('{22222222-2222-2222-2222-222222222222}');
  Second.Name := 'Second';
  FDb.GuidKeys.Add(First);
  FDb.GuidKeys.Add(Second);
  FDb.SaveChanges;

  Spec := TSpecification<TGuidKeyItem>.Create;
  Rows := FDb.GuidKeys.Where(Spec).ToList;
  Should(Rows.Count).Be(2);
  Should(string(Rows[0].Name) <> string(Rows[1].Name))
    .Because('each key must map to its own entity')
    .BeTrue;
end;

procedure TReadOnlyPropsTests.ReadOnly_Without_OptIn_Fails_With_Hint;
var
  Item: TBareItem;
  Msg: string;
begin
  Item := TBareItem.Create;
  Item.Id := 1;
  FDb.Bare.Add(Item);
  FDb.SaveChanges;
  FDb.Clear;
  Msg := '';
  try
    FDb.Bare.ToList;
  except
    on E: Exception do
      Msg := E.Message;
  end;
  Should(Msg).Contain('read-only');
  Should(Msg).Contain('UseField');
end;

end.
