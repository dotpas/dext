# 10. Tópicos Avançados

Mergulhos profundos em infraestrutura e padrões avançados.

## Capítulos

1. [Injeção de Dependência](injecao-dependencia.md) - Registro de serviços & lifetimes
2. [Background Services](background-services.md) - Serviços hospedados
3. [Configuração](configuracao.md) - Padrão `IOptions<T>`
4. [API Assíncrona](async-api.md) - `TAsyncTask` e concorrência
5. [Async Parallel For](async-parallel-for.md) - `MaxDegreeOfParallelism` (S94)
6. [Async Retry](async-retry.md) / [Timeout](async-timeout.md) / [WhenAll](async-when-all.md) / [Progress](async-progress.md)
7. [Keyed DI](keyed-di.md) - Chaves string e inteiro (S89)
8. [FastItoa](fast-itoa.md) - Formatação de inteiro zero-alloc + batch SIMD (S29)
9. [Distributed lock](distributed-lock.md) - Doubles RedLock + rate-limit em cluster
10. [Schema do Studio](studio-schema.md) - `dext-schema.yaml` + mapper MVP
11. [Stubs Tier 2](tier2-stubs.md) - Audit, saga, notifier, SBOM, stubs de protocolo
12. [Diagnósticos e Debugging](diagnosticos-debugging.md) - Stack traces com alocação zero e símbolos assíncronos
13. [Serialização e Globalização](serializacao-globalizacao.md) - Lidar com locales e formatos JSON
14. [Pipeline de Resiliência](resiliencia.md) - Jitter/predicado, HardAbort, scheduler de teste
15. [Persistent Background Jobs](background-jobs.md) - Tarefas agendadas e atrasadas fora do processo principal
16. [Filtros Dinâmicos de Query](filtros-dinamicos-query.md) - Ignorar Soft Delete e Multi-Tenancy sob demanda
17. [Otimização com Delphi64RTL (Win64)](performance-delphi64rtl.md) - Usando assembly otimizado e SIMD
18. [Codecs Diretos & Geração Estática](codecs-diretos-geracao-estatica.md) - Gerador CLI e readers/writers por offset

## Exemplos Rápidos

### Injeção de Dependência

```pascal
// Opções de lifetime
Services.AddSingleton<ILogger, TConsoleLogger>;    // Uma instância
Services.AddScoped<IUserService, TUserService>;     // Por requisição
Services.AddTransient<IValidator, TValidator>;       // Nova a cada vez
```

### Background Services

```pascal
type
  TCleanupService = class(TInterfacedObject, IHostedService)
  public
    procedure StartAsync(CancellationToken: ICancellationToken);
    procedure StopAsync(CancellationToken: ICancellationToken);
  end;

Services.AddHostedService<TCleanupService>;
```

### Configuração

```pascal
type
  TDatabaseOptions = class
    ConnectionString: string;
    MaxPoolSize: Integer;
  end;

Services.Configure<TDatabaseOptions>(Config.GetSection('Database'));

// Uso
procedure DoWork(Options: IOptions<TDatabaseOptions>);
begin
  var ConnStr := Options.Value.ConnectionString;
end;
```

### Tasks Assíncronas

```pascal
TAsyncTask.Run(procedure
  begin
    // Trabalho em background
    Sleep(5000);
    Log('Concluído!');
  end);
```

---

[← CLI](../09-cli/README.md) | [Apêndice →](../apendice/sistema-tipos.md)
