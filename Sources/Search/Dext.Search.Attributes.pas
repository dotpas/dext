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
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S82 — Search attributes for entity/document indexing.                    }
{                                                                           }
{***************************************************************************}
unit Dext.Search.Attributes;

{$I Dext.inc}

interface

type
  /// <summary>Marks a class as searchable under a logical collection name.</summary>
  SearchableAttribute = class(TCustomAttribute)
  private
    FCollection: string;
  public
    constructor Create; overload;
    constructor Create(const ACollection: string); overload;
    property Collection: string read FCollection;
  end;

  /// <summary>Marks a property as a full-text field (optional boost).</summary>
  SearchFieldAttribute = class(TCustomAttribute)
  private
    FBoost: Double;
  public
    constructor Create; overload;
    constructor Create(ABoost: Double); overload;
    property Boost: Double read FBoost;
  end;

  Searchable = SearchableAttribute;
  SearchField = SearchFieldAttribute;

implementation

{ SearchableAttribute }

constructor SearchableAttribute.Create;
begin
  Create('');
end;

constructor SearchableAttribute.Create(const ACollection: string);
begin
  inherited Create;
  FCollection := ACollection;
end;

{ SearchFieldAttribute }

constructor SearchFieldAttribute.Create;
begin
  Create(1.0);
end;

constructor SearchFieldAttribute.Create(ABoost: Double);
begin
  inherited Create;
  if ABoost <= 0 then
    FBoost := 1.0
  else
    FBoost := ABoost;
end;

end.
