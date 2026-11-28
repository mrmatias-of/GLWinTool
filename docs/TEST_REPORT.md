# Relatorio de testes seguros

Ultima revisao: 2026-11-28

## Comandos executados

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Invoke-Tests.ps1 -Build
```

A suite Pester (`tests\`) tambem executa internamente:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\WinTool.ps1 -ValidateOnly
powershell -NoProfile -ExecutionPolicy Bypass -File .\WinTool.ps1 -SelfTest
```

## Resultado

- Pester 6.2 em Windows PowerShell 5.1: 90 testes, 90 aprovados.
- Validacao geral: OK.
- Autoteste seguro: OK.
- Catalogo de apps: 232 de 232 em relacao a referencia WinUtil, todos com icone.
- Catalogo AppX: 33 de 33 em relacao a referencia WinUtil.
- Ajustes: 29 seguros implementados de 66 itens da referencia, todos com reversao.

## Cobertura

`tests\Core.Tests.ps1` (unitarios, carregando os modulos de `src\WinTool` isoladamente):

- argumentos do winget para instalar, atualizar e desinstalar, incluindo Microsoft Store;
- escape de argumentos de processo, com ida e volta real ate um processo filho;
- conversao de caminhos de registro para o `reg.exe`;
- presets Minimo (6), Padrao (19) e Avancado dos ajustes, sem nomes orfaos;
- selecao de apps e AppX, incluindo bloqueio de itens nao seguros;
- classificacao de AppX por categoria;
- validacao de catalogo detectando id duplicado, app sem nome, preset quebrado e ajuste incompleto.

`tests\Project.Tests.ps1` (projeto e integracao):

- `WinTool.ps1` sincronizado com os modulos, sem erros de sintaxe, somente ASCII e sem funcoes duplicadas;
- `MainWindow.xaml` valido e carregando no WPF com os controles principais;
- versao igual em `VERSION`, `update.json`, `README.md`, `WinTool.ps1` e no app nativo;
- links de atualizacao apontando para o repositorio GLWinTool;
- JSON valido, ids unicos, icones existentes, ajustes reversiveis e AppX bem formados;
- `-ValidateOnly` e `-SelfTest` do script gerado.

## O que nao foi executado automaticamente

As acoes abaixo alteram o Windows e devem ser testadas manualmente em maquina de laboratorio ou snapshot:

- aplicar/desfazer ajustes de registro;
- remover AppX;
- instalar/desinstalar aplicativos reais;
- reparar rede;
- reparar Windows Update;
- executar DISM/SFC;
- limpar temporarios;
- reiniciar Explorer.

## Comparacao com a referencia

O comportamento principal ja segue o modelo da referencia: selecao por checkbox, presets, confirmacao, progresso, log e execucao por acoes. A diferenca proposital e que o GL WinTool mantem somente ajustes seguros ativos; itens sensiveis precisam de fluxo dedicado com backup, confirmacao e reversao clara.
