{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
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
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  Front 2 §7 — In-memory cloud provider doubles for local/unit paths.      }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.Memory;

{$I Dext.inc}

interface

uses
  System.Classes,
  System.SysUtils,
  System.Generics.Collections,
  System.SyncObjs,
  Dext.Threading.Async,
  Dext.Cloud.Storage,
  Dext.Cloud.Queue,
  Dext.Cloud.Email,
  Dext.Cloud.DocumentDb;

type
  /// <summary>In-memory <see cref="IDextStorageProvider"/> (no network).</summary>
  TMemoryStorageProvider = class(TInterfacedObject, IDextStorageProvider)
  private
    FLock: TCriticalSection;
    FObjects: TDictionary<string, TBytes>;
    function ObjectKey(const ABucket, AKey: string): string;
  public
    constructor Create;
    destructor Destroy; override;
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

  /// <summary>In-memory <see cref="IDextQueueProvider"/>.</summary>
  TMemoryQueueProvider = class(TInterfacedObject, IDextQueueProvider)
  private
    FLock: TCriticalSection;
    FQueues: TObjectDictionary<string, TList<TDextQueueMessage>>;
    function QueueOf(const AQueueUrl: string): TList<TDextQueueMessage>;
  public
    constructor Create;
    destructor Destroy; override;
    function SendAsync(const AQueueUrl, ABody: string): TAsyncBuilder<string>;
    function ReceiveAsync(const AQueueUrl: string; AMaxMessages: Integer = 1;
      AWaitSeconds: Integer = 0): TAsyncBuilder<TArray<TDextQueueMessage>>;
    function DeleteAsync(const AQueueUrl, AReceiptHandle: string): TAsyncBuilder<Boolean>;
  end;

  /// <summary>In-memory <see cref="IDextEmailProvider"/>.</summary>
  TMemoryEmailProvider = class(TInterfacedObject, IDextEmailProvider)
  private
    FLock: TCriticalSection;
    FSent: TList<TDextEmailMessage>;
    FNextId: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    function SendAsync(const AMessage: TDextEmailMessage)
      : TAsyncBuilder<TDextEmailSendResult>;
    function GetSentCount: Integer;
  end;

  /// <summary>In-memory <see cref="IDextDocumentDbProvider"/>.</summary>
  TMemoryDocumentDbProvider = class(TInterfacedObject, IDextDocumentDbProvider)
  private
    FLock: TCriticalSection;
    FItems: TDictionary<string, TDextDocumentDbItem>;
    function ItemKey(const ADatabase, AContainer, AId, APartitionKey: string): string;
  public
    constructor Create;
    destructor Destroy; override;
    function UpsertAsync(const ADatabase, AContainer: string;
      const AItem: TDextDocumentDbItem): TAsyncBuilder<TDextDocumentDbItem>;
    function GetAsync(const ADatabase, AContainer, AId, APartitionKey: string)
      : TAsyncBuilder<TDextDocumentDbItem>;
    function DeleteAsync(const ADatabase, AContainer, AId, APartitionKey: string)
      : TAsyncBuilder<Boolean>;
  end;

implementation

{ TMemoryStorageProvider }

constructor TMemoryStorageProvider.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FObjects := TDictionary<string, TBytes>.Create;
end;

destructor TMemoryStorageProvider.Destroy;
begin
  FObjects.Free;
  FLock.Free;
  inherited;
end;

function TMemoryStorageProvider.ObjectKey(const ABucket, AKey: string): string;
begin
  Result := ABucket + '/' + AKey;
end;

function TMemoryStorageProvider.UploadAsync(const ABucket, AKey: string;
  Stream: TStream; const AContentType: string): TAsyncBuilder<Boolean>;
var
  Bucket, Key: string;
  Data: TBytes;
  Provider: TMemoryStorageProvider;
begin
  Bucket := ABucket;
  Key := AKey;
  SetLength(Data, Stream.Size - Stream.Position);
  if Length(Data) > 0 then
    Stream.ReadBuffer(Data[0], Length(Data));
  Provider := Self;
  Result := TAsyncTask.Run<Boolean>(
    function: Boolean
    begin
      Provider.FLock.Enter;
      try
        Provider.FObjects.AddOrSetValue(Provider.ObjectKey(Bucket, Key), Data);
        Result := True;
      finally
        Provider.FLock.Leave;
      end;
    end);
end;

function TMemoryStorageProvider.DownloadAsync(const ABucket, AKey: string;
  Stream: TStream): TAsyncBuilder<Boolean>;
var
  Bucket, Key: string;
  Provider: TMemoryStorageProvider;
  OutStream: TStream;
begin
  Bucket := ABucket;
  Key := AKey;
  OutStream := Stream;
  Provider := Self;
  Result := TAsyncTask.Run<Boolean>(
    function: Boolean
    var
      Data: TBytes;
    begin
      Provider.FLock.Enter;
      try
        Result := Provider.FObjects.TryGetValue(Provider.ObjectKey(Bucket, Key), Data);
        if Result and (Length(Data) > 0) then
          OutStream.WriteBuffer(Data[0], Length(Data));
      finally
        Provider.FLock.Leave;
      end;
    end);
