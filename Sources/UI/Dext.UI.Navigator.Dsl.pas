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
{  S86 — Navigator ↔ widget-tree DSL bridge (route → factory → Mount).      }
{                                                                           }
{***************************************************************************}
unit Dext.UI.Navigator.Dsl;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Collections,
  Dext.Collections.Dict,
  Dext.UI.Widgets,
  Dext.UI.Renderer;

type
  /// <summary>Builds a widget tree for a named route.</summary>
  TUiScreenFactory = reference to function: TUiWidget;

  /// <summary>
  ///   Maps routes to DSL screen factories and mounts them through
  ///   <see cref="IDextUiRenderer"/>. Complements <c>TNavigator</c> for UI DSL screens.
  /// </summary>
  TDextUiNavDsl = class
  private
    FRoutes: IDictionary<string, TUiScreenFactory>;
    FRenderer: IDextUiRenderer;
    FLastRoute: string;
  public
    constructor Create(const ARenderer: IDextUiRenderer);
    procedure Map(const ARoute: string; const AFactory: TUiScreenFactory);
    /// <summary>Mounts the screen for <paramref name="ARoute"/>; owns the built tree until next Navigate.</summary>
    function Navigate(const ARoute: string; AHost: TObject = nil): Boolean;
    function HasRoute(const ARoute: string): Boolean;
    property LastRoute: string read FLastRoute;
    property Renderer: IDextUiRenderer read FRenderer;
  end;

implementation

constructor TDextUiNavDsl.Create(const ARenderer: IDextUiRenderer);
begin
  inherited Create;
  if ARenderer = nil then
    raise EArgumentNilException.Create('ARenderer');
  FRenderer := ARenderer;
  FRoutes := TCollections.CreateDictionary<string, TUiScreenFactory>;
  FLastRoute := '';
end;

procedure TDextUiNavDsl.Map(const ARoute: string; const AFactory: TUiScreenFactory);
begin
  if ARoute = '' then
    raise EArgumentException.Create('ARoute is required');
  if not Assigned(AFactory) then
    raise EArgumentNilException.Create('AFactory');
  FRoutes.AddOrSetValue(ARoute.ToLower, AFactory);
end;

function TDextUiNavDsl.HasRoute(const ARoute: string): Boolean;
begin
  Result := FRoutes.ContainsKey(ARoute.ToLower);
end;

function TDextUiNavDsl.Navigate(const ARoute: string; AHost: TObject): Boolean;
var
  Factory: TUiScreenFactory;
  Root: TUiWidget;
begin
  Result := False;
  if not FRoutes.TryGetValue(ARoute.ToLower, Factory) then
    Exit;
  Root := Factory();
  try
    FRenderer.Mount(AHost, Root);
    FLastRoute := ARoute;
    Result := True;
  finally
    Root.Free;
  end;
end;

end.
