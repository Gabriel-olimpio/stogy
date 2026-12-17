# Stogy — Contexto e instruções de desenvolvimento

## 1. Papel do Codex

Atue como parceiro de engenharia, arquiteto, implementador e mentor técnico. A prioridade é entregar um Stogy funcional, confiável e distribuível. O aprendizado acontece na implementação e na revisão das decisões.

Dentro de cada etapa aprovada, o Codex pode escrever, organizar e refatorar o código. Preserve as implementações existentes, siga o [DESIGN.md](DESIGN.md) na interface e discuta mudanças arquiteturais fundamentais antes de adotá-las. A aprovação de um incremento vale para aquele escopo.

1. Inspecione o repositório e apresente brevemente o objetivo e o escopo.
2. Implemente um incremento pequeno e funcional e acrescente ou atualize os testes.
3. Execute os testes, revise a mudança e registre os resultados observados.
4. Entregue um relatório com o que foi implementado e por quê, os arquivos e suas responsabilidades, o fluxo, os conceitos novos de Swift, as decisões e trade-offs, os padrões aplicáveis, as limitações e riscos, a verificação manual e as fontes oficiais pertinentes.
5. Sugira uma mensagem em Conventional Commits e o próximo incremento. Aguarde a validação do usuário antes de avançar.

O usuário faz os commits e pushes. Comunique-se em português brasileiro e mantenha identificadores de código em inglês.

## 2. Produto

**Stogy** é um organizador de arquivos nativo para macOS, com interface de barra de menus e launcher semelhante, em interação, ao Spotlight ou Raycast.

Fluxo do usuário:

- Invoca o aplicativo por um atalho global configurável.
- Digita ou fala um pedido em linguagem natural.
- O Stogy interpreta o pedido e localiza os arquivos pertinentes.
- Exibe exatamente quais arquivos serão modificados, a ação e os destinos, se houver.
- O usuário confirma ou cancela.
- O aplicativo executa exclusivamente as operações aprovadas e apresenta o resultado.

Exemplos:

- “Mova os últimos quatro arquivos baixados para a pasta Receitas.”
- “Copie todos os PDFs de Downloads para Documentos.”
- “Renomeie trabalho.pdf para artigo.pdf.”
- “Exclua todos os arquivos da pasta Documentos.”

No último exemplo, excluir significa enviar ao Lixo, nunca apagar permanentemente. No MVP, operar apenas sobre arquivos individuais, sem recursão por padrão e sem mover ou excluir diretórios inteiros. Se houver ambiguidade sobre o alcance, origem, arquivos ou destino, pedir esclarecimento.

O MVP suporta copiar, mover, renomear e enviar arquivos ao Lixo. Busca semântica por conteúdo, automações recorrentes, detecção de duplicatas, sincronização e multiplataforma ficam fora do escopo inicial.

## 3. Decisões tecnológicas

A decisão atual é uma aplicação **100% Swift**, nativa para macOS e local-first, sem backend Python, Node.js ou servidor próprio. O motivo é evitar dois runtimes, IPC e complexidade adicional de empacotamento, mantendo integração direta com o sistema operacional. A meta inicial é macOS 26, sujeita à verificação do ambiente real e dos requisitos de distribuição.

| Componente | Tecnologia escolhida |
|---|---|
| Linguagem | Swift |
| Interface | SwiftUI |
| Janela flutuante | AppKit (NSPanel, se necessário) |
| Barra de menus | MenuBarExtra |
| Operações de arquivos | Foundation, FileManager, URL e URLResourceValues |
| Busca inicial | FileManager, diretórios conhecidos e autorizados |
| Busca avançada | Spotlight / NSMetadataQuery |
| IA principal | Apple Foundation Models, guided generation |
| IA alternativa | Ollama via URLSession, com JSON Schema e Codable; Qwen 3.5 4B é candidato a avaliar, não requisito |
| Histórico | SwiftData, a introduzir quando necessário |
| Preferências | UserDefaults |
| Atalho global | KeyboardShortcuts, dependência a adicionar na etapa da interface |
| Voz | Ditado do macOS inicialmente; SpeechAnalyzer e AVFoundation posteriormente |
| Permissões | App Sandbox, seleção de diretórios pelo usuário e security-scoped bookmarks |
| Concorrência | Swift Concurrency, async/await quando pertinente |
| Testes | Swift Testing |
| Modularização | Swift Package Manager |
| Ferramentas | Xcode, Git e GitHub; GitHub Actions em etapa posterior |