end;

function TMemoryStorageProvider.DeleteAsync(const ABucket, AKey: string)
  : TAsyncBuilder<Boolean>;
var
  Bucket, Key: string;
  Provider: TMemoryStorageProvider;
begin
  Bucket := ABucket;
  Key := AKey;
  Provider := Self;
  Result := TAsyncTask.Run<Boolean>(
    function: Boolean
    begin
      Provider.FLock.Enter;
      try
        Result := Provider.FObjects.ContainsKey(Provider.ObjectKey(Bucket, Key));
        if Result then
          Provider.FObjects.Remove(Provider.ObjectKey(Bucket, Key));
      finally
        Provider.FLock.Leave;
      end;
    end);
end;

function TMemoryStorageProvider.ListObjectsAsync(const ABucket: string;
  const APrefix: string): TAsyncBuilder<TArray<TDextStorageObject>>;
var
  Bucket, Prefix: string;
  Provider: TMemoryStorageProvider;
begin
  Bucket := ABucket;
  Prefix := APrefix;
  Provider := Self;
  Result := TAsyncTask.Run<TArray<TDextStorageObject>>(
    function: TArray<TDextStorageObject>
    var
      Pair: TPair<string, TBytes>;
      Root, Rel: string;
      Obj: TDextStorageObject;
      List: TList<TDextStorageObject>;
    begin
      List := TList<TDextStorageObject>.Create;
      try
        Root := Bucket + '/';
        Provider.FLock.Enter;
        try
          for Pair in Provider.FObjects do
          begin
            if not Pair.Key.StartsWith(Root, True) then
              Continue;
            Rel := Pair.Key.Substring(Length(Root));
            if (Prefix <> '') and not Rel.StartsWith(Prefix, True) then
              Continue;
            Obj := Default(TDextStorageObject);
            Obj.Key := Rel;
            Obj.Size := Length(Pair.Value);
            List.Add(Obj);
          end;
        finally
          Provider.FLock.Leave;
        end;
        Result := List.ToArray;
      finally
        List.Free;
      end;
    end);
end;

function TMemoryStorageProvider.GetPresignedUrl(const ABucket, AKey: string;
  ExpiryMinutes: Integer): string;
begin
  Result := Format('memory://%s/%s?exp=%d', [ABucket, AKey, ExpiryMinutes]);
end;

{ TMemoryQueueProvider }

constructor TMemoryQueueProvider.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FQueues := TObjectDictionary<string, TList<TDextQueueMessage>>.Create([doOwnsValues]);
end;

destructor TMemoryQueueProvider.Destroy;
begin
  FQueues.Free;
  FLock.Free;
  inherited;
end;

function TMemoryQueueProvider.QueueOf(const AQueueUrl: string): TList<TDextQueueMessage>;
begin
  if not FQueues.TryGetValue(AQueueUrl, Result) then
  begin
    Result := TList<TDextQueueMessage>.Create;
    FQueues.Add(AQueueUrl, Result);
  end;
end;

function TMemoryQueueProvider.SendAsync(const AQueueUrl, ABody: string)
  : TAsyncBuilder<string>;
var
  QueueUrl, Body: string;
  Provider: TMemoryQueueProvider;
begin
  QueueUrl := AQueueUrl;
  Body := ABody;
  Provider := Self;
  Result := TAsyncTask.Run<string>(
    function: string
    var
      Msg: TDextQueueMessage;
      List: TList<TDextQueueMessage>;
    begin
      Provider.FLock.Enter;
      try
        List := Provider.QueueOf(QueueUrl);
        Msg := Default(TDextQueueMessage);
        Msg.MessageId := TGUID.NewGuid.ToString;
        Msg.ReceiptHandle := Msg.MessageId;
        Msg.Body := Body;
        List.Add(Msg);
        Result := Msg.MessageId;
      finally
        Provider.FLock.Leave;
      end;
    end);
end;

function TMemoryQueueProvider.ReceiveAsync(const AQueueUrl: string;
  AMaxMessages: Integer; AWaitSeconds: Integer)
  : TAsyncBuilder<TArray<TDextQueueMessage>>;
var
  QueueUrl: string;
  MaxMessages: Integer;
  Provider: TMemoryQueueProvider;
begin
  QueueUrl := AQueueUrl;
  MaxMessages := AMaxMessages;
  if MaxMessages <= 0 then
    MaxMessages := 1;
  Provider := Self;
  Result := TAsyncTask.Run<TArray<TDextQueueMessage>>(
    function: TArray<TDextQueueMessage>
    var
      List: TList<TDextQueueMessage>;
      Count, i: Integer;
    begin
      Provider.FLock.Enter;
      try
        List := Provider.QueueOf(QueueUrl);
        Count := List.Count;
        if Count > MaxMessages then
          Count := MaxMessages;
        SetLength(Result, Count);
        for i := 0 to Count - 1 do
          Result[i] := List[i];
      finally
        Provider.FLock.Leave;
      end;
    end);
end;

