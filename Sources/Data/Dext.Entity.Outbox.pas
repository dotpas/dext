{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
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
{  S85 — Transactional outbox entity, enqueue helper, and relay processor.  }
{                                                                           }
{***************************************************************************}
unit Dext.Entity.Outbox;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.TypInfo,
  Dext.Entity.Attributes,
  Dext.Entity.Core,
  Dext.Entity.Context,
  Dext.Collections,
  Dext.Types.UUID,
  Dext.Logging.Telemetry,
  Dext.Logging.Tracing;

const
  /// <summary>Outbox message waiting to be published.</summary>
  OutboxPending = 0;
  /// <summary>Outbox message successfully published.</summary>
  OutboxPublished = 1;
  /// <summary>Outbox message failed after attempts.</summary>
  OutboxFailed = 2;

type
  {$M+}
  /// <summary>
  ///   Row stored in the same transaction as the domain write (transactional outbox).
  /// </summary>
  [Table('dext_outbox')]
  TOutboxMessage = class
  private
    FId: Int64;
    FMessageId: string;
    FEventType: string;
    FPayload: string;
    FStatus: Integer;
    FAttempts: Integer;
    FCreatedAt: TDateTime;
    FProcessedAt: TDateTime;
    FLastError: string;
  public
    /// <summary>Surrogate primary key.</summary>
    [PK, AutoInc]
    property Id: Int64 read FId write FId;
    /// <summary>Stable message id (UUIDv7) for deduplication downstream.</summary>
    [Required, MaxLength(64)]
    property MessageId: string read FMessageId write FMessageId;
    /// <summary>Logical event name (e.g. OrderCreated).</summary>
    [Required, MaxLength(200)]
    property EventType: string read FEventType write FEventType;
    /// <summary>JSON (or opaque) payload.</summary>
    property Payload: string read FPayload write FPayload;
    /// <summary>OutboxPending / OutboxPublished / OutboxFailed.</summary>
    property Status: Integer read FStatus write FStatus;
    /// <summary>Publish attempts so far.</summary>
    property Attempts: Integer read FAttempts write FAttempts;
    /// <summary>When the row was enqueued.</summary>
    [CreatedAt]
    property CreatedAt: TDateTime read FCreatedAt write FCreatedAt;
    /// <summary>When the row was published or failed (0 if pending).</summary>
    property ProcessedAt: TDateTime read FProcessedAt write FProcessedAt;
    /// <summary>Last publisher error message.</summary>
    property LastError: string read FLastError write FLastError;
  end;
  {$M-}

  /// <summary>Publishes an outbox payload to an external bus (or test spy).</summary>
  IOutboxPublisher = interface
    ['{6C2E9A11-8F4B-4D7A-9E01-2B3C4D5E6F70}']
    /// <summary>Delivers one message. Raise to mark the attempt as failed.</summary>
    procedure Publish(const AMessage: TOutboxMessage);
  end;

  /// <summary>
  ///   Default publisher that writes a DiagnosticSource event (local / DEBUG).
  /// </summary>
  TDiagnosticOutboxPublisher = class(TInterfacedObject, IOutboxPublisher)
  public
    procedure Publish(const AMessage: TOutboxMessage);
  end;

  /// <summary>
  ///   Wake signal for outbox relay workers (pulsed after a successful SaveChanges).
  /// </summary>
  TOutboxSignal = class
  private
    class var FEvent: TEvent;
    class constructor Create;
    class destructor Destroy;
  public
    /// <summary>Pulses waiting relays.</summary>
    class procedure Pulse; static;
    /// <summary>Waits up to ATimeoutMs for a pulse (or returns on timeout).</summary>
    class function Wait(ATimeoutMs: Cardinal): Boolean; static;
  end;

  /// <summary>
  ///   SaveChanges interceptor that pulses <see cref="TOutboxSignal"/> after commit.
  /// </summary>
  TOutboxInterceptor = class(TSaveChangesInterceptor)
  public
    procedure SavedChanges(const Context: IDbContext; AffectedRows: Integer); override;
  end;

  /// <summary>Static helpers to enqueue and relay outbox messages.</summary>
  TOutbox = class
  public
    /// <summary>
    ///   Adds a pending outbox row to the context. Call before SaveChanges so it
    ///   participates in the same transaction as the domain write.
    /// </summary>
    class function Enqueue(const Context: IDbContext; const AEventType, APayload: string): TOutboxMessage; static;

    /// <summary>
    ///   Loads pending messages, publishes them, and marks Published/Failed.
    ///   Returns how many were published successfully.
    /// </summary>
    class function ProcessPending(Context: TDbContext; const Publisher: IOutboxPublisher;
      ABatchSize: Integer = 50): Integer; static;
  end;

implementation

uses
  System.JSON;

{ TDiagnosticOutboxPublisher }

procedure TDiagnosticOutboxPublisher.Publish(const AMessage: TOutboxMessage);
var
  Data: TJSONObject;
  Span: TSpan;
begin
  Span := TTracer.BeginSpan('Outbox.Publish', 'OUTBOX');
  try
    Span.SetAttribute('eventType', AMessage.EventType);
    Span.SetAttribute('messageId', AMessage.MessageId);
    Data := TJSONObject.Create;
    Data.AddPair('messageId', AMessage.MessageId);
    Data.AddPair('eventType', AMessage.EventType);
    Data.AddPair('payload', AMessage.Payload);
    TDiagnosticSource.Instance.Write('Outbox.Published', Data, 'OUTBOX');
  finally
    Span.Finish;
  end;
end;

{ TOutboxSignal }

class constructor TOutboxSignal.Create;
begin
  FEvent := TEvent.Create(nil, False, False, '');
end;

class destructor TOutboxSignal.Destroy;
begin
  FreeAndNil(FEvent);
end;

class procedure TOutboxSignal.Pulse;
begin
  if FEvent <> nil then
    FEvent.SetEvent;
end;

class function TOutboxSignal.Wait(ATimeoutMs: Cardinal): Boolean;
begin
  Result := (FEvent <> nil) and (FEvent.WaitFor(ATimeoutMs) = wrSignaled);
end;

{ TOutboxInterceptor }

procedure TOutboxInterceptor.SavedChanges(const Context: IDbContext; AffectedRows: Integer);
begin
  if AffectedRows > 0 then
    TOutboxSignal.Pulse;
end;

{ TOutbox }

class function TOutbox.Enqueue(const Context: IDbContext; const AEventType,
  APayload: string): TOutboxMessage;
begin
  if Context = nil then
    raise EArgumentNilException.Create('Context');
  if AEventType = '' then
    raise EArgumentException.Create('EventType is required');

  Result := TOutboxMessage.Create;
  Result.MessageId := TUUID.NewV7.ToString;
  Result.EventType := AEventType;
  Result.Payload := APayload;
  Result.Status := OutboxPending;
  Result.Attempts := 0;
  Result.CreatedAt := Now;
  Result.ProcessedAt := 0;
  Result.LastError := '';
  Context.DataSet(TypeInfo(TOutboxMessage)).Add(Result);
end;

class function TOutbox.ProcessPending(Context: TDbContext; const Publisher: IOutboxPublisher;
  ABatchSize: Integer): Integer;
var
  All: IList<TOutboxMessage>;
  Msg: TOutboxMessage;
  Current: TOutboxMessage;
  Batch: IList<TOutboxMessage>;
  Limit: Integer;
  Index: Integer;
begin
  Result := 0;
  if (Context = nil) or (Publisher = nil) then
    Exit;

  Limit := ABatchSize;
  if Limit <= 0 then
    Limit := 50;

  All := Context.Entities<TOutboxMessage>.ToList;
  Batch := TCollections.CreateList<TOutboxMessage>;
  for Msg in All do
    if (Msg.Status = OutboxPending) and (Batch.Count < Limit) then
      Batch.Add(Msg);

  for Index := 0 to Batch.Count - 1 do
  begin
    Current := Batch[Index];
    Current.Attempts := Current.Attempts + 1;
    try
      Publisher.Publish(Current);
      Current.Status := OutboxPublished;
      Current.ProcessedAt := Now;
      Current.LastError := '';
      Context.Entities<TOutboxMessage>.Update(Current);
      Inc(Result);
    except
      on E: Exception do
      begin
        Current.LastError := E.Message;
        if Current.Attempts >= 5 then
        begin
          Current.Status := OutboxFailed;
          Current.ProcessedAt := Now;
        end;
        Context.Entities<TOutboxMessage>.Update(Current);
      end;
    end;
  end;

  if Batch.Count > 0 then
    Context.SaveChanges;
end;

end.
