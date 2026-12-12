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
{  In-process ring buffer for the Observability Hub (S78).                  }
{                                                                           }
{***************************************************************************}
unit Dext.Logging.Observability.Hub;

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.JSON,
  System.DateUtils,
  Dext.Logging.Telemetry;

type
  /// <summary>
  ///   Configuration for the in-app Observability Hub.
  /// </summary>
  TObservabilityHubOptions = record
    /// <summary>When False, UseDextObservability is a no-op.</summary>
    Enabled: Boolean;
    /// <summary>URL prefix for hub routes. Default: /_dext</summary>
    PathBase: string;
    /// <summary>Maximum buffered events (circular). Default: 2048</summary>
    Capacity: Integer;
    /// <summary>Default options: Enabled in DEBUG builds only.</summary>
    class function Default: TObservabilityHubOptions; static;
  end;

  /// <summary>
  ///   Immutable snapshot of a telemetry event kept in the hub ring buffer.
  /// </summary>
  TBufferedTelemetryEvent = record
    Sequence: Int64;
    Name: string;
    Timestamp: TDateTime;
    Category: string;
    DurationMs: Int64;
    Status: string;
    ErrorMessage: string;
    TraceId: string;
    SpanId: string;
    ParentId: string;
    DataJson: string;
  end;

  /// <summary>
  ///   Thread-safe ring of recent telemetry events for the Observability Hub UI.
  /// </summary>
  IObservabilityHubBuffer = interface
    ['{A7C3E901-4B2D-4F6A-9E11-88D0C2F4B3A1}']
    /// <summary>Removes all buffered events and resets the sequence cursor.</summary>
    procedure Clear;
    /// <summary>Number of events currently retained (at most Capacity).</summary>
    function Count: Integer;
    /// <summary>Highest sequence number written so far (0 if empty).</summary>
    function LastSequence: Int64;
    /// <summary>
    ///   JSON object with events whose Sequence is greater than ASinceSequence.
    ///   Shape: {"lastSequence":N,"events":[...]}
    /// </summary>
    function ToJson(ASinceSequence: Int64): string;
  end;

  /// <summary>
  ///   ITelemetryObserver that copies events into a fixed-capacity circular buffer.
  /// </summary>
  TInProcessTelemetryBuffer = class(TInterfacedObject, ITelemetryObserver, IObservabilityHubBuffer)
  private
    FLock: TCriticalSection;
    FSlots: TArray<TBufferedTelemetryEvent>;
    FCapacity: Integer;
    FCount: Integer;
    FNextIndex: Integer;
    FSequence: Int64;
  public
    /// <summary>Creates a buffer with the given capacity (minimum 16).</summary>
    constructor Create(ACapacity: Integer);
    destructor Destroy; override;

    /// <summary>Copies the event into the ring (string allocs; hub path only).</summary>
    procedure OnEvent(const AEvent: TTelemetryEvent);

    procedure Clear;
    function Count: Integer;
    function LastSequence: Int64;
    function ToJson(ASinceSequence: Int64): string;
  end;

implementation

{ TObservabilityHubOptions }

class function TObservabilityHubOptions.Default: TObservabilityHubOptions;
begin
  Result.PathBase := '/_dext';
  Result.Capacity := 2048;
{$IFDEF DEBUG}
  Result.Enabled := True;
{$ELSE}
  Result.Enabled := False;
{$ENDIF}
end;

{ TInProcessTelemetryBuffer }

constructor TInProcessTelemetryBuffer.Create(ACapacity: Integer);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  if ACapacity < 16 then
    FCapacity := 16
  else
    FCapacity := ACapacity;
  SetLength(FSlots, FCapacity);
  FCount := 0;
  FNextIndex := 0;
  FSequence := 0;
end;

destructor TInProcessTelemetryBuffer.Destroy;
begin
  FLock.Free;
  inherited;
end;

