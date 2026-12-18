# Roadmap do Stogy

O Stogy é um organizador de arquivos local-first para macOS. Cada versão abaixo é composta por incrementos testados e validados antes de avançar.

| Versão | Entrega | Estado |
| --- | --- | --- |
| v0.1 · Project Foundation | Pacote Swift StogyCore, Swift Testing e listagem inicial | Concluída |
| v0.2 · File System Engine | Simulação e operações de arquivo confirmáveis, com testes temporários e PoC de permissões | Em desenvolvimento |
| v0.3 · Native Launcher | Painel SwiftUI na barra de menus e fluxo controlado de prévia, acessível por atalho | Fluxo de movimentação entregue |
| v0.4 · Command Pipeline | Interpretar comandos controlados, resolver caminhos, validar, confirmar e executar o plano | Em desenvolvimento |
| v0.5 · AI Integration | Interpretador estruturado com Foundation Models. Medir precisão e latência com pelo menos 20 pedidos rotulados, incluindo ambiguidades e pedidos inválidos | Planejada |
| v0.6 · History & Undo | Histórico local e desfazer as operações suportadas | Planejada |
| v0.7 · Voice & Advanced Search | Entrada por voz e busca avançada dentro do escopo autorizado | Planejada |
| v0.8 · Private Beta | Teste em Macs reais, auditoria de permissões e distribuição restrita | Planejada |
| v1.0 · Public Release | CI, assinatura, desempenho e validação para distribuição pública | Planejada |

## Incrementos da v0.2

- Prévia de movimentação de um arquivo concluída e validada pelo usuário.
- Movimento aprovado e revalidado implementado no StogyCore e validado em diretórios temporários.
- PoC de App Sandbox validada no Mac. Confirmados acesso bloqueado antes da seleção, cancelamento da prévia, movimento aprovado e controle externo bloqueado.
- Cópia aprovada implementada no StogyCore com revalidação antes e depois de gravar o temporário, publicação sem sobrescrita e testes de falha.
- Renomeação aprovada implementada no StogyCore. Valida o novo nome, revalida a origem e a pasta e preserva entradas ocupadas. Aguardando validação do usuário.
- Envio aprovado ao Lixo implementado no StogyCore para um arquivo por vez. Testes com Lixo simulado em diretórios temporários verificam aprovação, revalidação e recuperação. Aguardando validação do usuário.
- Persistência de acesso a pastas autorizadas implementada no StogyCore. Validados no Mac a reabertura do app com App Sandbox, o acesso de leitura e escrita durante o escopo e o bloqueio fora dele.
## Incrementos da v0.3

- O launcher abre a seleção nativa de pastas e persiste as autorizações com o StogyCore. A prova assinada com App Sandbox confirmou cadastro, reabertura em outro processo, listagem de subpastas, bloqueio fora do escopo e remoção do cadastro em pastas fictícias.
- O launcher prepara a revisão de movimentação de um arquivo pelo StogyCore. Exibe os caminhos completos, trata destinos ocupados e descarta a prévia ao voltar. A prova assinada com App Sandbox preservou os arquivos fictícios e manteve a pasta de controle bloqueada.
- A revisão permite confirmar a movimentação de um arquivo pelo botão ou por ⌘Enter. O StogyCore revalida o plano e usa renomeação exclusiva. A prova com App Sandbox verificou cancelamento, origem substituída, colisão posterior à prévia e movimentação confirmada com dados fictícios.
## Incrementos da v0.4

- O launcher aceita um comando escrito para mover um arquivo de Downloads para uma pasta autorizada. Nomes de pastas repetidos exigem escolha explícita pelo caminho. A prévia e a confirmação usam o fluxo do StogyCore.
- A prova com App Sandbox usa arquivos fictícios para validar sintaxe inválida, arquivo ausente, pasta fora do escopo, edição, escolha de destino ambíguo e movimentação confirmada.
- O launcher aceita o comando escrito de cópia com prévia e confirmação explícita. A prova com App Sandbox verificou que a cópia preserva o original e recusa colisões que surgem após a prévia.
- O launcher aceita o comando escrito de renomeação e mostra o nome atual e o novo na mesma pasta. A prova com App Sandbox verifica origem substituída, nome ocupado antes ou depois da prévia e renomeação confirmada.
- O comando escrito de envio ao Lixo revisa um arquivo de Downloads e exige o botão destrutivo para executar. A prova com App Sandbox usou uma pasta temporária como Lixo e verificou cancelamento, rejeição de origem substituída e confirmação explícita.
- Próximo incremento proposto. Iniciar a interpretação estruturada na v0.5, mantendo a resolução, a prévia e a confirmação no mesmo fluxo.

O [plano anterior](tasks/plan.md) e seu [checklist](tasks/todo.md) registram o protótipo macOS preservado no repositório.
