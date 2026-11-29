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

## Segunda etapa — evidências e limitações (29/11/2026)

- Regressão original: [run 46262456887](https://github.com/itayson/OrbisWeb/actions/runs/46262456887), 9/9.
- Regressão ampliada e catálogo: [run 46263035570](https://github.com/itayson/OrbisWeb/actions/runs/46263035570), 15 casos do extrator e 1 teste do catálogo.
- Preflight PKG: [run 46263098429](https://github.com/itayson/OrbisWeb/actions/runs/46263098429), inventário concluído; job PKG ignorado por ausência de runner preparado.
- Teste host Linux com os arquivos originais fornecidos pelo usuário: package.cpp, blob ffbf16eedc949e9498b34dac9554725b1545e92d (hash Git confirmado), g++ -std=c++20 -O1 -g -Wall -Wextra -fsanitize=undefined -fno-sanitize-recover=all, zlib/OpenSSL do host. Cabeçalho comum mínimo usado para tipos inteiros. Nenhum erro UBSan observado.
  - CRX SHA256 8b6e550e4f7c101bac92ae79812e23c95e04440e95dac9ddba7e12be8c09e6a4: 261 arquivos, 153764035 bytes, ID original preservado.
  - XPI SHA256 937dd8130b119dd8fcaa1bf486452880e63a69b57047ba448d13fa1d75064cee: 250 arquivos, 85825244 bytes.
  - SHA256 individual de todos os 511 arquivos extraídos corresponde ao conteúdo original. Teste do extrator, não do WebKit/PS4.

### Privacidade e localização
A opção Registrar histórico de navegação desativa novas visitas e títulos; não é navegação anônima e não limpa cookies, dados ou histórico anterior. A preferência de idioma dos sites acompanha a interface após reiniciar. Traduções ampliadas no gerenciador de arquivos, downloads e player; ainda há textos dinâmicos, erros e telas em inglês. Verificação visual e compilação dessas unidades ainda pendentes.

### Revisão manual de segurança — escopo limitado
O parser agora verifica varints protobuf, limites e tamanhos do diretório central, CRC, saída DEFLATE, erros de criação e escrita e rejeita entradas criptografadas. Não é uma auditoria integral de WebKit. A extração/CRC não autentica a origem: o instalador upstream não verifica assinaturas CRX/XPI. Instale apenas extensões de fonte confiável. A atualização transacional de extensões, isolamento de arquivos e permissões de APIs ainda exigem revisão. Não foi executado scan Semgrep completo.

### Build PKG
O workflow [tayson-pkg.yml](../.github/workflows/tayson-pkg.yml) faz inventário em ubuntu-latest. O job PKG é condicionado a push na branch de desenvolvimento, variável TAYSON_PS4_RUNNER_READY=true e runner Linux x64 com label orbisweb-ps4, previamente provisionado. Não habilitar a variável até ter um runner dedicado e a toolchain pronta. PRs nunca executam no runner self-hosted. O script scripts/tayson-build-pkg.sh confere dependências, executa a compilação original sem UnRAR, verifica o cabeçalho PKG e produz SHA256. Isso não provisiona as dependências automaticamente; elas ainda precisam ser reproduzidas a partir das fontes e versões upstream, incluindo sysroot OpenOrbis/ps4-kit, ICU, Mesa, WebKit, Dawn e fontes. Nenhum PKG produzido até agora. Não mesclar main nem instalar artefatos não verificados.
