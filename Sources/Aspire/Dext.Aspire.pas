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
{  Facade for Aspire-style AppHost scaffold.                                }
{                                                                           }
{***************************************************************************}
unit Dext.Aspire;

{$I Dext.inc}

interface

uses
  Dext.Aspire.AppHost,
  Dext.Aspire.Runtime;

type
  TAppHostResourceKind = Dext.Aspire.AppHost.TAppHostResourceKind;
  IAppHostResource = Dext.Aspire.AppHost.IAppHostResource;
  IAppHostProjectResource = Dext.Aspire.AppHost.IAppHostProjectResource;
  IDistributedApplication = Dext.Aspire.AppHost.IDistributedApplication;
  TDistributedApplicationBuilder = Dext.Aspire.AppHost.TDistributedApplicationBuilder;
  TSpawnKind = Dext.Aspire.Runtime.TSpawnKind;
  TSpawnedProcess = Dext.Aspire.Runtime.TSpawnedProcess;
  TAspireDockerSpec = Dext.Aspire.Runtime.TAspireDockerSpec;
  TAspireProcessRuntime = Dext.Aspire.Runtime.TAspireProcessRuntime;

implementation

end.
