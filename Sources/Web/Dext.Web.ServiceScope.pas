{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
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
{  Request service-scope helper (Items key set by UseServiceScope).         }
{                                                                           }
{***************************************************************************}
unit Dext.Web.ServiceScope;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Rtti,
  Dext.DI.Interfaces,
  Dext.Web.Interfaces;

const
  /// <summary>IHttpContext.Items key for the active <see cref="IServiceScope"/>.</summary>
  DextServiceScopeItemKey = 'dext.serviceScope';

type
  /// <summary>Reads the per-request DI scope stashed by <c>UseServiceScope</c>.</summary>
  THttpContextServiceScope = class
  public
    class function TryGet(const AContext: IHttpContext;
      out AScope: IServiceScope): Boolean; static;
    class function GetRequired(const AContext: IHttpContext): IServiceScope; static;
  end;

implementation

class function THttpContextServiceScope.TryGet(const AContext: IHttpContext;
  out AScope: IServiceScope): Boolean;
var
  Value: TValue;
  Obj: TObject;
begin
  AScope := nil;
  Result := False;
  if (AContext = nil) or (AContext.Items = nil) then
    Exit;
  if not AContext.Items.TryGetValue(DextServiceScopeItemKey, Value) then
    Exit;
  if Value.IsEmpty then
    Exit;
  if Value.IsObject then
  begin
    Obj := Value.AsObject;
    Result := Supports(Obj, IServiceScope, AScope);
  end
  else if Value.Kind = tkInterface then
    Result := Supports(IInterface(Value.AsInterface), IServiceScope, AScope);
end;

class function THttpContextServiceScope.GetRequired(
  const AContext: IHttpContext): IServiceScope;
begin
  if not TryGet(AContext, Result) then
    raise Exception.Create(
      'No request service scope. Call UseServiceScope early in the pipeline.');
end;

end.