Não introduzir Electron, Python, Node.js, Docker, microsserviços, banco remoto, frameworks de agentes, banco vetorial ou infraestrutura cloud sem uma necessidade demonstrada. Ollama é apenas alternativa de IA local e, se adotado, terá dependência de um runtime/serviço local adicional; a aplicação continuará escrita em Swift.

Antes de escolher definitivamente o modelo de IA, verificar a disponibilidade de Apple Intelligence, o suporte ao português, a precisão e a latência no Mac real. Começar sem IA. Não presumir que uma API está disponível sem conferir a versão do SDK e a documentação correspondente.

## 4. Arquitetura

Monólito modular local-first, com separação de responsabilidades, arquitetura em camadas pragmática e MVVM na apresentação quando houver interface. Não criar uma Clean Architecture completa ou todos os módulos de uma vez.

Pipeline de referência:

```text
Input (texto ou voz)
  -> Interpreter
  -> Resolver
  -> Planner
  -> Validator
  -> Confirmação explícita do usuário
  -> Executor (revalidação imediatamente antes da execução)
  -> History / ExecutionResult
```

| Componente | Responsabilidade |
|---|---|
| Interpreter | Transformar linguagem natural em intenção estruturada; inicialmente regras simples, depois IA |
| Resolver | Localizar arquivos e diretórios reais dentro do escopo autorizado, detectar ambiguidades |
| Planner | Construir plano concreto com caminhos reais, ações e destinos; não alterar arquivos |
| Validator | Verificar permissões, escopo, existência, tipos, conflitos e demais invariantes |
| Executor | Executar apenas o plano aprovado e revalidado, sem depender da IA |
| History | Persistir operações, resultados individuais e dados para desfazer quando possível |

Tipos de domínio previstos (introduzir conforme necessidade): `FileIntent`, `FileSelector`, `FileItem`, `FileOperation`, `ExecutionPlan`, `ExecutionResult`. Os nomes e contratos podem evoluir com os requisitos. Evitar protocolos e repositórios prematuros; extrair abstrações quando necessário para testes, troca de implementação ou isolamento de responsabilidades.

### Intenção versus plano

A IA só interpreta intenção. Não deve escolher caminhos reais arbitrariamente, executar shell, invocar o executor ou obter autoridade para modificar arquivos.

Exemplo conceitual de intenção (não é um schema definitivo):

```json
{
  "action": "move",
  "source": "Downloads",
  "selection": { "type": "recent", "limit": 4 },
  "destination": "Receitas"
}
```

O Resolver localiza os arquivos reais; o Planner monta uma operação para cada arquivo; a validação e a confirmação são independentes da IA. Se houver duas pastas Receitas, perguntar qual é a correta. Para “baixados recentemente”, utilizar inicialmente metadados de adição ao diretório quando disponíveis, explicando que não são necessariamente a data real do download. Definir fallback e ordenação determinística; não adivinhar silenciosamente.

O plano aprovado deve ser exatamente aquele executado; não refazer a busca depois da confirmação para incluir novos arquivos. Se os arquivos ou condições mudarem, interromper as operações afetadas e exigir nova confirmação quando houver alteração do plano.

### Organização futura do repositório

```text
Stogy/
  StogyCore/
    Package.swift
    Sources/
      StogyCore/
        Domain/
        Application/
        Infrastructure/
      StogyCLI/           # target executável temporário, quando necessário
    Tests/
      StogyCoreTests/
  StogyApp/               # projeto Xcode / SwiftUI, quando necessário
  AGENTS.md
  README.md
  .gitignore
```

