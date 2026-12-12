{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S82 — Native FTS SQL dialect hooks (PG / SQL Server / MySQL).            }
{  Emits dialect SQL only; no live DB required for unit tests.              }
{                                                                           }
{***************************************************************************}
unit Dext.Search.SqlDialect;

{$I Dext.inc}

interface

uses
  System.SysUtils;

type
  TDextFtsDialect = (fdPostgres, fdSqlServer, fdMySql);

  /// <summary>Builds CREATE / QUERY fragments for vendor FTS.</summary>
  TDextFtsSql = class
  public
    class function CreateIndexSql(ADialect: TDextFtsDialect;
      const ATable, AColumn, AIndexName: string): string; static;
    class function MatchSql(ADialect: TDextFtsDialect;
      const ATable, AColumn, AParamName: string): string; static;
  end;

implementation

class function TDextFtsSql.CreateIndexSql(ADialect: TDextFtsDialect;
  const ATable, AColumn, AIndexName: string): string;
begin
  case ADialect of
    fdPostgres:
      Result := Format(
        'CREATE INDEX %s ON %s USING GIN (to_tsvector(''english'', %s));',
        [AIndexName, ATable, AColumn]);
    fdSqlServer:
      Result := Format(
        'CREATE FULLTEXT INDEX ON %s(%s) KEY INDEX %s;',
        [ATable, AColumn, AIndexName]);
    fdMySql:
      Result := Format(
        'CREATE FULLTEXT INDEX %s ON %s(%s);',
        [AIndexName, ATable, AColumn]);
  else
    Result := '';
  end;
end;

class function TDextFtsSql.MatchSql(ADialect: TDextFtsDialect;
  const ATable, AColumn, AParamName: string): string;
begin
  case ADialect of
    fdPostgres:
      Result := Format(
        'SELECT * FROM %s WHERE to_tsvector(''english'', %s) @@ plainto_tsquery(''english'', %s)',
        [ATable, AColumn, AParamName]);
    fdSqlServer:
      Result := Format(
        'SELECT * FROM %s WHERE CONTAINS(%s, %s)',
        [ATable, AColumn, AParamName]);
    fdMySql:
      Result := Format(
        'SELECT * FROM %s WHERE MATCH(%s) AGAINST (%s IN NATURAL LANGUAGE MODE)',
        [ATable, AColumn, AParamName]);
  else
    Result := '';
  end;
end;

end.
