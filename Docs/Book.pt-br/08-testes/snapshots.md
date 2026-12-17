# Snapshots

Compare um resultado grande com um arquivo aprovado, em vez de escrever dezenas de asserções.

## Exemplo básico

```pascal
[Test]
procedure Relatorio_Confere_Com_O_Snapshot_Aprovado;
begin
  var Json := Servico.GerarRelatorioJson(123);
  Should(Json).MatchSnapshot('relatorio-123');
end;
```

O `MatchSnapshot` funciona com strings, objetos e interfaces; objetos e interfaces são serializados para JSON antes.

## Onde os snapshots ficam

Os arquivos aprovados ficam numa pasta `Snapshots` ao lado do executável de testes: `{ExeDir}\Snapshots\relatorio-123.json`. Versione-os junto com os testes e garanta que o build coloque a pasta ao lado do `.exe` no CI.

## Primeira execução e divergências

O comportamento segue o Verify (.NET) e o Jest no CI: nada é aprovado em silêncio.

| Situação | Resultado |
| --- | --- |
| O arquivo aprovado não existe | O teste falha. O conteúdo é salvo como `relatorio-123.received.json` para revisão. |
| O conteúdo difere do arquivo aprovado | O teste falha. O conteúdo novo é salvo como `relatorio-123.received.json`. |
| O conteúdo confere | O teste passa, e um `.received.json` antigo é apagado. |

Para aprovar, revise o `.received.json` e renomeie-o para `relatorio-123.json`, ou execute os testes uma vez com a variável de ambiente `SNAPSHOT_UPDATE=1`, que grava todos os snapshots comparados. Depois desligue a variável, para que a próxima execução volte a comparar.

## Comparação de JSON

Quando os dois lados são JSON, a comparação ignora a formatação e a ordem das propriedades. Texto simples precisa ser igual.

---

[← Assertions](assertions.md) | [Próximo: CLI →](../09-cli/README.md)