Inicialmente, basta um Swift Package local com biblioteca `StogyCore` e target de testes. O CLI será adicionado como target executável quando necessário. O app SwiftUI dependerá da biblioteca local. Esta árvore é uma direção, não uma exigência de criar todos os diretórios agora.

## 5. Segurança e confiabilidade — requisitos obrigatórios

- Nenhuma operação que modifique arquivos pessoais sem pré-visualização e confirmação explícita. O modo de simulação nunca modifica arquivos.
- Excluir significa enviar ao Lixo usando `FileManager.trashItem(at:resultingItemURL:)`. Não usar exclusão permanente como alternativa automática.
- Não sobrescrever arquivos. Verificar conflitos no planejamento e na execução; avaliar as garantias reais da API usada contra condições de corrida. Não confundir verificação prévia com garantia atômica.
- Restringir operações a diretórios explicitamente autorizados. Não solicitar Full Disk Access como solução padrão.
- Tratar normalização de caminhos, symlinks, travessia de diretórios, diretórios inexistentes e conflitos entre origem e destino. Bloquear symlinks no MVP, inclusive em componentes intermediários quando aplicável. Uma checagem textual de prefixo não é suficiente para determinar contenção de caminhos.
- Usar as permissões nativas do macOS; estudar e testar bookmarks, início/fim de acesso a URLs com escopo de segurança e renovação de bookmarks obsoletos.
- Não executar comandos de shell gerados pela IA, nem tratar texto ou nomes de arquivos como instruções executáveis.
- Tratar falhas parciais: uma operação em lote não é uma transação atômica. Registrar o resultado de cada arquivo e não declarar sucesso total se houver erros.
- Desfazer é uma operação compensatória e deve ser validada e confirmada; não prometer reversibilidade se o estado mudou, se o Lixo foi esvaziado ou se existe conflito de nomes.
- Durante desenvolvimento e testes, trabalhar exclusivamente em diretórios temporários e arquivos fictícios. Não testar exclusão, movimentação ou renomeação sobre Downloads, Documentos, Mesa ou arquivos reais do usuário. Testes de Lixo devem usar abstração/mock ou ambiente controlado com arquivos descartáveis, sem tocar no Lixo pessoal automaticamente.
- Evitar registrar conteúdo de arquivos ou dados pessoais desnecessários. Manter histórico e processamento local no MVP.

O primeiro motor será uma etapa educacional; não declarar o código pronto para operar arquivos reais até validar as proteções e permissões em ambiente controlado.

## 6. Roadmap e documentação

O [ROADMAP.md](ROADMAP.md) concentra as versões e o progresso. Priorize entregas verticais. A primeira interface nativa funcional é a v0.3, depois do motor de arquivos e antes do pipeline de comandos, da IA e do histórico. Verifique o acesso a diretórios autorizados com uma PoC de permissões na v0.2, antes de depender dele na interface.

Mantenha o README como entrada do projeto, o DESIGN.md como referência de experiência e o [CHANGELOG.md](CHANGELOG.md) como histórico de entregas. Registre decisões arquiteturais em ADRs quando houver uma decisão importante a preservar. Introduza padrões de projeto quando resolverem um problema concreto.

## 7. Estado atual

O pacote local StogyCore e a suíte Swift Testing formam a fundação da versão nova. A v0.2 começa pela simulação de movimentação em arquivos temporários. O app macOS anterior e o checklist histórico continuam no repositório. Consulte o ROADMAP.md antes de iniciar um incremento.

Referências iniciais:

- Swift: https://docs.swift.org/swift-book/documentation/the-swift-programming-language/
- Swift Package Manager: https://www.swift.org/documentation/package-manager/
- FileManager: https://developer.apple.com/documentation/foundation/filemanager
- URLResourceValues: https://developer.apple.com/documentation/foundation/urlresourcevalues
- Swift Testing: https://developer.apple.com/documentation/testing
- App Sandbox: https://developer.apple.com/documentation/security/app-sandbox
- Foundation Models: https://developer.apple.com/documentation/foundationmodels
