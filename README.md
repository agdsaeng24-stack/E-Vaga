# E-VAGA

Sistema web para localizar eletropostos em Manaus: o motorista vê no mapa os carregadores livres e compatíveis com o seu veículo, calcula a rota, avalia o eletroposto e registra problemas; operadores atualizam os eletropostos da sua organização; o gestor público acompanha a rede; o administrador gerencia organizações, perfis e códigos de credenciamento.

- **Site publicado:** https://steady-pasca-b4cc80.netlify.app
- **Perfis:** Visitante (sem conta), Cidadão, Operador, Gestor público e Administrador
- **Tecnologias:** HTML e JavaScript em página única (sem framework), Supabase (banco PostgreSQL, login e tempo real), Google Maps (mapa, endereços e rotas; se a rota do Google falhar, usa o OSRM, gratuito e sem chave), Netlify (publicação)
- **Banco de dados:** `banco_supabase.sql` (tabelas, regras de segurança RLS, gatilhos de notificação e funções)

## Como rodar localmente

1. Abra a pasta no VS Code.
2. Rode no terminal: `npx serve .` (ou use a extensão Live Server).
3. Abra no **Chrome** o endereço mostrado (não abra o arquivo com duplo clique e não use o navegador interno do VS Code).

Para o mapa funcionar fora do Netlify, a chave do Google Maps precisa aceitar `http://localhost:*/*` e `http://127.0.0.1:*/*`.

## Organização do código (alinhada aos diagramas UML)

O código está em `index.html`, dividido em seções numeradas. A seção **10. CASOS DE USO** tem uma subseção por caso de uso, na ordem do diagrama de casos de uso.

- Funções `exibir...` correspondem à **classe de fronteira** (F-) do VCP: desenham a tela.
- As demais funções da seção correspondem à **classe de controle** (C-): validam e chamam o banco. Os nomes são os das mensagens dos diagramas de sequência (SD).
- As operações das **classes de entidade** (E-) são as ações da função `API` (seção 5), por exemplo `API('salvarAvaliacao')` para E-AVALIACAO.

