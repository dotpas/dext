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
{***************************************************************************}
unit Dext.Threading.Progress;

interface

uses
  System.SysUtils,
  System.Classes;

type
  /// <summary>
  ///   S93: progress sink for long-running async work. Callers report values;
  ///   handlers stay free of UI types.
  /// </summary>
  IDextProgress<T> = interface
    ['{E7A41C20-9B3F-4D6E-8A12-5C0F7D9E1B33}']
    procedure Report(const AValue: T);
  end;

  TDextProgressImpl<T> = class(TInterfacedObject, IDextProgress<T>)
  strict private
    FHandler: TProc<T>;
    FSyncToMainThread: Boolean;
  public
    constructor Create(const AHandler: TProc<T>; ASyncToMainThread: Boolean);
    procedure Report(const AValue: T);
  end;

  /// <summary>
  ///   Factory for <see cref="IDextProgress{T}"/> handlers.
  /// </summary>
  TDextProgress = record
  public
    /// <summary>
    ///   Creates a progress sink. When <paramref name="ASyncToMainThread"/> is True,
    ///   reports are queued to the main thread via <c>TThread.Queue</c>.
    /// </summary>
    class function Create<T>(const AHandler: TProc<T>;
      ASyncToMainThread: Boolean = True): IDextProgress<T>; static;
  end;

implementation

{ TDextProgressImpl<T> }

constructor TDextProgressImpl<T>.Create(const AHandler: TProc<T>;
  ASyncToMainThread: Boolean);
begin
  inherited Create;
  FHandler := AHandler;
  FSyncToMainThread := ASyncToMainThread;
end;

procedure TDextProgressImpl<T>.Report(const AValue: T);
var
  Handler: TProc<T>;
  Value: T;
begin
  Handler := FHandler;
  if not Assigned(Handler) then
    Exit;
  if FSyncToMainThread then
  begin
    Value := AValue;
    TThread.Queue(nil,
      procedure
      begin
        Handler(Value);
      end);
  end
  else
    Handler(AValue);
end;

{ TDextProgress }

class function TDextProgress.Create<T>(const AHandler: TProc<T>;
  ASyncToMainThread: Boolean): IDextProgress<T>;
begin
  Result := TDextProgressImpl<T>.Create(AHandler, ASyncToMainThread);
end;

end.
