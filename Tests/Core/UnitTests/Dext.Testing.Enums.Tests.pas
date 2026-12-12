unit Dext.Testing.Enums.Tests;

// Should.Enum<T> compares enumerated values by ordinal and reports the value
// names on failure. EnumValue (Dext.Core.Enums) converts between names,
// ordinals and enum values.

interface

uses
  System.SysUtils,
  Dext.Testing,
  Dext.Core.Enums,
  Dext.Core.SmartTypes;

type
  TInvoiceStatus = (isIssued, isPaid, isCancelled);

  TSmartInvoice = class
  private
    FStatus: Prop<TInvoiceStatus>;
  public
    property Status: Prop<TInvoiceStatus> read FStatus write FStatus;
  end;

  [TestFixture]
  TShouldEnumTests = class
  private
    function FailureMessage(const Action: TProc): string;
  public
    // Prototype.Entity<T> keeps one prototype per class for the whole run:
    // creating it here keeps that first use out of the leak check (-leaks)
    [BeforeAll]
    procedure CreatePrototype;
    [Test]
    procedure Be_Passes_When_Values_Are_Equal;
    [Test]
    procedure Be_Fails_With_Value_Names;
    [Test]
    procedure Because_Is_Appended_To_The_Message;
    [Test]
    procedure NotBe_Fails_When_Values_Are_Equal;
    [Test]
    procedure BeOneOf_Passes_When_Value_Is_In_The_List;
    [Test]
    procedure BeOneOf_Fails_With_The_List_Of_Names;
    [Test]
    procedure NotBeOneOf_Fails_When_Value_Is_In_The_List;
    [Test]
    procedure BeDefined_Fails_For_An_Ordinal_Out_Of_Range;
    [Test]
    procedure Chained_Assertions_Pass;
    [Test]
    procedure Type_Argument_Is_Inferred_From_The_Value;
    [Test]
    procedure Smart_Property_With_The_Enum_Type;
    [Test]
    procedure Smart_Property_Fails_With_Value_Names;
    [Test]
    procedure Smart_Property_Without_The_Enum_Type_Explains_The_Fix;
    [Test]
    procedure HaveValue_Checks_An_Enum_Smart_Property_Through_The_Prototype;
    [Test]
    procedure HaveValue_On_An_Enum_Smart_Property_Fails_With_Value_Names;
    [Test]
    procedure Rejects_A_Type_That_Is_Not_An_Enum;
  end;

  [TestFixture]
  TEnumValueTests = class
  public
    [Test]
    procedure AsString_Returns_The_Value_Name;
    [Test]
    procedure GetName_Returns_The_Name_Of_An_Ordinal;
    [Test]
    procedure GetName_Rejects_An_Ordinal_Out_Of_Range;
    [Test]
    procedure GetValue_Ignores_Case_And_Returns_Minus_One_When_Unknown;
    [Test]
    procedure Parse_Converts_A_Name;
    [Test]
    procedure Parse_Converts_An_Ordinal;
    [Test]
    procedure Parse_Rejects_An_Unknown_Name;
    [Test]
    procedure IsValid_Accepts_The_Enum_Value;
    [Test]
    procedure IsEnum_Tells_Enums_From_Other_Types;
  end;

implementation

{ TShouldEnumTests }

function TShouldEnumTests.FailureMessage(const Action: TProc): string;
begin
  Result := '';
  try
    Action;
  except
    on E: EAssertionFailed do
      Result := E.Message;
  end;
end;

procedure TShouldEnumTests.CreatePrototype;
begin
  Prototype.Entity<TSmartInvoice>;
end;

procedure TShouldEnumTests.Be_Passes_When_Values_Are_Equal;
var
  Status: TInvoiceStatus;
begin
  Status := isPaid;
  Should.Enum<TInvoiceStatus>(Status).Be(isPaid);
end;

procedure TShouldEnumTests.Be_Fails_With_Value_Names;
var
  Msg: string;
