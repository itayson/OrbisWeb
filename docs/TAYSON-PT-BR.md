# TaySon OrbisWeb — desenvolvimento 1.01

Fork de [iHaiDeeZ/OrbisWeb](https://github.com/iHaiDeeZ/OrbisWeb), GPL-2.0-or-later. Esta branch é experimental, não uma release de PKG.

## Alterações
- O instalador aceita streams DEFLATE válidos com saída vazia, preservando os recursos noopcss.css e nooptext.js.
- Validação de CRC32, tamanhos, limites de memória (128 MiB por entrada e 256 MiB no total) e nomes com NUL.
- Interface em português brasileiro por padrão, com seletor em Configurações > Geral > Idioma da interface. As traduções cobrem menu, gerenciador de extensões, navegação e rótulos de configurações; textos restantes usam o inglês original.
- Ecosia e Wikipédia em português como opções de pesquisa.

## Testes
Em Linux, com g++, zlib e OpenSSL de desenvolvimento:
```sh
python3 tests/extensions/test_packages.py
```
O teste host não comprova funcionamento no PS4. O teste de CRX usa um envelope sintético, não verifica assinaturas de loja.

## Compilação PS4
Consultar [BUILDING.md](BUILDING.md) e preparar ps4-kit, WebKit, Mesa e dependências. Somente com a cadeia pronta, executar:
```sh
WISP_VERSION=01.01 bash ~/wisp/app/build.sh
```
Não distribuir PKG com UnRAR habilitado.

## Checklist no console
1. Fazer backup de /data/Wisp antes de instalar um PKG experimental.
2. Testar inicialização em 12.02 com GoldHEN.
3. Instalar CRX e XPI oficiais do AdGuard, sem reempacotamento.
4. Verificar opções, filtros e bloqueio real, não apenas instalação.
5. Alternar idioma e confirmar persistência após reiniciar.
6. Testar downloads, abas, histórico, favoritos e navegação.
7. Verificar logs e regressões de memória.

## Pendências
Tradução integral (arquivos, downloads, player, mensagens), APIs de extensões, privacidade, DNS seguro e build automatizado PS4. Nenhuma compatibilidade com firmware adicional é declarada sem testes.
