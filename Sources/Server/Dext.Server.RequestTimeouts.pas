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
unit Dext.Server.RequestTimeouts;

interface

uses
  Dext.Server.Engine.Types;

const
  /// <summary>Kestrel RequestHeadersTimeout, in seconds.</summary>
  KestrelHeaderWaitSec = 30;
  /// <summary>Kestrel MinRequestBodyDataRate, in bytes per second.</summary>
  KestrelMinBodyDataRate = 240;
  /// <summary>Kestrel MinRequestBodyDataRate grace period, in seconds.</summary>
  KestrelBodyGraceSec = 5;

type
  /// <summary>Clocks for one in-flight request on a socket engine.</summary>
  TDextRequestClock = record
    /// <summary>GetTickCount64 when the header wait started. 0 means idle.</summary>
    HeaderStartedTick: UInt64;
    /// <summary>GetTickCount64 when the headers finished. 0 means not yet.</summary>
    BodyStartedTick: UInt64;
    /// <summary>Body bytes received since the headers finished.</summary>
    BodyBytes: Int64;
    procedure Reset;
    procedure NoteHeadersStarted(ANowTick: UInt64);
    procedure NoteHeadersDone(ANowTick: UInt64; ABodyBytes: Int64);
    procedure NoteBodyBytes(ABodyBytes: Int64);
  end;

/// <summary>Header wait used by IOCP and Epoll. 0 means the wait is disabled.</summary>
function SocketHeaderWaitSec(const AOptions: TServerEngineOptions): Integer;

/// <summary>Absolute body deadline used by IOCP and Epoll. 0 means none.</summary>
function SocketEntityBodySec(const AOptions: TServerEngineOptions): Integer;

/// <summary>Minimum body rate used by IOCP and Epoll. 0 means the check is disabled.</summary>
function SocketMinBodyDataRate(const AOptions: TServerEngineOptions): Integer;

/// <summary>Grace period before the body rate is measured. Always at least 0.</summary>
function SocketBodyGraceSec(const AOptions: TServerEngineOptions): Integer;

/// <summary>True when the in-flight request has passed a socket timeout.</summary>
function SocketRequestExpired(const AClock: TDextRequestClock;
  const AOptions: TServerEngineOptions; ANowTick: UInt64): Boolean;

implementation

procedure TDextRequestClock.Reset;
begin
  HeaderStartedTick := 0;
  BodyStartedTick := 0;
  BodyBytes := 0;
end;

procedure TDextRequestClock.NoteHeadersStarted(ANowTick: UInt64);
begin
  if HeaderStartedTick = 0 then
    HeaderStartedTick := ANowTick;
end;

procedure TDextRequestClock.NoteHeadersDone(ANowTick: UInt64; ABodyBytes: Int64);
begin
  if HeaderStartedTick = 0 then
    HeaderStartedTick := ANowTick;
  // The body clock starts once. A later partial read must not restart the grace.
  if BodyStartedTick = 0 then
    BodyStartedTick := ANowTick;
  if ABodyBytes < 0 then
    BodyBytes := 0
  else
    BodyBytes := ABodyBytes;
end;

procedure TDextRequestClock.NoteBodyBytes(ABodyBytes: Int64);
begin
  if ABodyBytes > BodyBytes then
    BodyBytes := ABodyBytes;
end;

function SocketHeaderWaitSec(const AOptions: TServerEngineOptions): Integer;
begin
  if AOptions.HeaderWaitTimeoutSec < 0 then
    Result := 0
  else if AOptions.HeaderWaitTimeoutSec = 0 then
    Result := KestrelHeaderWaitSec
  else
    Result := AOptions.HeaderWaitTimeoutSec;
end;

function SocketEntityBodySec(const AOptions: TServerEngineOptions): Integer;
begin
  if AOptions.EntityBodyTimeoutSec > 0 then
    Result := AOptions.EntityBodyTimeoutSec
  else
    Result := 0;
end;

function SocketMinBodyDataRate(const AOptions: TServerEngineOptions): Integer;
begin
  if AOptions.MinRequestBodyDataRate < 0 then
    Result := 0
  else if AOptions.MinRequestBodyDataRate = 0 then
    Result := KestrelMinBodyDataRate
  else
    Result := AOptions.MinRequestBodyDataRate;
end;

function SocketBodyGraceSec(const AOptions: TServerEngineOptions): Integer;
begin
  if AOptions.MinRequestBodyDataRateGraceSec > 0 then
    Result := AOptions.MinRequestBodyDataRateGraceSec
  else
    Result := KestrelBodyGraceSec;
end;

function SocketRequestExpired(const AClock: TDextRequestClock;
  const AOptions: TServerEngineOptions; ANowTick: UInt64): Boolean;
var
  HeaderWait, BodyWait, Rate, Grace: Integer;
  ElapsedMs, MeasuredMs: UInt64;
  Required: Int64;
begin
  Result := False;
  if AClock.HeaderStartedTick = 0 then
    Exit;

  if AClock.BodyStartedTick = 0 then
  begin
    HeaderWait := SocketHeaderWaitSec(AOptions);
    if (HeaderWait > 0) and (ANowTick >= AClock.HeaderStartedTick) and
       ((ANowTick - AClock.HeaderStartedTick) >= UInt64(HeaderWait) * 1000) then
      Exit(True);
    Exit;
  end;

  if ANowTick < AClock.BodyStartedTick then
    Exit;
  ElapsedMs := ANowTick - AClock.BodyStartedTick;

  BodyWait := SocketEntityBodySec(AOptions);
  if (BodyWait > 0) and (ElapsedMs >= UInt64(BodyWait) * 1000) then
    Exit(True);

  Rate := SocketMinBodyDataRate(AOptions);
  Grace := SocketBodyGraceSec(AOptions);
  if Rate <= 0 then
    Exit;
  if ElapsedMs <= UInt64(Grace) * 1000 then
    Exit;
  MeasuredMs := ElapsedMs - UInt64(Grace) * 1000;
  Required := (Int64(Rate) * Int64(MeasuredMs)) div 1000;
  Result := AClock.BodyBytes < Required;
end;

end.