begin
  Msg := FailureMessage(
    procedure
    begin
      Should.Enum<TInvoiceStatus>(isIssued).Be(isPaid);
    end);
  Should(Msg).Be('Expected isPaid but was isIssued');
end;

procedure TShouldEnumTests.Because_Is_Appended_To_The_Message;
var
  Msg: string;
begin
  Msg := FailureMessage(
    procedure
    begin
      Should.Enum<TInvoiceStatus>(isIssued)
        .Because('full settlement pays the invoice')
        .Be(isPaid);
    end);
  Should(Msg).Be('Expected isPaid but was isIssued because full settlement pays the invoice');
end;

procedure TShouldEnumTests.NotBe_Fails_When_Values_Are_Equal;
var
  Msg: string;
begin
  Msg := FailureMessage(
    procedure
    begin
      Should.Enum<TInvoiceStatus>(isCancelled).NotBe(isCancelled);
    end);
  Should(Msg).Be('Did not expect isCancelled');
end;

procedure TShouldEnumTests.BeOneOf_Passes_When_Value_Is_In_The_List;
begin
  Should.Enum<TInvoiceStatus>(isPaid).BeOneOf([isIssued, isPaid]);
end;

procedure TShouldEnumTests.BeOneOf_Fails_With_The_List_Of_Names;
var
  Msg: string;
begin
  Msg := FailureMessage(
    procedure
    begin
      Should.Enum<TInvoiceStatus>(isCancelled).BeOneOf([isIssued, isPaid]);
    end);
  Should(Msg).Be('Expected isCancelled to be one of [isIssued, isPaid]');
end;

procedure TShouldEnumTests.NotBeOneOf_Fails_When_Value_Is_In_The_List;
var
  Msg: string;
begin
  Msg := FailureMessage(
    procedure
    begin
      Should.Enum<TInvoiceStatus>(isPaid).NotBeOneOf([isPaid, isCancelled]);
    end);
  Should(Msg).Be('Did not expect isPaid');
end;

procedure TShouldEnumTests.BeDefined_Fails_For_An_Ordinal_Out_Of_Range;
var
  Msg: string;
begin
  Should.Enum<TInvoiceStatus>(isCancelled).BeDefined;
  Msg := FailureMessage(
    procedure
    begin
      Should.Enum<TInvoiceStatus>(TInvoiceStatus(7)).BeDefined;
    end);
  Should(Msg).Be('Expected a defined value of TInvoiceStatus but was <ordinal 7>');
end;

procedure TShouldEnumTests.Chained_Assertions_Pass;
begin
  Should.Enum<TInvoiceStatus>(isPaid)
    .NotBe(isIssued)
    .AndAlso.BeOneOf([isPaid, isCancelled])
    .AndAlso.BeDefined;
end;

procedure TShouldEnumTests.Type_Argument_Is_Inferred_From_The_Value;
var
  Status: TInvoiceStatus;
begin
  Status := isPaid;
  Should.Enum(Status).Be(isPaid);
end;

procedure TShouldEnumTests.Smart_Property_With_The_Enum_Type;
var
  Invoice: TSmartInvoice;
begin
  Invoice := TSmartInvoice.Create;
  try
    Invoice.Status := isPaid;
    Should.Enum<TInvoiceStatus>(Invoice.Status).Be(isPaid);
    Should.Enum<TInvoiceStatus>(Invoice.Status).NotBe(isIssued);
  finally
    Invoice.Free;
  end;
end;

procedure TShouldEnumTests.Smart_Property_Fails_With_Value_Names;
var
  Invoice: TSmartInvoice;
  Msg: string;
begin
  Invoice := TSmartInvoice.Create;
  try
    Invoice.Status := isIssued;
    Msg := FailureMessage(
      procedure
      begin
        Should.Enum<TInvoiceStatus>(Invoice.Status).Be(isPaid);
      end);
    Should(Msg).Be('Expected isPaid but was isIssued');
  finally
    Invoice.Free;
  end;
end;

procedure TShouldEnumTests.Smart_Property_Without_The_Enum_Type_Explains_The_Fix;
var
  Invoice: TSmartInvoice;
  Msg: string;