| Caso de uso | Classes (VCP) | Funções no código |
|---|---|---|
| UC01 – LOGIN | Fronteira: F-LOGIN · Controle: C-LOGIN · Entidade: E-USUARIO, E-ORGANIZACAO | `exibirTelaLogin`, `enviarFormularioAcesso`, `campoAcesso`, `erroAcesso`, `okAcesso`, `entrarComUsuario`, `validarCredenciais`, `liberarAcesso`, `sair` |
| UC02 – CADASTRAR USUARIO | Fronteira: F-CADASTRARUSUARIO · Controle: C-CADASTRARUSUARIO · Entidade: E-ORGANIZACAO, E-CODIGOCREDENCIAMENTO, E-USUARIO | `exibirCamposDoTipo`, `cadastrarUsuario`, `concluirConfirmacaoEmail` |
| UC03 – TROCAR SENHA | Fronteira: F-TROCARSENHA · Controle: C-TROCARSENHA | `atualizarSenha` |
| UC04 – BUSCAR ELETROPOSTOS | Fronteira: F-BUSCARELETROPOSTOS · Controle: C-BUSCARELETROPOSTOS · Entidade: E-ELETROPOSTO, E-CARREGADOR, E-AVALIACAO | `exibirResultados`, `consultarEletropostos`, `filtrarEletropostos` |
| UC05 – CONSULTAR INFORMAÇÕES DO ELETROPOSTO | Fronteira: F-CONSULTARINFOELETROPOSTO · Controle: C-CONSULTARINFOELETROPOSTO · Entidade: E-ELETROPOSTO, E-CARREGADOR, E-AVALIACAO, E-VEICULO | `selecionarEletroposto`, `exibirDetalhes`, `exibirInformacoes`, `voltarParaLista` |
| UC06 – CALCULAR ROTA | Fronteira: F-CALCULARROTA · Controle: C-CALCULARROTA · Entidade: E-ELETROPOSTO, E-VEICULO, E-CARREGADOR | `solicitarRota`, `calcularRota`, `exibirRota` |
| UC07 – AVALIAR ELETROPOSTO | Fronteira: F-AVALIARELETROPOSTO · Controle: C-AVALIARELETROPOSTO · Entidade: E-AVALIACAO | `exibirFormularioAvaliacao`, `registrarAvaliacao` |
| UC08 – CADASTRAR ELETROPOSTO e UC17 – EDITAR ELETROPOSTO | Fronteira: F-CADASTRARELETROPOSTO, F-EDITARELETROPOSTO · Controle: C-CADASTRARELETROPOSTO, C-EDITARELETROPOSTO · Entidade: E-ELETROPOSTO, E-CARREGADOR | `exibirFormularioEletroposto`, `carregarDadosEletroposto`, `marcarLocalNoMapa`, `gcomp`, `buscarEnderecoPeloLocal`, `preencherEnderecoPeloLocal`, `preencherEnderecoDoFormulario`, `salvarDadosEletroposto` |
| ABAS DE ELETROPOSTOS DO OPERADOR E DO ADMINISTRADOR (usadas pelos UC08, UC09, UC17 e UC18) | — | `exibirMeusEletropostos`, `exibirTodosEletropostos`, `exibirListaEletropostos`, `exibirCarregadores` |
| UC09 – ATUALIZAR STATUS DO CARREGADOR | Fronteira: F-ATUALIZARSTATUS · Controle: C-ATUALIZARSTATUS · Entidade: E-CARREGADOR, E-ELETROPOSTO | `exibirFormularioStatus`, `atualizarStatus` |
| UC10 – CONSULTAR PAINEL DA REDE | Fronteira: F-CONSULTARPAINELREDE · Controle: C-CONSULTARPAINELREDE · Entidade: E-ORGANIZACAO, E-ELETROPOSTO, E-CARREGADOR, E-AVALIACAO | `consultarDadosRede`, `exibirFiltrosGestor`, `exibirIndicadores` |
| UC11 – CONSULTAR RELATÓRIO | Fronteira: F-CONSULTARRELATORIO · Controle: C-CONSULTARRELATORIO · Entidade: E-ORGANIZACAO, E-ELETROPOSTO, E-CARREGADOR, E-AVALIACAO, E-OCORRENCIA | `exibirRelatorio` |
| UC12 – CADASTRAR VEICULO ELETRICO | Fronteira: F-CADASTRARVEICULO · Controle: C-CADASTRARVEICULO · Entidade: E-VEICULO | `exibirFormularioVeiculo`, `salvarVeiculo` |
| UC13 – REGISTRAR PROBLEMA NO ELETROPOSTO | Fronteira: F-REGISTRARPROBLEMA · Controle: C-REGISTRARPROBLEMA · Entidade: E-OCORRENCIA | `exibirFormularioProblema`, `registrarProblema` |
| UC14 – CONSULTAR NOTIFICACOES DE DISPONIBILIDADE | Fronteira: F-CONSULTARNOTIFICACOES · Controle: C-CONSULTARNOTIFICACOES · Entidade: E-NOTIFICACAO | `exibirNotificacoes`, `marcarComoLida` |
| UC15 – RECUPERAR SENHA | Fronteira: F-RECUPERARSENHA · Controle: C-RECUPERARSENHA | `enviarLinkRecuperacao`, `salvarNovaSenha` |
| UC16 – EDITAR CONTA | Fronteira: F-EDITARCONTA · Controle: C-EDITARCONTA · Entidade: E-USUARIO | `exibirConta`, `salvarPerfil` |
| UC18 – EXCLUIR ELETROPOSTO | Fronteira: F-EXCLUIRELETROPOSTO · Controle: C-EXCLUIRELETROPOSTO · Entidade: E-ELETROPOSTO | `excluirEletroposto` |
| UC19 – CONSULTAR OCORRENCIAS | Fronteira: F-CONSULTAROCORRENCIAS · Controle: C-CONSULTAROCORRENCIAS · Entidade: E-OCORRENCIA, E-ELETROPOSTO, E-AVALIACAO | `exibirOcorrencias` |
| UC20 – RESPONDER OCORRENCIA | Fronteira: F-RESPONDEROCORRENCIA · Controle: C-RESPONDEROCORRENCIA · Entidade: E-OCORRENCIA | `responderOcorrencia` |
| UC21 – EXPORTAR CSV | Fronteira: F-EXPORTARCSV · Controle: C-EXPORTARCSV · Entidade: E-ELETROPOSTO, E-CARREGADOR, E-AVALIACAO | `gerarCsv` |
| UC22 – BLOQUEAR/LIBERAR OPERADORA | Fronteira: F-BLOQUEAROPERADORA · Controle: C-BLOQUEAROPERADORA · Entidade: E-ORGANIZACAO, E-ELETROPOSTO | `exibirOperadoras`, `alterarBloqueio` |
| UC23 – CADASTRAR ORGANIZACAO | Fronteira: F-CADASTRARORGANIZACAO · Controle: C-CADASTRARORGANIZACAO · Entidade: E-ORGANIZACAO | `cadastrarOrganizacao` |
| UC24 – ALTERAR PERFIL DE ACESSO | Fronteira: F-ALTERARPERFILACESSO · Controle: C-ALTERARPERFILACESSO · Entidade: E-USUARIO, E-ORGANIZACAO | `listarUsuarios`, `exibirUsuarios`, `alterarPerfil` |
| UC25 – DEFINIR CODIGO DE CREDENCIAMENTO | Fronteira: F-DEFINIRCODIGO · Controle: C-DEFINIRCODIGO · Entidade: E-CODIGOCREDENCIAMENTO | `exibirCodigos`, `gerarCodigo`, `salvarCodigo` |

Seções de apoio: 1. Configuração · 2. Utilitários · 3. Estado global · 4. Cálculos sobre os eletropostos · 5. Acesso aos dados (`API`) · 6. Atualização do estado e tempo real · 7. Sessão · 8. Mapa · 9. Estrutura da tela (abas) · 11. Inicialização.
