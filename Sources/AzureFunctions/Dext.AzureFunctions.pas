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
{  Facade for Azure Functions custom-handler scaffold.                      }
{                                                                           }
{***************************************************************************}
unit Dext.AzureFunctions;

{$I Dext.inc}

interface

uses
  Dext.AzureFunctions.Handler;

type
  TAzureFunctionInvocation = Dext.AzureFunctions.Handler.TAzureFunctionInvocation;
  TAzureFunctionHandler = Dext.AzureFunctions.Handler.TAzureFunctionHandler;
  TInMemoryAzureFunctionsHost = Dext.AzureFunctions.Handler.TInMemoryAzureFunctionsHost;
  TAzureHttpTriggerAdapter = Dext.AzureFunctions.Handler.TAzureHttpTriggerAdapter;

implementation

end.
