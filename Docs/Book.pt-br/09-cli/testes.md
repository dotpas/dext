# CLI: Testes

O Dext CLI possui um test runner sofisticado integrado.

## Executando Testes

```bash
dext test
```
Isso buscará todos os `[TestFixture]` na sua aplicação e executará as units de teste.

## Cobertura de Código (Code Coverage)

O Dext integra-se com o DelphiCodeCoverage para gerar métricas precisas:

```bash
dext test --coverage
```

### Opções de Relatório

- **HTML**: Relatório visual para humanos.
- **XML**: Para integração com SonarQube ou Azure DevOps.
- **JSON**: Para processamento customizado.

```bash
# Gerar HTML num diretório específico
dext test --coverage --html --output-dir .\relatorios
```

## Escolhendo a Versão do Delphi

O `dext test` compila o projeto de testes com o `msbuild`, depois do `rsvars.bat` de uma instalação do Delphi. O `--delphi` (ou `-d`) escolhe qual:

```bash
dext test --coverage --delphi=37.0
```

A versão vem do `~/.dext/config.yaml` (que o `dext env scan` preenche), depois do registro (`Software\Embarcadero\BDS\<versão>`) e depois da pasta padrão `Studio\<versão>`. Uma versão pedida nunca é trocada por outra: se ela não é encontrada, o comando falha com código 1. Sem `--delphi`, vale a variável de ambiente `BDS` e, depois, a versão instalada mais nova.

## Filtragem de Testes

Execute apenas os testes que você está alterando no momento:

```bash
# Filtra pelo nome da classe ou do método
dext test --filter TUserServiceTests
```

## Quality Gates (Thresholds)

Você pode falhar o build caso a cobertura de código seja menor que o esperado:

```bash
# Falha se a cobertura for menor que 80%
dext test --coverage --threshold 80
```

Abaixo do limiar, e também quando a suíte falha, o processo termina com código de saída 1.

O limiar é configuração do projeto ou do pipeline de CI; sem `--threshold`, não há bloqueio. Com limiar, um relatório de cobertura ausente ou uma medição sem nenhuma linha também falha: a falta de dados aparece como `n/a`, nunca como 100%.

---

[← Scaffolding](scaffolding.md) | [Próximo: Dashboard →](dashboard.md)
