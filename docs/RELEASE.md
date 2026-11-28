# Lancamento oficial

## Como publicar uma atualizacao

1. Defina a nova versao em todos os arquivos de uma vez:

```powershell
powershell -ExecutionPolicy Bypass -File .\Set-Version.ps1 -Version 0.5.23 -Notes "Resumo curto da atualizacao."
```

O script atualiza `VERSION`, `update.json`, `README.md`, `src\WinTool\01-Runtime.ps1` e os metadados do app nativo (`src\native-single\GLWinToolNative.cs`), e regenera o `WinTool.ps1`.

2. Rode os testes. Eles conferem, entre outras coisas, se a versao esta igual em todos os arquivos:

```powershell
powershell -ExecutionPolicy Bypass -File .\Invoke-Tests.ps1 -Build
```

3. Gere o executavel nativo:

```powershell
powershell -ExecutionPolicy Bypass -File .\Build-Exe.ps1
```

4. Compacte `dist\GL-WinTool.exe` em `dist\GL-WinTool-Native.zip` (o zip contem apenas o exe).
5. Suba o commit com a versao e a documentacao.
6. Crie uma release no GitHub com a tag da versao, por exemplo `v0.5.23`, e anexe os dois arquivos:
   - `GL-WinTool.exe`
   - `GL-WinTool-Native.zip`

## Como o app checa atualizacoes

Existem dois modos oficiais de distribuicao:

- comando web via `irm https://www.glabcursos.com.br/win | iex`;
- executavel portatil `GL-WinTool.exe`.

Ao iniciar, o app mostra uma tela de busca de atualizacoes antes da janela principal. Se houver versao nova, o botao **Baixar atualizacao** fica obrigatorio e baixa o pacote oficial da release mais recente. Se nao houver atualizacao, o app informa rapidamente que esta atualizado e abre a janela principal automaticamente.

O `GL-WinTool.exe` tambem pode ser distribuido sozinho. Quando ele e executado em uma pasta sem `assets`, `config`, `VERSION` ou `update.json`, baixa automaticamente o pacote oficial da release mais recente e extrai esses arquivos na mesma pasta do executavel.

O manifesto consultado e:

```text
https://raw.githubusercontent.com/mrmatias-of/GLWinTool/main/update.json
```

Ele e comparado com a versao local. Quando houver atualizacao, o download direto usa:

```text
https://github.com/mrmatias-of/GLWinTool/releases/latest/download/GL-WinTool-Native.zip
https://github.com/mrmatias-of/GLWinTool/releases/latest/download/GL-WinTool.exe
```

Como o manifesto fica na branch `main`, publique a release logo depois de subir o commit da versao: assim o app nunca anuncia uma versao que ainda nao tem arquivos para baixar.

## Regra recomendada

- Builds de teste: use sufixo `-dev`.
- Builds oficiais: use tag sem `-dev`, por exemplo `0.5.23`.
- Nunca substitua release antiga: publique uma nova tag.
