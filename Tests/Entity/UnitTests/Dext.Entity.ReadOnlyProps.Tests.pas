unit Dext.Entity.ReadOnlyProps.Tests;

{***************************************************************************}
{  Regression: an entity whose properties are read-only (the state changes  }
{  only through its methods) could be saved but not loaded. Hydration       }
{  called the property setter and failed with "Property is read-only".     }
{  The backing field (F + property name) is now used when the property has }
{  no setter, as EF Core does by convention.                                }
{***************************************************************************}

interface

uses
  System.SysUtils,
  Dext.Testing.Attributes,
  Dext.Assertions,
  Dext.Core.SmartTypes,
  Dext.Entity,
  Dext.Entity.Attributes,
  Dext.Entity.Core,
  Dext.Entity.Setup,
  FireDAC.Phys.SQLite;

type
  TReadOnlyStatus = (rsOpen, rsPaid);

  [Table('readonly_items')]
  TReadOnlyItem = class
  private
    FId: Integer;
    FName: string;
    FCode: TGUID;
    FStatus: TReadOnlyStatus;
    FAmount: CurrencyType;
  public
    class function New(AId: Integer; const AName: string;
      AAmount: Currency): TReadOnlyItem; static;
    procedure Pay;
    [PrimaryKey]
    property Id: Integer read FId;
    property Name: string read FName;
    property Code: TGUID read FCode;
    property Status: TReadOnlyStatus read FStatus;
    property Amount: CurrencyType read FAmount;
  end;

  TReadOnlyDb = class(TDbContext)
  private
    function GetItems: IDbSet<TReadOnlyItem>;
  public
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
    [Description('A read-only enum is read back')]
    procedure ReadOnly_Enum_Is_Loaded;

    [Test]
    [Description('A read-only Smart Property is read back')]
    procedure ReadOnly_SmartProp_Is_Loaded;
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
  Result.FStatus := rsOpen;
  Result.FAmount := AAmount;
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

procedure TReadOnlyPropsTests.ReadOnly_Enum_Is_Loaded;
begin
  Should.Enum<TReadOnlyStatus>(SaveAndReload.Status).Be(rsPaid);
end;

procedure TReadOnlyPropsTests.ReadOnly_SmartProp_Is_Loaded;
begin
  Should(SaveAndReload.Amount).Be(1250.50);
end;

end.