function TMemoryQueueProvider.DeleteAsync(const AQueueUrl, AReceiptHandle: string)
  : TAsyncBuilder<Boolean>;
var
  QueueUrl, Receipt: string;
  Provider: TMemoryQueueProvider;
begin
  QueueUrl := AQueueUrl;
  Receipt := AReceiptHandle;
  Provider := Self;
  Result := TAsyncTask.Run<Boolean>(
    function: Boolean
    var
      List: TList<TDextQueueMessage>;
      i: Integer;
    begin
      Result := False;
      Provider.FLock.Enter;
      try
        List := Provider.QueueOf(QueueUrl);
        for i := 0 to List.Count - 1 do
          if SameText(List[i].ReceiptHandle, Receipt) then
          begin
            List.Delete(i);
            Exit(True);
          end;
      finally
        Provider.FLock.Leave;
      end;
    end);
end;

{ TMemoryEmailProvider }

constructor TMemoryEmailProvider.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FSent := TList<TDextEmailMessage>.Create;
  FNextId := 1;
end;

destructor TMemoryEmailProvider.Destroy;
begin
  FSent.Free;
  FLock.Free;
  inherited;
end;

function TMemoryEmailProvider.GetSentCount: Integer;
begin
  FLock.Enter;
  try
    Result := FSent.Count;
  finally
    FLock.Leave;
  end;
end;

function TMemoryEmailProvider.SendAsync(const AMessage: TDextEmailMessage)
  : TAsyncBuilder<TDextEmailSendResult>;
var
  Msg: TDextEmailMessage;
  Provider: TMemoryEmailProvider;
begin
  Msg := AMessage;
  Provider := Self;
  Result := TAsyncTask.Run<TDextEmailSendResult>(
    function: TDextEmailSendResult
    begin
      Provider.FLock.Enter;
      try
        Provider.FSent.Add(Msg);
        Result.MessageId := 'mem-' + IntToStr(Provider.FNextId);
        Inc(Provider.FNextId);
      finally
        Provider.FLock.Leave;
      end;
    end);
end;

{ TMemoryDocumentDbProvider }

constructor TMemoryDocumentDbProvider.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FItems := TDictionary<string, TDextDocumentDbItem>.Create;
end;

destructor TMemoryDocumentDbProvider.Destroy;
begin
  FItems.Free;
  FLock.Free;
  inherited;
end;

function TMemoryDocumentDbProvider.ItemKey(const ADatabase, AContainer, AId,
  APartitionKey: string): string;
begin
  Result := ADatabase + '/' + AContainer + '/' + APartitionKey + '/' + AId;
end;

function TMemoryDocumentDbProvider.UpsertAsync(const ADatabase, AContainer: string;
  const AItem: TDextDocumentDbItem): TAsyncBuilder<TDextDocumentDbItem>;
var
  Database, Container: string;
  Item: TDextDocumentDbItem;
  Provider: TMemoryDocumentDbProvider;
begin
  Database := ADatabase;
  Container := AContainer;
  Item := AItem;
  Provider := Self;
  Result := TAsyncTask.Run<TDextDocumentDbItem>(
    function: TDextDocumentDbItem
    begin
      Provider.FLock.Enter;
      try
        Provider.FItems.AddOrSetValue(
          Provider.ItemKey(Database, Container, Item.Id, Item.PartitionKey), Item);
        Result := Item;
      finally
        Provider.FLock.Leave;
      end;
    end);
end;

function TMemoryDocumentDbProvider.GetAsync(const ADatabase, AContainer, AId,
  APartitionKey: string): TAsyncBuilder<TDextDocumentDbItem>;
var
  Database, Container, Id, PartitionKey: string;
  Provider: TMemoryDocumentDbProvider;
begin
  Database := ADatabase;
  Container := AContainer;
  Id := AId;
  PartitionKey := APartitionKey;
  Provider := Self;
  Result := TAsyncTask.Run<TDextDocumentDbItem>(
    function: TDextDocumentDbItem
    begin
      Provider.FLock.Enter;
      try
        if not Provider.FItems.TryGetValue(
          Provider.ItemKey(Database, Container, Id, PartitionKey), Result) then
          raise EDextDocumentDbException.CreateFmt('Document not found: %s', [Id]);
      finally
        Provider.FLock.Leave;
      end;
    end);
end;

function TMemoryDocumentDbProvider.DeleteAsync(const ADatabase, AContainer, AId,
  APartitionKey: string): TAsyncBuilder<Boolean>;
var
  Database, Container, Id, PartitionKey: string;
  Provider: TMemoryDocumentDbProvider;
begin
  Database := ADatabase;
  Container := AContainer;
  Id := AId;
  PartitionKey := APartitionKey;
  Provider := Self;
  Result := TAsyncTask.Run<Boolean>(
    function: Boolean
    var
      Key: string;
    begin
      Provider.FLock.Enter;
      try
        Key := Provider.ItemKey(Database, Container, Id, PartitionKey);
        Result := Provider.FItems.ContainsKey(Key);
        if Result then
          Provider.FItems.Remove(Key);
      finally
        Provider.FLock.Leave;
      end;
    end);
end;

end.