procedure TInProcessTelemetryBuffer.OnEvent(const AEvent: TTelemetryEvent);
var
  Slot: TBufferedTelemetryEvent;
  DataText: string;
begin
  if AEvent.Data <> nil then
    DataText := AEvent.Data.ToJSON
  else
    DataText := '';

  FLock.Enter;
  try
    Inc(FSequence);
    Slot.Sequence := FSequence;
    Slot.Name := AEvent.Name;
    Slot.Timestamp := AEvent.Timestamp;
    Slot.Category := AEvent.Category;
    Slot.DurationMs := AEvent.DurationMs;
    Slot.Status := AEvent.Status;
    Slot.ErrorMessage := AEvent.ErrorMessage;
    Slot.TraceId := AEvent.TraceId;
    Slot.SpanId := AEvent.SpanId;
    Slot.ParentId := AEvent.ParentId;
    Slot.DataJson := DataText;

    FSlots[FNextIndex] := Slot;
    FNextIndex := (FNextIndex + 1) mod FCapacity;
    if FCount < FCapacity then
      Inc(FCount);
  finally
    FLock.Leave;
  end;
end;

procedure TInProcessTelemetryBuffer.Clear;
begin
  FLock.Enter;
  try
    FCount := 0;
    FNextIndex := 0;
    FSequence := 0;
  finally
    FLock.Leave;
  end;
end;

function TInProcessTelemetryBuffer.Count: Integer;
begin
  FLock.Enter;
  try
    Result := FCount;
  finally
    FLock.Leave;
  end;
end;

function TInProcessTelemetryBuffer.LastSequence: Int64;
begin
  FLock.Enter;
  try
    Result := FSequence;
  finally
    FLock.Leave;
  end;
end;

function TInProcessTelemetryBuffer.ToJson(ASinceSequence: Int64): string;
var
  Root: TJSONObject;
  Events: TJSONArray;
  Item: TJSONObject;
  StartIndex: Integer;
  i: Integer;
  Index: Integer;
  Slot: TBufferedTelemetryEvent;
  DataValue: TJSONValue;
begin
  Root := TJSONObject.Create;
  Events := TJSONArray.Create;
  try
    FLock.Enter;
    try
      Root.AddPair('lastSequence', TJSONNumber.Create(FSequence));
      if FCount = 0 then
      begin
        Root.AddPair('events', Events);
        Events := nil;
        Result := Root.ToJSON;
        Exit;
      end;

      StartIndex := (FNextIndex - FCount + FCapacity) mod FCapacity;
      for i := 0 to FCount - 1 do
      begin
        Index := (StartIndex + i) mod FCapacity;
        Slot := FSlots[Index];
        if Slot.Sequence <= ASinceSequence then
          Continue;

        Item := TJSONObject.Create;
        Item.AddPair('sequence', TJSONNumber.Create(Slot.Sequence));
        Item.AddPair('name', Slot.Name);
        Item.AddPair('timestamp', DateToISO8601(Slot.Timestamp, True));
        Item.AddPair('category', Slot.Category);
        Item.AddPair('durationMs', TJSONNumber.Create(Slot.DurationMs));
        Item.AddPair('status', Slot.Status);
        Item.AddPair('error', Slot.ErrorMessage);
        Item.AddPair('traceId', Slot.TraceId);
        Item.AddPair('spanId', Slot.SpanId);
        Item.AddPair('parentId', Slot.ParentId);
        if Slot.DataJson <> '' then
        begin
          DataValue := TJSONObject.ParseJSONValue(Slot.DataJson);
          if DataValue <> nil then
            Item.AddPair('data', DataValue)
          else
            Item.AddPair('data', Slot.DataJson);
        end
        else
          Item.AddPair('data', TJSONNull.Create);
        Events.AddElement(Item);
      end;
    finally
      FLock.Leave;
    end;

    Root.AddPair('events', Events);
    Events := nil;
    Result := Root.ToJSON;
  finally
    Events.Free;
    Root.Free;
  end;
end;

end.
