{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit Dext.Hosting.CLI.Tools.DocGen.XmlDoc;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Generics.Collections,
  System.StrUtils;

type
  /// <summary>One <c>&lt;param&gt;</c> entry extracted from XML documentation.</summary>
  TXmlDocParam = record
    Name: string;
    Description: string;
  end;

  /// <summary>Structured XMLDoc parts above a Delphi declaration.</summary>
  TXmlDocParts = record
    Summary: string;
    Remarks: string;
    Returns: string;
    Params: TArray<TXmlDocParam>;
    function IsEmpty: Boolean;
    function ToHtml: string;
    function ToMarkdown: string;
  end;

  /// <summary>Parses consecutive <c>///</c> lines above a 1-based declaration line.</summary>
  TXmlDocParser = class
  public
    /// <summary>
    ///   Reads XML documentation comments immediately above <c>ADeclarationLine</c>
    ///   (1-based, as reported by DelphiAST).
    /// </summary>
    class function ParseAbove(const ALines: TArray<string>;
      ADeclarationLine: Integer): TXmlDocParts; static;
    /// <summary>Extracts the inner text of the first matching XML tag.</summary>
    class function ExtractTag(const ADoc, ATag: string): string; static;
    /// <summary>Extracts all <c>&lt;param name="..."&gt;</c> entries.</summary>
    class function ExtractParams(const ADoc: string): TArray<TXmlDocParam>; static;
  end;

implementation

function CollapseWs(const S: string): string;
var
  Parts: TArray<string>;
  P: string;
  SB: TStringBuilder;
begin
  Parts := S.Split([#13, #10], TStringSplitOptions.ExcludeEmpty);
  SB := TStringBuilder.Create;
  try
    for P in Parts do
    begin
      if SB.Length > 0 then
        SB.Append(' ');
      SB.Append(P.Trim);
    end;
    Result := SB.ToString.Trim;
  finally
    SB.Free;
  end;
end;

function TXmlDocParts.IsEmpty: Boolean;
begin
  Result := (Summary = '') and (Remarks = '') and (Returns = '') and (Length(Params) = 0);
end;

function TXmlDocParts.ToHtml: string;
var
  SB: TStringBuilder;
  P: TXmlDocParam;
begin
  if IsEmpty then
    Exit('');
  SB := TStringBuilder.Create;
  try
    if Summary <> '' then
      SB.Append(Summary.Replace('<', '&lt;').Replace('>', '&gt;'));
    if Length(Params) > 0 then
    begin
      if SB.Length > 0 then
        SB.Append('<br/>');
      SB.Append('<div class="xmldoc-params"><strong>Parameters</strong><ul>');
      for P in Params do
        SB.AppendFormat('<li><code>%s</code> — %s</li>',
          [P.Name.Replace('<', '&lt;').Replace('>', '&gt;'),
           P.Description.Replace('<', '&lt;').Replace('>', '&gt;')]);
      SB.Append('</ul></div>');
    end;
    if Returns <> '' then
    begin
      if SB.Length > 0 then
        SB.Append('<br/>');
      SB.AppendFormat('<div class="xmldoc-returns"><strong>Returns</strong> %s</div>',
        [Returns.Replace('<', '&lt;').Replace('>', '&gt;')]);
    end;
    if Remarks <> '' then
    begin
      if SB.Length > 0 then
        SB.Append('<br/>');
      SB.AppendFormat('<div class="xmldoc-remarks"><em>%s</em></div>',
        [Remarks.Replace('<', '&lt;').Replace('>', '&gt;')]);
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function TXmlDocParts.ToMarkdown: string;
var
  SB: TStringBuilder;
  P: TXmlDocParam;
begin
  if IsEmpty then
    Exit('');
  SB := TStringBuilder.Create;
  try
    if Summary <> '' then
      SB.AppendLine(Summary);
    if Length(Params) > 0 then
    begin
      SB.AppendLine;
      SB.AppendLine('**Parameters**');
      for P in Params do
        SB.AppendLine(Format('- `%s`: %s', [P.Name, P.Description]));
    end;
    if Returns <> '' then
    begin
      SB.AppendLine;
      SB.AppendLine('**Returns**');
      SB.AppendLine(Returns);
    end;
    if Remarks <> '' then
    begin
      SB.AppendLine;
      SB.AppendLine('**Remarks**');
      SB.AppendLine(Remarks);
    end;
    Result := SB.ToString.Trim;
  finally
    SB.Free;
  end;
end;

class function TXmlDocParser.ExtractTag(const ADoc, ATag: string): string;
var
  OpenTag, CloseTag: string;
  StartP, EndP: Integer;
begin
  Result := '';
  OpenTag := '<' + ATag + '>';
  CloseTag := '</' + ATag + '>';
  StartP := ADoc.ToLower.IndexOf(OpenTag.ToLower);
  if StartP < 0 then
    Exit;
  StartP := StartP + Length(OpenTag);
  EndP := ADoc.ToLower.IndexOf(CloseTag.ToLower, StartP);
  if EndP < StartP then
    Exit;
  Result := CollapseWs(ADoc.Substring(StartP, EndP - StartP));
end;

class function TXmlDocParser.ExtractParams(const ADoc: string): TArray<TXmlDocParam>;
var
  LowerDoc, Chunk, Name, Body: string;
  SearchFrom, OpenP, CloseP, NameStart, NameEnd, BodyStart: Integer;
  List: TList<TXmlDocParam>;
  Item: TXmlDocParam;
begin
  List := TList<TXmlDocParam>.Create;
  try
    LowerDoc := ADoc.ToLower;
    SearchFrom := 0;
    while True do
    begin
      OpenP := LowerDoc.IndexOf('<param', SearchFrom);
      if OpenP < 0 then
        Break;
      CloseP := LowerDoc.IndexOf('</param>', OpenP);
      if CloseP < 0 then
        Break;
      Chunk := ADoc.Substring(OpenP, CloseP - OpenP);
      NameStart := Chunk.ToLower.IndexOf('name="');
      Name := '';
      Body := '';
      if NameStart >= 0 then
      begin
        NameStart := NameStart + 6;
        NameEnd := Chunk.IndexOf('"', NameStart);
        if NameEnd > NameStart then
          Name := Chunk.Substring(NameStart, NameEnd - NameStart);
      end;
      BodyStart := Chunk.IndexOf('>');
      if BodyStart >= 0 then
        Body := CollapseWs(Chunk.Substring(BodyStart + 1));
      if Name <> '' then
      begin
        Item.Name := Name;
        Item.Description := Body;
        List.Add(Item);
      end;
      SearchFrom := CloseP + 8;
    end;
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

class function TXmlDocParser.ParseAbove(const ALines: TArray<string>;
  ADeclarationLine: Integer): TXmlDocParts;
var
  I, StartIdx, EndIdx: Integer;
  Comment, Doc: string;
  SB: TStringBuilder;
begin
  Result := Default(TXmlDocParts);
  if (ADeclarationLine < 1) or (Length(ALines) = 0) then
    Exit;

  // DeclarationLine is 1-based; comments sit on previous lines.
  EndIdx := ADeclarationLine - 2;
  if EndIdx < 0 then
    Exit;

  StartIdx := EndIdx;
  while (StartIdx >= 0) and ALines[StartIdx].TrimLeft.StartsWith('///') do
    Dec(StartIdx);
  Inc(StartIdx); // first /// line

  if StartIdx > EndIdx then
    Exit;

  SB := TStringBuilder.Create;
  try
    for I := StartIdx to EndIdx do
    begin
      Comment := ALines[I].TrimLeft;
      if Comment.StartsWith('///') then
        Comment := Comment.Substring(3).Trim
      else
        Continue;
      if SB.Length > 0 then
        SB.AppendLine;
      SB.Append(Comment);
    end;
    Doc := SB.ToString;
  finally
    SB.Free;
  end;

  if Doc = '' then
    Exit;

  Result.Summary := ExtractTag(Doc, 'summary');
  Result.Remarks := ExtractTag(Doc, 'remarks');
  Result.Returns := ExtractTag(Doc, 'returns');
  Result.Params := ExtractParams(Doc);

  // Bare /// lines without tags → treat whole block as summary.
  if Result.IsEmpty then
    Result.Summary := CollapseWs(Doc);
end;

end.
