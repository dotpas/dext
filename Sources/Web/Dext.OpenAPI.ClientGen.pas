{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{           Licensed under the Apache License, Version 2.0 (the "License"); }
{           you may not use this file except in compliance with the License.}
{           You may obtain a copy of the License at                         }
{                                                                           }
{               http://www.apache.org/licenses/LICENSE-2.0                  }
{                                                                           }
{           Unless required by applicable law or agreed to in writing,      }
{           software distributed under the License is distributed on an     }
{           "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    }
{           either express or implied. See the License for the specific     }
{           language governing permissions and limitations under the        }
{           License.                                                        }
{                                                                           }
{***************************************************************************}
unit Dext.OpenAPI.ClientGen;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.JSON,
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils;

type
  /// <summary>Options for OpenAPI → Delphi REST client generation.</summary>
  TOpenAPIClientGenOptions = record
    UnitName: string;
    ClientClassName: string;
    DefaultBaseUrl: string;
  end;

  /// <summary>
  ///   MVP generator: OpenAPI 3.x JSON → Delphi unit using <c>Dext.Net.RestClient</c>.
  ///   Emits operation methods (path/query/header params + optional JSON body) and
  ///   simple object schemas as records. Typed response DTOs and auth schemes are follow-ups.
  /// </summary>
  TOpenAPIClientGenerator = class
  public
    class function DefaultOptions: TOpenAPIClientGenOptions; static;
    class function GenerateFromJson(const AJson: string;
      const AOptions: TOpenAPIClientGenOptions): string; static;
    class function GenerateFromFile(const AOpenApiPath: string;
      const AOptions: TOpenAPIClientGenOptions): string; static;
    class procedure GenerateToFile(const AOpenApiPath, AOutputPath: string;
      const AOptions: TOpenAPIClientGenOptions); static;
  end;

implementation

type
  TGenParam = record
    Name: string;
    DelphiName: string;
    DelphiType: string;
    Location: string; // path | query | header
    Required: Boolean;
  end;

  TGenOp = record
    MethodName: string;
    HttpMethod: string;
    PathTemplate: string;
    Summary: string;
    Params: TArray<TGenParam>;
    HasJsonBody: Boolean;
    BodyTypeName: string; // empty → string JsonBody; else record type
  end;

  TGenProp = record
    Name: string;
    DelphiName: string;
    DelphiType: string;
  end;

  TGenSchema = record
    Name: string;
    Props: TArray<TGenProp>;
  end;

function IsReservedWord(const AName: string): Boolean;
const
  Words: array[0..40] of string = (
    'and', 'array', 'as', 'asm', 'begin', 'case', 'class', 'const', 'constructor',
    'destructor', 'div', 'do', 'downto', 'else', 'end', 'except', 'exports', 'file',
    'finalization', 'finally', 'for', 'function', 'goto', 'if', 'implementation',
    'in', 'inherited', 'initialization', 'inline', 'interface', 'is', 'label',
    'library', 'mod', 'nil', 'not', 'object', 'of', 'or', 'packed', 'procedure');
var
  W: string;
begin
  for W in Words do
    if SameText(W, AName) then
      Exit(True);
  Result := False;
end;

function SanitizeIdent(const ARaw: string; const APrefixIfNeeded: string = ''): string;
var
  i: Integer;
  Ch: Char;
  Builder: string;
begin
  Builder := '';
  for i := 1 to Length(ARaw) do
  begin
    Ch := ARaw[i];
    if CharInSet(Ch, ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
      Builder := Builder + Ch
    else if (Ch = '-') or (Ch = ' ') or (Ch = '.') then
      Builder := Builder + '_';
  end;
  if Builder = '' then
    Builder := 'Item';
  if CharInSet(Builder[1], ['0'..'9']) then
    Builder := 'N' + Builder;
  if IsReservedWord(Builder) then
    Builder := APrefixIfNeeded + Builder;
  Result := Builder;
end;

function ToPascalIdent(const ARaw: string): string;
var
  Parts: TArray<string>;
  Part, Clean: string;
begin
  Clean := ARaw.Replace('-', '_').Replace('.', '_').Replace(' ', '_');
  Parts := Clean.Split(['_']);
  Result := '';
  for Part in Parts do
  begin
    if Part = '' then
      Continue;
    Result := Result + UpperCase(Part[1]) + Copy(Part, 2, MaxInt);
  end;
  if Result = '' then
    Result := 'Item';
  Result := SanitizeIdent(Result);
end;

function SchemaTypeToDelphi(ASchema: TJSONObject): string;
var
  Typ, Fmt: string;
begin
  if ASchema = nil then
    Exit('string');
  Typ := '';
  Fmt := '';
  if ASchema.GetValue('type') <> nil then
    Typ := ASchema.GetValue('type').Value;
  if ASchema.GetValue('format') <> nil then
    Fmt := ASchema.GetValue('format').Value;
  if SameText(Typ, 'integer') then
  begin
    if SameText(Fmt, 'int64') then
      Exit('Int64');
    Exit('Integer');
  end;
  if SameText(Typ, 'number') then
    Exit('Double');
  if SameText(Typ, 'boolean') then
    Exit('Boolean');
  Result := 'string';
end;

function RefToTypeName(const ARef: string): string;
var
  Parts: TArray<string>;
  Leaf: string;
begin
  // #/components/schemas/Pet
  Parts := ARef.Split(['/']);
  if Length(Parts) = 0 then
    Exit('TDto');
  Leaf := Parts[High(Parts)];
  Result := 'T' + ToPascalIdent(Leaf);
end;

function ParamToDelphiArg(const P: TGenParam): string;
begin
  Result := Format('const %s: %s', [P.DelphiName, P.DelphiType]);
end;

function ParamValueExpr(const P: TGenParam): string;
begin
  if SameText(P.DelphiType, 'string') then
    Result := P.DelphiName
  else if SameText(P.DelphiType, 'Boolean') then
    Result := Format('BoolToStr(%s, True)', [P.DelphiName])
  else if SameText(P.DelphiType, 'Double') then
    Result := Format('FloatToStr(%s)', [P.DelphiName])
  else
    Result := Format('IntToStr(%s)', [P.DelphiName]);
end;

class function TOpenAPIClientGenerator.DefaultOptions: TOpenAPIClientGenOptions;
begin
  Result.UnitName := 'GeneratedApiClient';
  Result.ClientClassName := 'TGeneratedApiClient';
  Result.DefaultBaseUrl := '';
end;

class function TOpenAPIClientGenerator.GenerateFromFile(const AOpenApiPath: string;
  const AOptions: TOpenAPIClientGenOptions): string;
begin
  Result := GenerateFromJson(TFile.ReadAllText(AOpenApiPath, TEncoding.UTF8), AOptions);
end;

class procedure TOpenAPIClientGenerator.GenerateToFile(const AOpenApiPath, AOutputPath: string;
  const AOptions: TOpenAPIClientGenOptions);
begin
  TFile.WriteAllText(AOutputPath, GenerateFromFile(AOpenApiPath, AOptions), TEncoding.UTF8);
end;

class function TOpenAPIClientGenerator.GenerateFromJson(const AJson: string;
  const AOptions: TOpenAPIClientGenOptions): string;
var
  Root, Info, PathsObj, PathItem, OpObj, Components, SchemasObj, SchemaObj,
    PropsObj, ParamObj, SchemaNode, ContentObj, Media, Rb: TJSONObject;
  RootVal, PathsVal, ComponentsVal, SchemasVal, PropsVal, ParamsVal, ServersVal: TJSONValue;
  PathPair, SchemaPair, PropPair, MethodPair: TJSONPair;
  Methods: TArray<string>;
  HttpVerb: string;
  Ops: TList<TGenOp>;
  Schemas: TList<TGenSchema>;
  Op: TGenOp;
  Schema: TGenSchema;
  Prop: TGenProp;
  Param: TGenParam;
  i, j: Integer;
  BaseUrl, UnitName, ClassName, OpId, BodyType: string;
  Lines: TStringList;
  Sig, ArgList: string;
  UsedNames: TDictionary<string, Integer>;
  ServerArr: TJSONArray;
  ParamsArr: TJSONArray;
  HasBody: Boolean;

  function UniqueMethodName(const ABase: string): string;
  var
    N: Integer;
  begin
    Result := ABase;
    if UsedNames.TryGetValue(Result, N) then
    begin
      Inc(N);
      UsedNames[Result] := N;
      Result := ABase + IntToStr(N);
    end
    else
      UsedNames.Add(Result, 1);
  end;

  procedure ParseOperation(const APath, AMethod: string; AOp: TJSONObject);
  var
    k: Integer;
    Loc, PName, LocalOpId: string;
    PSchema: TJSONObject;
    LocalParamObj, LocalRb, LocalContent, LocalMedia, LocalSchemaNode: TJSONObject;
    LocalParams: TJSONArray;
    LocalParam: TGenParam;
    LocalOp: TGenOp;
    MediaPair: TJSONPair;
    LocalHasBody: Boolean;
    LocalBodyType: string;
  begin
    if AOp = nil then
      Exit;
    LocalOp := Default(TGenOp);
    LocalOp.HttpMethod := UpperCase(AMethod);
    LocalOp.PathTemplate := APath;
    if AOp.GetValue('operationId') <> nil then
      LocalOpId := AOp.GetValue('operationId').Value
    else
      LocalOpId := LowerCase(AMethod) + '_' + APath.Replace('/', '_').Replace('{', '').Replace('}', '');
    LocalOp.MethodName := UniqueMethodName(ToPascalIdent(LocalOpId));
    if AOp.GetValue('summary') <> nil then
      LocalOp.Summary := AOp.GetValue('summary').Value;

    LocalParams := AOp.GetValue('parameters') as TJSONArray;
    if LocalParams <> nil then
    begin
      SetLength(LocalOp.Params, LocalParams.Count);
      for k := 0 to LocalParams.Count - 1 do
      begin
        LocalParamObj := LocalParams.Items[k] as TJSONObject;
        LocalParam := Default(TGenParam);
        PName := '';
        Loc := 'query';
        if LocalParamObj.GetValue('name') <> nil then
          PName := LocalParamObj.GetValue('name').Value;
        if LocalParamObj.GetValue('in') <> nil then
          Loc := LocalParamObj.GetValue('in').Value;
        LocalParam.Name := PName;
        LocalParam.Location := Loc.ToLower;
        LocalParam.DelphiName := 'A' + ToPascalIdent(PName);
        LocalParam.Required := (LocalParamObj.GetValue('required') is TJSONTrue) or
          SameText(LocalParam.Location, 'path');
        PSchema := LocalParamObj.GetValue('schema') as TJSONObject;
        LocalParam.DelphiType := SchemaTypeToDelphi(PSchema);
        LocalOp.Params[k] := LocalParam;
      end;
    end;

    LocalHasBody := False;
    LocalBodyType := '';
    LocalRb := AOp.GetValue('requestBody') as TJSONObject;
    if LocalRb <> nil then
    begin
      LocalContent := LocalRb.GetValue('content') as TJSONObject;
      if LocalContent <> nil then
      begin
        LocalMedia := LocalContent.GetValue('application/json') as TJSONObject;
        if LocalMedia = nil then
          for MediaPair in LocalContent do
          begin
            LocalMedia := MediaPair.JsonValue as TJSONObject;
            Break;
          end;
        if LocalMedia <> nil then
        begin
          LocalHasBody := True;
          LocalSchemaNode := LocalMedia.GetValue('schema') as TJSONObject;
          if (LocalSchemaNode <> nil) and (LocalSchemaNode.GetValue('$ref') <> nil) then
            LocalBodyType := RefToTypeName(LocalSchemaNode.GetValue('$ref').Value);
        end;
      end;
    end;
    LocalOp.HasJsonBody := LocalHasBody;
    LocalOp.BodyTypeName := LocalBodyType;
    Ops.Add(LocalOp);
  end;

begin
  RootVal := TJSONObject.ParseJSONValue(AJson);
  if not (RootVal is TJSONObject) then
    raise Exception.Create('OpenAPI document must be a JSON object');
  Root := TJSONObject(RootVal);
  Ops := TList<TGenOp>.Create;
  Schemas := TList<TGenSchema>.Create;
  UsedNames := TDictionary<string, Integer>.Create;
  Lines := TStringList.Create;
  try
    UnitName := AOptions.UnitName;
    if UnitName = '' then
      UnitName := 'GeneratedApiClient';
    ClassName := AOptions.ClientClassName;
    if ClassName = '' then
      ClassName := 'TGeneratedApiClient';
    if not ClassName.StartsWith('T') then
      ClassName := 'T' + ClassName;

    BaseUrl := AOptions.DefaultBaseUrl;
    ServersVal := Root.GetValue('servers');
    if (BaseUrl = '') and (ServersVal is TJSONArray) then
    begin
      ServerArr := TJSONArray(ServersVal);
      if (ServerArr.Count > 0) and (ServerArr.Items[0] is TJSONObject) then
        if TJSONObject(ServerArr.Items[0]).GetValue('url') <> nil then
          BaseUrl := TJSONObject(ServerArr.Items[0]).GetValue('url').Value;
    end;

    Info := Root.GetValue('info') as TJSONObject;

    // Schemas
    ComponentsVal := Root.GetValue('components');
    if ComponentsVal is TJSONObject then
    begin
      Components := TJSONObject(ComponentsVal);
      SchemasVal := Components.GetValue('schemas');
      if SchemasVal is TJSONObject then
      begin
        SchemasObj := TJSONObject(SchemasVal);
        for SchemaPair in SchemasObj do
        begin
          SchemaObj := SchemaPair.JsonValue as TJSONObject;
          if SchemaObj = nil then
            Continue;
          Schema := Default(TGenSchema);
          Schema.Name := 'T' + ToPascalIdent(SchemaPair.JsonString.Value);
          PropsVal := SchemaObj.GetValue('properties');
          if PropsVal is TJSONObject then
          begin
            PropsObj := TJSONObject(PropsVal);
            SetLength(Schema.Props, 0);
            for PropPair in PropsObj do
            begin
              Prop := Default(TGenProp);
              Prop.Name := PropPair.JsonString.Value;
              Prop.DelphiName := SanitizeIdent(Prop.Name);
              Prop.DelphiType := SchemaTypeToDelphi(PropPair.JsonValue as TJSONObject);
              Schema.Props := Schema.Props + [Prop];
            end;
          end;
          Schemas.Add(Schema);
        end;
      end;
    end;

    // Paths
    PathsVal := Root.GetValue('paths');
    if PathsVal is TJSONObject then
    begin
      PathsObj := TJSONObject(PathsVal);
      Methods := TArray<string>.Create('get', 'post', 'put', 'delete', 'patch', 'head', 'options');
      for PathPair in PathsObj do
      begin
        PathItem := PathPair.JsonValue as TJSONObject;
        if PathItem = nil then
          Continue;
        for HttpVerb in Methods do
        begin
          OpObj := PathItem.GetValue(HttpVerb) as TJSONObject;
          ParseOperation(PathPair.JsonString.Value, HttpVerb, OpObj);
        end;
      end;
    end;

    // Emit unit
    Lines.Add('{ Auto-generated by dext generate client - do not edit by hand. }');
    Lines.Add(Format('unit %s;', [UnitName]));
    Lines.Add('');
    Lines.Add('interface');
    Lines.Add('');
    Lines.Add('uses');
    Lines.Add('  System.SysUtils,');
    Lines.Add('  Dext.Net.RestClient,');
    Lines.Add('  Dext.Net.RestRequest,');
    Lines.Add('  Dext.Threading.Async;');
    Lines.Add('');
    Lines.Add('type');
    if Schemas.Count > 0 then
    begin
      for i := 0 to Schemas.Count - 1 do
      begin
        Schema := Schemas[i];
        Lines.Add(Format('  %s = record', [Schema.Name]));
        for j := 0 to High(Schema.Props) do
          Lines.Add(Format('    %s: %s;', [Schema.Props[j].DelphiName, Schema.Props[j].DelphiType]));
        Lines.Add('  end;');
        Lines.Add('');
      end;
    end;

    Lines.Add(Format('  /// <summary>OpenAPI-generated REST client (MVP).</summary>', []));
    if Info <> nil then
    begin
      if Info.GetValue('title') <> nil then
        Lines.Add(Format('  /// <remarks>%s</remarks>',
          [StringReplace(Info.GetValue('title').Value, '}', '', [rfReplaceAll])]));
    end;
    Lines.Add(Format('  %s = record', [ClassName]));
    Lines.Add('  private');
    Lines.Add('    FBaseUrl: string;');
    Lines.Add('  public');
    Lines.Add(Format('    class function Create(const ABaseUrl: string = ''''): %s; static;', [ClassName]));
    Lines.Add('    property BaseUrl: string read FBaseUrl;');
    for i := 0 to Ops.Count - 1 do
    begin
      Op := Ops[i];
      ArgList := '';
      for j := 0 to High(Op.Params) do
      begin
        if ArgList <> '' then
          ArgList := ArgList + '; ';
        ArgList := ArgList + ParamToDelphiArg(Op.Params[j]);
      end;
      if Op.HasJsonBody then
      begin
        if ArgList <> '' then
          ArgList := ArgList + '; ';
        if Op.BodyTypeName <> '' then
          ArgList := ArgList + Format('const ABody: %s', [Op.BodyTypeName])
        else
          ArgList := ArgList + 'const ABody: string';
      end;
      if Op.Summary <> '' then
        Lines.Add(Format('    /// <summary>%s</summary>',
          [StringReplace(Op.Summary, '}', '', [rfReplaceAll])]));
      if ArgList = '' then
        Lines.Add(Format('    function %s: TAsyncBuilder<IRestResponse>;', [Op.MethodName]))
      else
        Lines.Add(Format('    function %s(%s): TAsyncBuilder<IRestResponse>;',
          [Op.MethodName, ArgList]));
    end;
    Lines.Add('  end;');
    Lines.Add('');
    Lines.Add('implementation');
    Lines.Add('');
    Lines.Add(Format('{ %s }', [ClassName]));
    Lines.Add('');
    Lines.Add(Format('class function %s.Create(const ABaseUrl: string): %s;', [ClassName, ClassName]));
    Lines.Add('begin');
    Lines.Add('  if ABaseUrl <> '''' then');
    Lines.Add('    Result.FBaseUrl := ABaseUrl');
    Lines.Add('  else');
    Lines.Add(Format('    Result.FBaseUrl := ''%s'';',
      [StringReplace(BaseUrl, '''', '''''', [rfReplaceAll])]));
    Lines.Add('end;');
    Lines.Add('');

    for i := 0 to Ops.Count - 1 do
    begin
      Op := Ops[i];
      ArgList := '';
      for j := 0 to High(Op.Params) do
      begin
        if ArgList <> '' then
          ArgList := ArgList + '; ';
        ArgList := ArgList + ParamToDelphiArg(Op.Params[j]);
      end;
      if Op.HasJsonBody then
      begin
        if ArgList <> '' then
          ArgList := ArgList + '; ';
        if Op.BodyTypeName <> '' then
          ArgList := ArgList + Format('const ABody: %s', [Op.BodyTypeName])
        else
          ArgList := ArgList + 'const ABody: string';
      end;
      if ArgList = '' then
        Sig := Format('function %s.%s: TAsyncBuilder<IRestResponse>;',
          [ClassName, Op.MethodName])
      else
        Sig := Format('function %s.%s(%s): TAsyncBuilder<IRestResponse>;',
          [ClassName, Op.MethodName, ArgList]);
      Lines.Add(Sig);
      Lines.Add('var');
      Lines.Add('  LPath: string;');
      Lines.Add('  LReq: TRestRequest;');
      Lines.Add('begin');
      Lines.Add(Format('  LPath := ''%s'';',
        [StringReplace(Op.PathTemplate, '''', '''''', [rfReplaceAll])]));
      for j := 0 to High(Op.Params) do
        if SameText(Op.Params[j].Location, 'path') then
          Lines.Add(Format('  LPath := StringReplace(LPath, ''{%s}'', %s, [rfReplaceAll]);',
            [Op.Params[j].Name, ParamValueExpr(Op.Params[j])]));

      Lines.Add('  LReq := RestClient(FBaseUrl).Request');
      case IndexText(Op.HttpMethod, ['GET', 'POST', 'PUT', 'DELETE', 'PATCH', 'HEAD', 'OPTIONS']) of
        0: Lines.Add('    .Get(LPath)');
        1: Lines.Add('    .Post(LPath)');
        2: Lines.Add('    .Put(LPath)');
        3: Lines.Add('    .Delete(LPath)');
        4: Lines.Add('    .Patch(LPath)');
        5: Lines.Add('    .Get(LPath)'); // HEAD → Get for MVP
        6: Lines.Add('    .Get(LPath)');
      else
        Lines.Add('    .Get(LPath)');
      end;

      for j := 0 to High(Op.Params) do
      begin
        if SameText(Op.Params[j].Location, 'query') then
          Lines.Add(Format('    .QueryParam(''%s'', %s)',
            [Op.Params[j].Name, ParamValueExpr(Op.Params[j])]))
        else if SameText(Op.Params[j].Location, 'header') then
          Lines.Add(Format('    .Header(''%s'', %s)',
            [Op.Params[j].Name, ParamValueExpr(Op.Params[j])]));
      end;

      if Op.HasJsonBody then
      begin
        if Op.BodyTypeName <> '' then
          Lines.Add(Format('    .Body<%s>(ABody)', [Op.BodyTypeName]))
        else
          Lines.Add('    .JsonBody(ABody)');
      end;

      Lines.Add('    ;');
      Lines.Add('  Result := LReq.Execute;');
      Lines.Add('end;');
      Lines.Add('');
    end;

    Lines.Add('end.');
    Result := Lines.Text;
  finally
    Root.Free;
    Ops.Free;
    Schemas.Free;
    UsedNames.Free;
    Lines.Free;
  end;
end;

end.
