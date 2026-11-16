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
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S53 — Azure Blob IDextStorageProvider (Shared Key + SAS).                }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.Storage.Azure;

{$I Dext.inc}

interface

uses
  System.Classes,
  System.SysUtils,
  Dext.Collections,
  Dext.Cloud.Storage,
  Dext.Cloud.Azure.SharedKey,
  Dext.Threading.Async,
  Dext.Net.RestClient;

type
  TAzureMsHeader = record
    Name: string;
    Value: string;
  end;

  /// <summary>
  ///   Object storage over Azure Blob REST using Shared Key auth and SAS for presign.
  ///   Bucket maps to container; Key maps to blob name.
  /// </summary>
  TDextAzureBlobProvider = class(TInterfacedObject, IDextStorageProvider)
  private
    FConfig: TDextAzureBlobConfig;
    function Scheme: string;
    function Host: string;
    function IsAzuritePathStyle: Boolean;
    function BlobPath(const AContainer, ABlob: string): string;
    function ListPath(const AContainer: string): string;
    function Client: TRestClient;
    function CanonicalizedResource(const AAccountPath: string;
      const AQueryPairs: TArray<string>): string;
    function ShouldUseBlockList(Stream: TStream): Boolean;
    function EffectivePartSize: Int64;
    function UploadSingleAsync(const ABucket, AKey: string; Stream: TStream;
      const AContentType: string): TAsyncBuilder<Boolean>;
    function UploadBlockListAsync(const ABucket, AKey: string; Stream: TStream;
      const AContentType: string): TAsyncBuilder<Boolean>;
    class procedure SortStrings(var AItems: TArray<string>); static;
    class procedure SortMsHeaders(var AHeaders: TArray<TAzureMsHeader>); static;
    function SignAndExecute(
      const AMethod: TDextHttpMethod;
      const APath, AQuery: string;
      const AAccountPath: string;
      const AQueryPairs: TArray<string>;
      ABody: TStream;
      AOwnsBody: Boolean;
      const AContentType: string;
      AResponseStream: TStream;
      const AExtraMsHeaders: TArray<TAzureMsHeader>
    ): TAsyncBuilder<IRestResponse>;
    class function ParseListXml(const AXml: string): TArray<TDextStorageObject>; static;
    class function ExtractTag(const AXml, ATag: string): string; static;
    class function ExtractAllBlocks(const AXml, ATag: string): TArray<string>; static;
  public
    /// <summary>Base64 block id from zero-padded index (fixed length).</summary>
    class function BlockIdForIndex(AIndex: Integer): string; static;
    /// <summary>Builds Put Block List XML body.</summary>
    class function BuildBlockListXml(const ABlockIds: TArray<string>): string; static;
    /// <summary>Creates a provider from Azure Blob configuration.</summary>
    constructor Create(const AConfig: TDextAzureBlobConfig);
    function UploadAsync(const ABucket, AKey: string; Stream: TStream;
      const AContentType: string = ''): TAsyncBuilder<Boolean>;
    function DownloadAsync(const ABucket, AKey: string;
      Stream: TStream): TAsyncBuilder<Boolean>;
    function DeleteAsync(const ABucket, AKey: string): TAsyncBuilder<Boolean>;
    function ListObjectsAsync(const ABucket: string;
      const APrefix: string = ''): TAsyncBuilder<TArray<TDextStorageObject>>;
    function GetPresignedUrl(const ABucket, AKey: string;
      ExpiryMinutes: Integer): string;
  end;

implementation

uses
  System.DateUtils,
  System.NetEncoding,
  System.StrUtils,
  Dext.Net.RestRequest;

function TDextAzureBlobProvider.ShouldUseBlockList(Stream: TStream): Boolean;
var
  Threshold: Int64;
  Remaining: Int64;
begin
  Threshold := FConfig.MultipartThresholdBytes;
  if Threshold <= 0 then
    Exit(False);
  try
    Remaining := Stream.Size - Stream.Position;
  except
    Exit(False);
  end;
  Result := Remaining >= Threshold;
end;

function TDextAzureBlobProvider.EffectivePartSize: Int64;
begin
  Result := FConfig.MultipartPartSizeBytes;
  if Result <= 0 then
    Result := 8 * 1024 * 1024;
