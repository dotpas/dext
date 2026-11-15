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
{  S81 — BSON-style mapping attributes for document POCOs.                  }
{                                                                           }
{***************************************************************************}
unit Dext.Mongo.Attributes;

{$I Dext.inc}

interface

uses
  System.SysUtils;

type
  /// <summary>Marks the document identity field (serialized as <c>_id</c>).</summary>
  BsonIdAttribute = class(TCustomAttribute)
  end;

  /// <summary>Maps a property to a BSON/JSON element name.</summary>
  BsonElementAttribute = class(TCustomAttribute)
  private
    FName: string;
  public
    /// <summary>Creates the attribute with the wire name.</summary>
    constructor Create(const AName: string);
    /// <summary>Element name in the document.</summary>
    property Name: string read FName;
  end;

  /// <summary>Skips the property during document serialization.</summary>
  BsonIgnoreAttribute = class(TCustomAttribute)
  end;

  /// <summary>Convenience aliases matching common C# attribute names.</summary>
  BsonId = BsonIdAttribute;
  BsonElement = BsonElementAttribute;
  BsonIgnore = BsonIgnoreAttribute;

implementation

constructor BsonElementAttribute.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
end;

end.
