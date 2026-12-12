{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextODataTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Specifications.Base,
  Dext.Specifications.Interfaces,
  Dext.Web.DataApi.OData;

type
  [TestFixture('Dext DataAPI OData')]
  TDextODataTests = class
  public
    [Test]
    procedure FilterTranslator_MapsODataOperators;
    [Test]
    procedure FilterTranslator_MapsContainsStartswithEndswith;
    [Test]
    procedure TryApply_TopSkipOrderBySelectExpand;
    [Test]
    procedure TryApply_FilterBuildsExpression;
    [Test]
    procedure TryApply_CountFlagAndWrapPayload;
    [Test]
    procedure TryApply_IgnoresNonODataKeys;
    [Test]
    procedure Metadata_BuildCsdl_ContainsEntitySet;
    [Test]
    procedure Batch_ParseSimple_ReadsParts;
  end;

implementation

{ TDextODataTests }

procedure TDextODataTests.FilterTranslator_MapsODataOperators;
var
  Legacy: string;
begin
  Legacy := TOdataFilterTranslator.ToLegacyFilter('Age eq 18 and Name eq ''Ada''');
  Dext.Assertions.Should(Legacy.Contains('=')).BeTrue;
  Dext.Assertions.Should(Legacy.ToUpper.Contains('AND')).BeTrue;
  Dext.Assertions.Should(not Legacy.ToLower.Contains(' eq ')).BeTrue;
end;

procedure TDextODataTests.FilterTranslator_MapsContainsStartswithEndswith;
var
  Legacy: string;
begin
  Legacy := TOdataFilterTranslator.ToLegacyFilter('contains(Name,''Ada'')');
  Dext.Assertions.Should(Legacy.ToUpper.Contains('LIKE')).BeTrue;
  Dext.Assertions.Should(Legacy.Contains('%Ada%')).BeTrue;

  Legacy := TOdataFilterTranslator.ToLegacyFilter('startswith(Name,''Ad'')');
  Dext.Assertions.Should(Legacy.Contains('Ad%')).BeTrue;
  Dext.Assertions.Should(not Legacy.Contains('%Ad%')).BeTrue;

  Legacy := TOdataFilterTranslator.ToLegacyFilter('endswith(City,''on'')');
  Dext.Assertions.Should(Legacy.Contains('%on''')).BeTrue;
end;

procedure TDextODataTests.TryApply_TopSkipOrderBySelectExpand;
var
  Spec: ISpecification;
  Orders: TArray<IOrderBy>;
  Selected: TArray<string>;
  Includes: TArray<string>;
begin
  Spec := TSpecification<TObject>.Create;

  Dext.Assertions.Should(TOdataQuery.TryApplyParam('$top', '10', Spec, nil, 100)).BeTrue;
  Dext.Assertions.Should(Spec.GetTake).Be(10);

  Dext.Assertions.Should(TOdataQuery.TryApplyParam('$skip', '5', Spec, nil, 100)).BeTrue;
  Dext.Assertions.Should(Spec.GetSkip).Be(5);

  Dext.Assertions.Should(TOdataQuery.TryApplyParam('$orderby', 'Name desc, Age', Spec,
    function(const AName: string): string
    begin
      Result := AName;
    end, 100)).BeTrue;
  Orders := Spec.GetOrderBy;
  Dext.Assertions.Should(Length(Orders)).Be(2);
  Dext.Assertions.Should(Orders[0].GetPropertyName).Be('Name');
  Dext.Assertions.Should(Orders[0].GetAscending).BeFalse;
  Dext.Assertions.Should(Orders[1].GetPropertyName).Be('Age');
  Dext.Assertions.Should(Orders[1].GetAscending).BeTrue;

  Dext.Assertions.Should(TOdataQuery.TryApplyParam('$select', 'Name,Age', Spec, nil, 100)).BeTrue;
  Selected := Spec.GetSelectedColumns;
  Dext.Assertions.Should(Length(Selected)).Be(2);

  Dext.Assertions.Should(TOdataQuery.TryApplyParam('$expand', 'Orders', Spec, nil, 100)).BeTrue;
  Includes := Spec.GetIncludes;
  Dext.Assertions.Should(Length(Includes)).Be(1);
  Dext.Assertions.Should(Includes[0]).Be('Orders');
end;

procedure TDextODataTests.TryApply_FilterBuildsExpression;
var
  Spec: ISpecification;
begin
  Spec := TSpecification<TObject>.Create;
  Dext.Assertions.Should(TOdataQuery.TryApplyParam('$filter', 'Age gt 21', Spec, nil, 100)).BeTrue;
  Dext.Assertions.Should(Spec.Expression <> nil).BeTrue;
end;

procedure TDextODataTests.TryApply_CountFlagAndWrapPayload;
var
  Spec: ISpecification;
  WantCount: Boolean;
  Payload: string;
begin
  Spec := TSpecification<TObject>.Create;
  WantCount := False;
  Dext.Assertions.Should(TOdataQuery.TryApplyParam('$count', 'true', Spec, nil, 100, WantCount)).BeTrue;
  Dext.Assertions.Should(WantCount).BeTrue;

  WantCount := False;
  Dext.Assertions.Should(TOdataQuery.TryApplyParam('$count', 'false', Spec, nil, 100, WantCount)).BeTrue;
  Dext.Assertions.Should(WantCount).BeFalse;

  Payload := TOdataQuery.WrapCountPayload(42, '[{"id":1}]');
  Dext.Assertions.Should(Payload.Contains('"@odata.count":42')).BeTrue;
  Dext.Assertions.Should(Payload.Contains('"value":[{"id":1}]')).BeTrue;
end;

procedure TDextODataTests.TryApply_IgnoresNonODataKeys;
var
  Spec: ISpecification;
begin
  Spec := TSpecification<TObject>.Create;
  Dext.Assertions.Should(TOdataQuery.TryApplyParam('age_gt', '21', Spec, nil, 100)).BeFalse;
  Dext.Assertions.Should(TOdataQuery.TryApplyParam('_limit', '10', Spec, nil, 100)).BeFalse;
end;

procedure TDextODataTests.Metadata_BuildCsdl_ContainsEntitySet;
var
  Xml: string;
begin
  Xml := TOdataMetadata.BuildCsdl('Books', 'Book');
  Dext.Assertions.Should(Xml.Contains('EntitySet Name="Books"')).BeTrue;
  Dext.Assertions.Should(Xml.Contains('EntityType Name="Book"')).BeTrue;
  Dext.Assertions.Should(Xml.Contains('edmx:Edmx')).BeTrue;
end;

procedure TDextODataTests.Batch_ParseSimple_ReadsParts;
var
  Parts: TArray<TOdataBatchPart>;
begin
  Parts := TOdataBatch.ParseSimple(
    'GET /Books' + sLineBreak +
    'POST /Books' + sLineBreak +
    '{"title":"Ada"}' + sLineBreak +
    'DELETE /Books/1');
  Dext.Assertions.Should(Length(Parts)).Be(3);
  Dext.Assertions.Should(Parts[0].Method).Be('GET');
  Dext.Assertions.Should(Parts[1].Method).Be('POST');
  Dext.Assertions.Should(Parts[1].Body.Contains('Ada')).BeTrue;
  Dext.Assertions.Should(Parts[2].Method).Be('DELETE');
end;

end.