begin
  Invoice := TSmartInvoice.Create;
  try
    Msg := '';
    try
      Should.Enum(Invoice.Status).Be(isPaid);
    except
      on E: EArgumentException do
        Msg := E.Message;
    end;
    Should(Msg).Contain('Pass the enum type explicitly');
  finally
    Invoice.Free;
  end;
end;

procedure TShouldEnumTests.HaveValue_Checks_An_Enum_Smart_Property_Through_The_Prototype;
var
  Invoice, P: TSmartInvoice;
begin
  P := Prototype.Entity<TSmartInvoice>;
  Invoice := TSmartInvoice.Create;
  try
    Invoice.Status := isPaid;
    Should(Invoice).HaveValue<TInvoiceStatus>(P.Status, isPaid);
  finally
    Invoice.Free;
  end;
end;

procedure TShouldEnumTests.HaveValue_On_An_Enum_Smart_Property_Fails_With_Value_Names;
var
  Invoice, P: TSmartInvoice;
  Msg: string;
begin
  P := Prototype.Entity<TSmartInvoice>;
  Invoice := TSmartInvoice.Create;
  try
    Invoice.Status := isIssued;
    Msg := FailureMessage(
      procedure
      begin
        Should(Invoice).HaveValue<TInvoiceStatus>(P.Status, isPaid);
      end);
    Should(Msg).Be('Property "Status" expected value "isPaid" but was "isIssued"');
  finally
    Invoice.Free;
  end;
end;

procedure TShouldEnumTests.Rejects_A_Type_That_Is_Not_An_Enum;
begin
  Should(
    procedure
    begin
      Should.Enum<Integer>(1).Be(1);
    end).Throw<EArgumentException>;
end;

{ TEnumValueTests }

procedure TEnumValueTests.AsString_Returns_The_Value_Name;
begin
  Should(EnumValue.AsString<TInvoiceStatus>(isCancelled)).Be('isCancelled');
end;

procedure TEnumValueTests.GetName_Returns_The_Name_Of_An_Ordinal;
begin
  Should(EnumValue.GetName<TInvoiceStatus>(1)).Be('isPaid');
end;

procedure TEnumValueTests.GetName_Rejects_An_Ordinal_Out_Of_Range;
begin
  Should(
    procedure
    begin
      EnumValue.GetName<TInvoiceStatus>(3);
    end).Throw<EConvertError>;
end;

procedure TEnumValueTests.GetValue_Ignores_Case_And_Returns_Minus_One_When_Unknown;
begin
  Should(EnumValue.GetValue<TInvoiceStatus>('ISPAID')).Be(1);
  Should(EnumValue.GetValue<TInvoiceStatus>('isRefunded')).Be(-1);
end;

procedure TEnumValueTests.Parse_Converts_A_Name;
begin
  Should.Enum<TInvoiceStatus>(EnumValue.Parse<TInvoiceStatus>('isCancelled')).Be(isCancelled);
end;

procedure TEnumValueTests.Parse_Converts_An_Ordinal;
begin
  Should.Enum<TInvoiceStatus>(EnumValue.Parse<TInvoiceStatus>(0)).Be(isIssued);
end;

procedure TEnumValueTests.Parse_Rejects_An_Unknown_Name;
begin
  Should(
    procedure
    begin
      EnumValue.Parse<TInvoiceStatus>('isRefunded');
    end).Throw<EConvertError>;
end;

procedure TEnumValueTests.IsValid_Accepts_The_Enum_Value;
begin
  Should(EnumValue.IsValid<TInvoiceStatus>(isPaid)).BeTrue;
  Should(EnumValue.IsValid<TInvoiceStatus>(TInvoiceStatus(5))).BeFalse;
end;

procedure TEnumValueTests.IsEnum_Tells_Enums_From_Other_Types;
begin
  Should(EnumValue.IsEnum<TInvoiceStatus>).BeTrue;
  Should(EnumValue.IsEnum<Integer>).BeFalse;
end;

end.