end;

class function TDextAzureBlobProvider.BlockIdForIndex(AIndex: Integer): string;
var
  Raw: string;
begin
  // Fixed-width ASCII so all block ids share the same decoded length.
  Raw := Format('block-%6.6d', [AIndex]);
  Result := TNetEncoding.Base64.EncodeBytesToString(TEncoding.UTF8.GetBytes(Raw));
  Result := StringReplace(Result, #13, '', [rfReplaceAll]);
  Result := StringReplace(Result, #10, '', [rfReplaceAll]);
end;

class function TDextAzureBlobProvider.BuildBlockListXml(
  const ABlockIds: TArray<string>): string;
var
  I: Integer;
  Builder: TStringBuilder;
begin
  Builder := TStringBuilder.Create;
  try
    Builder.Append('<?xml version="1.0" encoding="utf-8"?>');
    Builder.Append('<BlockList>');
    for I := 0 to High(ABlockIds) do
      Builder.Append('<Latest>').Append(ABlockIds[I]).Append('</Latest>');
    Builder.Append('</BlockList>');
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

function TDextAzureBlobProvider.Scheme: string;
begin
  if FConfig.UseSSL then
    Result := 'https'
  else
    Result := 'http';
end;

function TDextAzureBlobProvider.Host: string;
var
  Ep: string;
begin
  Ep := FConfig.Endpoint.Trim;
  Ep := StringReplace(Ep, 'https://', '', [rfIgnoreCase]);
  Ep := StringReplace(Ep, 'http://', '', [rfIgnoreCase]);
  Ep := Ep.TrimRight(['/']);
  if Ep = '' then
    Ep := Format('%s.blob.core.windows.net', [FConfig.AccountName]);
  Result := Ep;
end;

function TDextAzureBlobProvider.IsAzuritePathStyle: Boolean;
begin
  Result := (Pos('127.0.0.1', Host) > 0) or (Pos('localhost', LowerCase(Host)) > 0);
end;

constructor TDextAzureBlobProvider.Create(const AConfig: TDextAzureBlobConfig);
begin
  inherited Create;
  FConfig := AConfig;
  if FConfig.ApiVersion = '' then
    FConfig.ApiVersion := '2020-10-02';
end;

function TDextAzureBlobProvider.BlobPath(const AContainer, ABlob: string): string;
begin
  if IsAzuritePathStyle then
    Result := '/' + FConfig.AccountName + '/' + AContainer + '/' + ABlob
  else
    Result := '/' + AContainer + '/' + ABlob;
end;

function TDextAzureBlobProvider.ListPath(const AContainer: string): string;
begin
  if IsAzuritePathStyle then
    Result := '/' + FConfig.AccountName + '/' + AContainer
  else
    Result := '/' + AContainer;
end;

function TDextAzureBlobProvider.Client: TRestClient;
begin
  Result := RestClient(Format('%s://%s', [Scheme, Host]))
    .AllowSelfSigned(not FConfig.UseSSL);
end;

class procedure TDextAzureBlobProvider.SortStrings(var AItems: TArray<string>);
var
  i: Integer;
  j: Integer;
  Temp: string;
begin
  for i := 0 to High(AItems) - 1 do
    for j := i + 1 to High(AItems) do
      if CompareText(AItems[i], AItems[j]) > 0 then
      begin
        Temp := AItems[i];
        AItems[i] := AItems[j];
        AItems[j] := Temp;
      end;
end;

class procedure TDextAzureBlobProvider.SortMsHeaders(var AHeaders: TArray<TAzureMsHeader>);
var
  i: Integer;
  j: Integer;
  Temp: TAzureMsHeader;
begin
  for i := 0 to High(AHeaders) - 1 do
    for j := i + 1 to High(AHeaders) do
      if CompareText(AHeaders[i].Name, AHeaders[j].Name) > 0 then
      begin
        Temp := AHeaders[i];
        AHeaders[i] := AHeaders[j];
        AHeaders[j] := Temp;
      end;
end;

function TDextAzureBlobProvider.CanonicalizedResource(const AAccountPath: string;
  const AQueryPairs: TArray<string>): string;
var
  Sorted: TArray<string>;
  i: Integer;
  Builder: TStringBuilder;
begin
  Sorted := Copy(AQueryPairs);
  SortStrings(Sorted);

  Builder := TStringBuilder.Create;
  try
    Builder.Append('/').Append(FConfig.AccountName).Append(AAccountPath);
    for i := 0 to High(Sorted) do
    begin
      Builder.Append(#10);
      Builder.Append(Sorted[i]);
    end;
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

function TDextAzureBlobProvider.SignAndExecute(
  const AMethod: TDextHttpMethod;
  const APath, AQuery: string;
  const AAccountPath: string;
  const AQueryPairs: TArray<string>;
  ABody: TStream;
  AOwnsBody: Boolean;
  const AContentType: string;
  AResponseStream: TStream;
  const AExtraMsHeaders: TArray<TAzureMsHeader>): TAsyncBuilder<IRestResponse>;
var
  UtcNow: TDateTime;
  MsDate: string;
  ContentLength: string;
  HeadersCanon: TStringBuilder;
  MsHeaders: TArray<TAzureMsHeader>;
  Req: TAzureSharedKeyRequest;
  StringToSign: string;
  Auth: string;
  ClientInst: TRestClient;
  Builder: TRestRequest;
  Endpoint: string;
  i: Integer;
  MethodStr: string;
begin
  case AMethod of
    hmGET: MethodStr := 'GET';
    hmPUT: MethodStr := 'PUT';
    hmPOST: MethodStr := 'POST';
    hmDELETE: MethodStr := 'DELETE';
    hmHEAD: MethodStr := 'HEAD';
  else
    MethodStr := 'GET';
  end;

  UtcNow := TTimeZone.Local.ToUniversalTime(Now);
  MsDate := TDextAzureSharedKey.FormatIso8601Utc(UtcNow);

  ContentLength := '';
  if ABody <> nil then
  begin
    try
      ContentLength := IntToStr(ABody.Size - ABody.Position);
    except
      ContentLength := '';
    end;
  end
  else if AMethod = hmPUT then
    ContentLength := '0';

  SetLength(MsHeaders, 2 + Length(AExtraMsHeaders));
  MsHeaders[0].Name := 'x-ms-date';
  MsHeaders[0].Value := MsDate;
  MsHeaders[1].Name := 'x-ms-version';
  MsHeaders[1].Value := FConfig.ApiVersion;
  for i := 0 to High(AExtraMsHeaders) do
  begin
    MsHeaders[2 + i].Name := LowerCase(AExtraMsHeaders[i].Name);
    MsHeaders[2 + i].Value := AExtraMsHeaders[i].Value;
  end;
  SortMsHeaders(MsHeaders);

  HeadersCanon := TStringBuilder.Create;
  try
    for i := 0 to High(MsHeaders) do
      HeadersCanon.Append(LowerCase(MsHeaders[i].Name)).Append(':')
        .Append(MsHeaders[i].Value).Append(#10);

    Req.Method := MethodStr;
    Req.ContentLength := ContentLength;
    Req.ContentType := AContentType;
    Req.CanonicalizedHeaders := HeadersCanon.ToString;
    Req.CanonicalizedResource := CanonicalizedResource(AAccountPath, AQueryPairs);
  finally
    HeadersCanon.Free;
  end;

  StringToSign := TDextAzureSharedKey.BuildStringToSign(Req);
  Auth := TDextAzureSharedKey.AuthorizationHeader(
    FConfig.AccountName, FConfig.AccountKey, StringToSign);

  ClientInst := Client;
  if AQuery <> '' then
    Endpoint := APath + '?' + AQuery
  else
    Endpoint := APath;
  Builder := ClientInst.Request(AMethod, Endpoint);
  for i := 0 to High(MsHeaders) do
    Builder := Builder.Header(MsHeaders[i].Name, MsHeaders[i].Value);
  Builder := Builder.Header('Authorization', Auth);
  if AContentType <> '' then
    Builder := Builder.Header('Content-Type', AContentType);
  if ABody <> nil then
    Builder := Builder.Body(ABody, AOwnsBody);

  if AResponseStream <> nil then
    Result := Builder.ExecuteInto(AResponseStream)
  else
    Result := Builder.Execute;
end;

class function TDextAzureBlobProvider.ExtractTag(const AXml, ATag: string): string;
var
  OpenTag: string;
  CloseTag: string;
  StartPos: Integer;
  EndPos: Integer;
begin
  OpenTag := '<' + ATag + '>';
  CloseTag := '</' + ATag + '>';
  StartPos := Pos(OpenTag, AXml);
  if StartPos = 0 then
  begin
    // Handle namespaced tags loosely: <Name ...>
    OpenTag := '<' + ATag;
    StartPos := Pos(OpenTag, AXml);
    if StartPos = 0 then
      Exit('');
    StartPos := Pos('>', AXml, StartPos);
    if StartPos = 0 then
      Exit('');
    Inc(StartPos);
  end
  else
    StartPos := StartPos + Length(OpenTag);
  EndPos := PosEx(CloseTag, AXml, StartPos);
  if EndPos = 0 then
    Exit('');
  Result := Copy(AXml, StartPos, EndPos - StartPos);
end;

class function TDextAzureBlobProvider.ExtractAllBlocks(const AXml, ATag: string): TArray<string>;
var
  OpenTag: string;
  CloseTag: string;
  StartPos: Integer;
  EndPos: Integer;
  Blocks: IList<string>;
begin
  Blocks := TCollections.CreateList<string>;
  OpenTag := '<' + ATag;
  CloseTag := '</' + ATag + '>';
  StartPos := Pos(OpenTag, AXml);
  while StartPos > 0 do
  begin
    StartPos := Pos('>', AXml, StartPos);
    if StartPos = 0 then
      Break;
    Inc(StartPos);
    EndPos := PosEx(CloseTag, AXml, StartPos);
    if EndPos = 0 then
      Break;
    Blocks.Add(Copy(AXml, StartPos, EndPos - StartPos));
    StartPos := PosEx(OpenTag, AXml, EndPos + Length(CloseTag));
  end;
  Result := Blocks.ToArray;
end;

class function TDextAzureBlobProvider.ParseListXml(const AXml: string): TArray<TDextStorageObject>;
var
  Blocks: TArray<string>;
  i: Integer;
  Obj: TDextStorageObject;
  SizeStr: string;
  LastModified: string;
begin
  Blocks := ExtractAllBlocks(AXml, 'Blob');
  SetLength(Result, Length(Blocks));
  for i := 0 to High(Blocks) do
  begin
    FillChar(Obj, SizeOf(Obj), 0);
    Obj.Key := ExtractTag(Blocks[i], 'Name');
    SizeStr := ExtractTag(Blocks[i], 'Content-Length');
    if SizeStr = '' then
      SizeStr := ExtractTag(Blocks[i], 'ContentLength');
    if SizeStr <> '' then
      Obj.Size := StrToInt64Def(SizeStr, 0);
    LastModified := ExtractTag(Blocks[i], 'Last-Modified');
    if LastModified = '' then
      LastModified := ExtractTag(Blocks[i], 'LastModified');
    if LastModified <> '' then
      Obj.LastModified := ISO8601ToDate(LastModified, False);
    Obj.ETag := StringReplace(ExtractTag(Blocks[i], 'Etag'), '"', '', [rfReplaceAll]);
    if Obj.ETag = '' then
      Obj.ETag := StringReplace(ExtractTag(Blocks[i], 'ETag'), '"', '', [rfReplaceAll]);
    Obj.ContentType := ExtractTag(Blocks[i], 'Content-Type');
    Result[i] := Obj;
  end;
end;

function TDextAzureBlobProvider.UploadSingleAsync(const ABucket, AKey: string;
  Stream: TStream; const AContentType: string): TAsyncBuilder<Boolean>;
var
  Path: string;
  AccountPath: string;
  Extra: TArray<TAzureMsHeader>;
begin
  Path := BlobPath(ABucket, AKey);
  AccountPath := '/' + ABucket + '/' + AKey;
  SetLength(Extra, 1);
  Extra[0].Name := 'x-ms-blob-type';
  Extra[0].Value := 'BlockBlob';

  Result := SignAndExecute(hmPUT, Path, '', AccountPath, nil, Stream, False,
    AContentType, nil, Extra)
    .ThenBy<Boolean>(
      function(Resp: IRestResponse): Boolean
      begin
        if not Resp.IsSuccess then
          raise EDextStorageException.CreateFmt(
            'Azure Blob upload failed (%d): %s', [Resp.StatusCode, Resp.ContentString]);
        Result := True;
      end);
end;

function TDextAzureBlobProvider.UploadBlockListAsync(const ABucket, AKey: string;
  Stream: TStream; const AContentType: string): TAsyncBuilder<Boolean>;
var
  Bucket: string;
  Key: string;
  ContentType: string;
  Source: TStream;
  PartSize: Int64;
begin
  Bucket := ABucket;
  Key := AKey;
  ContentType := AContentType;
  Source := Stream;
  PartSize := EffectivePartSize;

  Result := TAsyncTask.Run<Boolean>(
    function: Boolean
    var
      Path: string;
      AccountPath: string;
      Resp: IRestResponse;
      PartStream: TMemoryStream;
      BytesRead: Integer;
      BlockIndex: Integer;
      BlockIds: TArray<string>;
      Buffer: TBytes;
      BlockId: string;
      Query: string;
      Pairs: TArray<string>;
      EncodedBlockId: string;
      ListXml: string;
      ListBody: TStringStream;
      Extra: TArray<TAzureMsHeader>;
    begin
      Path := BlobPath(Bucket, Key);
      AccountPath := '/' + Bucket + '/' + Key;
      BlockIndex := 0;
      SetLength(BlockIds, 0);
      SetLength(Buffer, PartSize);
      while True do
      begin
        PartStream := TMemoryStream.Create;
        try
          BytesRead := Source.Read(Buffer[0], Length(Buffer));
          if BytesRead <= 0 then
            Break;
          PartStream.WriteBuffer(Buffer[0], BytesRead);
          PartStream.Position := 0;
          Inc(BlockIndex);
          BlockId := BlockIdForIndex(BlockIndex);
          EncodedBlockId := TNetEncoding.URL.Encode(BlockId);
          Query := 'comp=block&blockid=' + EncodedBlockId;
          SetLength(Pairs, 2);
          Pairs[0] := 'blockid:' + BlockId;
          Pairs[1] := 'comp:block';
          Resp := SignAndExecute(hmPUT, Path, Query, AccountPath, Pairs,
            PartStream, False, 'application/octet-stream', nil, nil).Await;
          if not Resp.IsSuccess then
            raise EDextStorageException.CreateFmt(
              'Azure Put Block %d failed (%d): %s',
              [BlockIndex, Resp.StatusCode, Resp.ContentString]);
          SetLength(BlockIds, BlockIndex);
          BlockIds[BlockIndex - 1] := BlockId;
        finally
          PartStream.Free;
        end;
        if BytesRead < PartSize then
          Break;
      end;

      if BlockIndex = 0 then
        raise EDextStorageException.Create('Azure block upload has no blocks');

      ListXml := BuildBlockListXml(BlockIds);
      ListBody := TStringStream.Create(ListXml, TEncoding.UTF8);
      try
        Query := 'comp=blocklist';
        SetLength(Pairs, 1);
        Pairs[0] := 'comp:blocklist';
        SetLength(Extra, 0);
        if ContentType <> '' then
        begin
          // Put Block List does not set blob content-type via body; use x-ms-blob-content-type.
          SetLength(Extra, 1);
          Extra[0].Name := 'x-ms-blob-content-type';
          Extra[0].Value := ContentType;
        end;
        Resp := SignAndExecute(hmPUT, Path, Query, AccountPath, Pairs,
          ListBody, False, 'application/xml', nil, Extra).Await;
        if not Resp.IsSuccess then
          raise EDextStorageException.CreateFmt(
            'Azure Put Block List failed (%d): %s',
            [Resp.StatusCode, Resp.ContentString]);
      finally
        ListBody.Free;
      end;
      Result := True;
    end);
end;

function TDextAzureBlobProvider.UploadAsync(const ABucket, AKey: string; Stream: TStream;
  const AContentType: string): TAsyncBuilder<Boolean>;
var
  ContentType: string;
begin
  if Stream = nil then
    raise EDextStorageException.Create('Upload stream is required');
  ContentType := AContentType;
  if ContentType = '' then
    ContentType := 'application/octet-stream';

  if ShouldUseBlockList(Stream) then
    Result := UploadBlockListAsync(ABucket, AKey, Stream, ContentType)
  else
    Result := UploadSingleAsync(ABucket, AKey, Stream, ContentType);
end;

function TDextAzureBlobProvider.DownloadAsync(const ABucket, AKey: string;
  Stream: TStream): TAsyncBuilder<Boolean>;
var
  Path: string;
  AccountPath: string;
begin
  if Stream = nil then
    raise EDextStorageException.Create('Download target stream is required');
  Path := BlobPath(ABucket, AKey);
  AccountPath := '/' + ABucket + '/' + AKey;
  Result := SignAndExecute(hmGET, Path, '', AccountPath, nil, nil, False, '', Stream, nil)
    .ThenBy<Boolean>(
      function(Resp: IRestResponse): Boolean
      begin
        if not Resp.IsSuccess then
          raise EDextStorageException.CreateFmt(
            'Azure Blob download failed (%d): %s', [Resp.StatusCode, Resp.ContentString]);
        Result := True;
      end);
end;

function TDextAzureBlobProvider.DeleteAsync(const ABucket, AKey: string): TAsyncBuilder<Boolean>;
var
  Path: string;
  AccountPath: string;
begin
  Path := BlobPath(ABucket, AKey);
  AccountPath := '/' + ABucket + '/' + AKey;
  Result := SignAndExecute(hmDELETE, Path, '', AccountPath, nil, nil, False, '', nil, nil)
    .ThenBy<Boolean>(
      function(Resp: IRestResponse): Boolean
      begin
        if not (Resp.IsSuccess or (Resp.StatusCode = 202) or (Resp.StatusCode = 404)) then
          raise EDextStorageException.CreateFmt(
            'Azure Blob delete failed (%d): %s', [Resp.StatusCode, Resp.ContentString]);
        Result := True;
      end);
end;

function TDextAzureBlobProvider.ListObjectsAsync(const ABucket: string;
  const APrefix: string): TAsyncBuilder<TArray<TDextStorageObject>>;
var
  Path: string;
  AccountPath: string;
  Query: string;
  Pairs: TArray<string>;
begin
  Path := ListPath(ABucket);
  AccountPath := '/' + ABucket;
  Query := 'restype=container&comp=list';
  if APrefix <> '' then
    Query := Query + '&prefix=' + APrefix;
  SetLength(Pairs, 2);
  Pairs[0] := 'comp:list';
  Pairs[1] := 'restype:container';
  if APrefix <> '' then
  begin
    SetLength(Pairs, 3);
    Pairs[2] := 'prefix:' + APrefix;
  end;

  Result := SignAndExecute(hmGET, Path, Query, AccountPath, Pairs, nil, False, '', nil, nil)
    .ThenBy<TArray<TDextStorageObject>>(
      function(Resp: IRestResponse): TArray<TDextStorageObject>
      begin
        if not Resp.IsSuccess then
          raise EDextStorageException.CreateFmt(
            'Azure Blob list failed (%d): %s', [Resp.StatusCode, Resp.ContentString]);
        Result := ParseListXml(Resp.ContentString);
      end);
end;

function TDextAzureBlobProvider.GetPresignedUrl(const ABucket, AKey: string;
  ExpiryMinutes: Integer): string;
var
  Minutes: Integer;
  Expiry: TDateTime;
  Sas: string;
  Path: string;
begin
  Minutes := ExpiryMinutes;
  if Minutes <= 0 then
    Minutes := 15;
  Expiry := IncMinute(TTimeZone.Local.ToUniversalTime(Now), Minutes);
  Sas := TDextAzureSharedKey.BuildBlobReadSas(
    FConfig.AccountName, FConfig.AccountKey, ABucket, AKey, Expiry, 'r', FConfig.ApiVersion);
  Path := BlobPath(ABucket, AKey);
  Result := Format('%s://%s%s?%s', [Scheme, Host, Path, Sas]);
end;

end.
