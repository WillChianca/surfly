# Surfly

<img src="surfly/Assets.xcassets/AppIcon.appiconset/SurflyAppIcon.png" alt="Ícone do Surfly" width="96">

**Descobrir praias, compreender o mar e acompanhar a evolução no surf.**

O Surfly é uma aplicação nativa para iOS, desenvolvida em SwiftUI, que reúne previsões de surf, pesquisa de praias, planeamento de aulas, análise de movimentos em vídeo e acompanhamento do progresso pessoal.

Destina-se a surfistas principiantes e experientes. A interface da aplicação está em inglês. Este documento explica o funcionamento e a configuração do projeto em português.

> As previsões e pontuações são ferramentas experimentais de apoio ao planeamento e à aprendizagem. Não certificam a segurança de uma praia nem substituem a avaliação local, a sinalização, os nadadores-salvadores ou um instrutor.

## Índice

- [Funcionalidades](#funcionalidades)
- [Como utilizar](#como-utilizar)
- [Pontuações e inteligência artificial](#pontuações-e-inteligência-artificial)
- [Dados e permissões](#dados-e-permissões)
- [Tecnologias e estrutura](#tecnologias-e-estrutura)
- [Instalação e configuração](#instalação-e-configuração)
- [Testes](#testes)
- [Resolução de problemas](#resolução-de-problemas)
- [Limitações atuais](#limitações-atuais)

## Funcionalidades

| Área | O que permite fazer | Acesso |
|---|---|---|
| Forecast | Consultar condições, Surfing Score, horários sugeridos e equipamento | Público |
| Map | Procurar praias, explorar o mapa, guardar favoritos e selecionar pontos costeiros | Público |
| Coach | Gravar ou importar um vídeo, analisar o pop-up e receber feedback | Requer conta |
| Analytics | Consultar sessões, tempo na água, análises do Coach e evolução | Requer conta |
| Schedule | Planear aulas, preparar equipamento e ligar ao Calendário | Requer conta |
| Perfil e definições | Editar perfil, escolher postura, configurar unidades e consultar permissões | Algumas opções requerem conta |

O agendamento consiste no registo e organização de aulas pelo utilizador. Não existe um sistema de reservas ou pagamentos a escolas.

## Como utilizar

### Encontrar uma praia

Ao abrir o Surfly, a aplicação pode procurar praias próximas, caso essa opção esteja ativa e a localização seja autorizada. Também é possível pesquisar uma praia por nome, cidade e país.

No separador **Map**, o utilizador explora o Apple Maps e pode selecionar um marcador, procurar praias na área visível com **Search this area**, ou escolher um ponto costeiro com **Use centre** e atribuir-lhe um nome.

Um ponto manual não passa a ser uma praia verificada. A previsão continua dependente da cobertura marinha disponível para essas coordenadas.

A praia selecionada é partilhada com a Forecast. Favoritos, locais recentes e última seleção ficam guardados no dispositivo. As distâncias são em linha reta, sem estimativa de percurso ou tempo de viagem.

### Consultar a previsão e o Advisor

Em **Forecast**, o utilizador escolhe um dia e consulta a altura das ondas, o vento, a temperatura superficial da água e o **Surfing Score**.

Os dados vêm das APIs Marine e Weather do Open-Meteo. As amostras são combinadas pelos seus instantes temporais. Os dias e horários respeitam o fuso da praia devolvido pelo serviço.

O **AI Surf Advisor** pode escolher uma janela de duas horas entre as opções previamente calculadas pela aplicação. Apresenta também sugestões de equipamento.

Se a IA estiver desligada ou falhar, mantém-se a sugestão calculada localmente, quando existir uma opção válida. Caso contrário, a interface informa que não foi encontrada uma janela adequada.

### Criar uma conta

A autenticação utiliza email e palavra-passe através do Firebase Authentication. No registo, o utilizador indica o nome e escolhe **Surfer** ou **Surf school**.

Os surfistas escolhem também a postura na prancha.

| Postura | Significado |
|---|---|
| Regular | Pé esquerdo à frente |
| Goofy | Pé direito à frente |

O perfil permite atualizar nome, fotografia, tipo de conta e postura. O tipo de conta é descritivo e não atribui permissões administrativas.

### Analisar um vídeo no Coach

O **AI Pose Coach** ajuda a observar o pop-up, a passagem da posição deitada para a posição de surf.

1. Consultar a animação e as instruções de filmagem.
2. Confirmar a postura Regular ou Goofy.
3. Gravar um vídeo ou selecionar um da biblioteca, com duração máxima de um minuto.
4. Aguardar a importação e preparação do vídeo, indicadas no ecrã.
5. Escolher o início e a duração do excerto, até dez segundos.
6. Rever os pontos corporais sobrepostos ao vídeo e iniciar a análise.
7. Consultar a pontuação estimada, o melhor momento avaliado, o feedback e as avaliações individuais.

Para melhores resultados, a câmara deve permanecer estável, com boa iluminação e vista lateral do corpo inteiro.

O MediaPipe identifica pontos corporais no dispositivo. A pontuação é calculada localmente. Para o feedback escrito, uma amostra de pontos corporais e a postura são enviadas ao Gemini através do Firebase AI Logic. O ficheiro de vídeo não é enviado para gerar esse feedback.

É possível reproduzir os resultados com a sobreposição dos pontos corporais. As avaliações distinguem levantamento do tronco, flexão dos joelhos, equilíbrio e posição dos braços.

Uma análise concluída com pontuação é guardada no histórico da conta. Quando os dados não permitem uma pontuação fiável, a interface explica a limitação e o fluxo normal não adiciona esse excerto ao histórico.

### Acompanhar a evolução

O separador **Analytics** reúne dois tipos de progresso.

| Sessões realizadas | Análises do Coach |
|---|---|
| Total de aulas concluídas | Última pontuação estimada |
| Tempo real na água | Melhor pontuação do método considerado |
| Sequência semanal de sessões | Número de análises guardadas |
| Gráfico das últimas oito semanas | Gráfico de resultados comparáveis |
| Histórico e praia mais frequentada | Histórico com pontuação, feedback e avaliações |

Resultados calculados por versões diferentes do método mantêm os valores originais. A aplicação limita a comparação no gráfico a resultados compatíveis.

Uma análise de vídeo não aumenta o número de aulas, o tempo na água ou a sequência de sessões. Estes indicadores dependem de sessões confirmadas pelo utilizador.

### Planear e concluir uma aula

Uma aula pode ser criada na Forecast ou no Schedule. O formulário inclui praia, data, início e fim, instrutor ou escola, notas, equipamento, exportação para o Calendário e lembrete.

A aula fica guardada em **My Schedule**, mesmo quando o Calendário está indisponível. O separador apresenta aulas do dia, próximas aulas e sessões por registar.

O detalhe permite consultar a previsão guardada, marcar equipamento como preparado, abrir direções no Apple Maps e gerir a ligação ao Apple Calendar.

Com as permissões adequadas, é possível adicionar, atualizar, editar, cancelar e importar eventos. A importação é explícita e filtra eventos com “surf” no título e localização geográfica.

Depois da sessão, o utilizador escolhe **Log completed session** e indica o início real e os minutos na água. Uma aula passada não é automaticamente considerada concluída. É possível corrigir ou desfazer o registo.

## Pontuações e inteligência artificial

### Surfing Score

O Surfing Score é calculado em `ForecastEngine.swift`, numa escala de 0 a 100, segundo uma regra experimental de adequação das condições a uma aula de iniciação.

| Componente | Peso |
|---|---|
| Altura das ondas | 60% |
| Velocidade do vento | 25% |
| Período das ondas | 15% |

Existem ajustes adicionais. Ondas grandes, vento forte, rajadas ou ondulação mais energética podem limitar o resultado a 25. Quando a orientação da costa é conhecida, pode existir uma penalização para vento onshore. Dados obrigatórios em falta impedem o cálculo.

| Intervalo | Designação na interface |
|---|---|
| 75–100 | Beginner |
| 60–74 | Intermediate |
| 30–59 | Pro |
| 0–29 | Surf not recommended |

Estas designações descrevem condições previstas e não o nível pessoal do utilizador. Uma pontuação elevada não é uma probabilidade de segurança.

As janelas de duas horas exigem três amostras horárias consecutivas, diurnas, com pontuação mínima de 60 em todas as amostras e término antes do pôr do sol.

### AI Surf Advisor

O Gemini recebe opções de horário construídas com dados reais e devolve o identificador de uma dessas opções. A aplicação valida a resposta e calcula o equipamento com base na previsão selecionada.

A IA não gera as medições meteorológicas apresentadas nem calcula o Surfing Score. Os serviços de IA usam atualmente o modelo `gemini-3.5-flash-lite`.

O mapa e a Forecast podem apresentar scores diferentes para a mesma praia quando mostram períodos distintos. É necessário comparar também a data e a hora.

### Pontuação do Coach

É independente do Surfing Score. O serviço `PoseScoringService` avalia os movimentos visíveis numa sequência de pontos corporais.

A pontuação do excerto corresponde à média das avaliações utilizáveis. O melhor momento tem pontuação e posição temporal próprias. As avaliações individuais correspondem ao melhor momento avaliado.

O histórico guarda a versão do método, as pontuações e o feedback, sem recalcular retroativamente os resultados antigos. O método é experimental e necessita de validação por treinadores.

## Dados e permissões

### Armazenamento e serviços externos

| Informação | Armazenamento ou destino |
|---|---|
| Conta e autenticação | Firebase Authentication |
| Nome, tipo de conta, postura e fotografia de perfil | Cloud Firestore, associados à conta |
| Aulas, checklists e sessões | SwiftData no dispositivo, associados ao utilizador |
| Histórico de análises | SwiftData no dispositivo, associado ao utilizador |
| Favoritos, locais recentes e preferências | Armazenamento local partilhado no dispositivo |
| Eventos exportados | Calendário através do EventKit |
| Coordenadas da praia para previsão | Open-Meteo |
| Pesquisa de praias | Apple Maps |
| Previsões candidatas e nome da praia para o Advisor | Gemini através do Firebase AI Logic |
| Amostra de pontos corporais e postura para feedback | Gemini através do Firebase AI Logic |

As aulas e análises locais não têm sincronização entre dispositivos implementada. Terminar sessão mantém esses dados para um próximo início de sessão da mesma conta. Em **Your data**, é possível apagar o histórico local do Coach.

Os vídeos utilizam ficheiros temporários e não são guardados no histórico de análises. Notas, nomes e outros conteúdos introduzidos pelo utilizador mantêm o seu idioma original.

### Permissões do sistema

| Permissão | Utilização |
|---|---|
| Localização em utilização | Procurar praias próximas e calcular distâncias |
| Câmara e microfone | Gravar vídeo no Coach |
| Seleção de vídeo ou fotografia | Importar conteúdo com os seletores do sistema |
| Calendário com acesso de escrita | Adicionar aulas |
| Calendário com acesso completo | Ler e gerir eventos ligados ou importar aulas |

É possível pesquisar praias sem autorizar a localização. Os lembretes das aulas sincronizadas são entregues pelo Apple Calendar.

As definições permitem alterar unidades de distância, procura por localização ao arrancar, sugestões de IA do **Surf Advisor** e lembrete predefinido. O interruptor do Advisor não controla o serviço de feedback escrito do Coach.

## Tecnologias e estrutura

| Tecnologia | Responsabilidade |
|---|---|
| Swift e SwiftUI | Interface nativa e apresentação dos estados |
| SwiftData | Persistência de aulas, sessões e análises |
| MapKit e CoreLocation | Mapa, pesquisa e localização |
| Charts | Gráficos de progresso |
| AVFoundation, AVKit e PhotosUI | Vídeo, reprodução e seleção de conteúdo |
| MediaPipeTasksVision | Deteção de pontos corporais |
| Firebase Authentication e Cloud Firestore | Contas e perfis |
| Firebase AI Logic e App Check | Acesso ao Gemini e verificação da aplicação |
| EventKit e EventKitUI | Integração e edição do Calendário |
| Open-Meteo Marine e Weather | Dados de previsão |

```text
surfly/
├── App/                  # Navegação principal e estado partilhado
├── Core/                 # Tema, componentes e definições
├── Models/               # Praias, previsões, aulas e análises
├── ViewModels/           # Autenticação, seleção e estado da previsão
├── Views/                # Forecast, Map, Coach, Analytics, Schedule, Profile e Auth
├── Services/             # APIs, calendário, perfis e análise
├── Assets.xcassets/      # Identidade visual e modelo MediaPipe
└── surflyApp.swift       # Arranque, Firebase e container SwiftData
surflyTests/              # Testes unitários e de persistência
surflyUITests/            # Testes de interface
scripts/                 # Verificações auxiliares de serviços externos
```

O `MainTabView` partilha autenticação, seleção de praia, localização e Calendário. O container SwiftData inclui `SurfLesson` e `PoseAnalysisRecord`. Os serviços de previsão e de vídeo estão separados da apresentação.

## Instalação e configuração

### Requisitos

- Mac com Xcode compatível com os pacotes do projeto. Existe configuração de SDK iOS 26.2 e um scheme atualizado com Xcode 26.3.
- Equipa de assinatura Apple para executar num iPhone.
- Ligação à Internet para resolver pacotes e utilizar serviços externos.
- Projeto Firebase configurado, caso se utilize uma instalação própria.

O target principal declara iOS 17.0 como versão mínima. Os targets de testes utilizam configuração iOS 26.2. Para a suite atual, escolher um destino de testes iOS 26.2 ou superior compatível com o Xcode instalado.

No Windows é possível editar código e documentação. A compilação, o simulador iOS, a assinatura e a validação em dispositivo exigem macOS com Xcode.

### Abrir a aplicação

1. Clonar ou descarregar o repositório e abrir `surfly.xcodeproj`.
2. Aguardar pela resolução dos pacotes. Se necessário, utilizar **File → Packages → Resolve Package Versions**.
3. Selecionar o scheme `surfly` e confirmar equipa e identificador em **Signing & Capabilities**.
4. Verificar a configuração Firebase descrita abaixo.
5. Selecionar um simulador ou iPhone e executar com **Product → Run**.

Firebase e MediaPipe são dependências Swift Package Manager. As versões resolvidas encontram-se em `surfly.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`. Não existe um passo CocoaPods definido no repositório.

### Configurar Firebase

1. Registar uma aplicação iOS com o bundle identifier do target, atualmente `com.maria.surfly`.
2. Para um projeto próprio, colocar o respetivo `GoogleService-Info.plist` em `surfly/` e confirmar a sua inclusão no target.
3. Ativar Email/Password no Firebase Authentication.
4. Criar Cloud Firestore e publicar as regras e índices de `firestore.rules` e `firestore.indexes.json`.
5. Ativar Firebase AI Logic com o backend Gemini Developer API utilizado pelo código e confirmar acesso ao modelo configurado.
6. Configurar Firebase App Check.

Em Debug, o código utiliza o fornecedor de depuração do App Check. Registar o token dessa instalação no Firebase Console para testar os serviços protegidos. Não publicar tokens de depuração ou credenciais de serviço.

Em Release, o código seleciona App Attest em dispositivos compatíveis e DeviceCheck como alternativa. O ficheiro `surfly/surfly.entitlements` inclui o ambiente App Attest `production`. O ficheiro Debug permanece separado. Antes de distribuir, ativar a capability App Attest para o identificador da aplicação no Apple Developer, verificar Signing & Capabilities no Xcode e atualizar o provisioning profile. Confirmar no arquivo assinado que o entitlement está presente. O sucesso em Debug não confirma atestação de produção.

As regras de Firestore limitam o acesso ao perfil ao respetivo utilizador autenticado. A publicação das regras e a aplicação de App Check no servidor devem ser verificadas no projeto Firebase utilizado.

Consultar a [configuração oficial de App Check com App Attest](https://firebase.google.com/docs/app-check/ios/app-attest-provider) e o [fornecedor de depuração](https://firebase.google.com/docs/app-check/ios/debug-provider).

### Eliminação de conta e preparação do backend

A opção **Delete account** está no perfil. Pede a palavra-passe atual e uma confirmação destrutiva. A aplicação volta a autenticar o utilizador antes de iniciar a eliminação.

O fluxo apaga aulas, checklists, sessões e análises desse utilizador neste dispositivo. Mantém favoritos e preferências partilhados, os dados das outras contas e os eventos existentes no Apple Calendar. Depois solicita a eliminação do perfil cloud e da conta Firebase Authentication.

O backend em `functions/` utiliza Cloud Functions, Firebase Admin e App Check. A identidade vem exclusivamente do token autenticado, nunca de um UID enviado no pedido. A função exige autenticação recente, remove o documento de perfil e os seus descendentes e só depois elimina Authentication.

Um pedido aceite fica em fila e é repetido pelo worker a cada cinco minutos em caso de falha. A aplicação guarda localmente a referência para permitir continuar após reiniciar. Durante o processo, impede novos registos pessoais. Um bloqueio temporário em Firestore impede que clientes com tokens antigos recriem o perfil. Esse bloqueio fica elegível para limpeza após duas horas.

O recibo concluído contém apenas o estado, sem UID nem email, e é removido quando a aplicação confirma que terminou a limpeza local. Se a confirmação não chegar, esse recibo mínimo pode permanecer para permitir recuperar o estado mais tarde. O pedido pendente contém o UID necessário para executar a eliminação. A referência aleatória do recibo não deve ser divulgada.

Não existe eliminação remota dos registos locais de outros dispositivos, nem uma garantia de apagamento dos registos operacionais de fornecedores externos.

**A implementação não foi publicada no Firebase. As operações de produção exigem aprovação explícita.** Para preparar e validar localmente, usar Node.js 22.

```sh
cd functions
npm ci
npm test
npm run check
```

Após aprovação para publicação, um responsável pelo projeto deve executar os passos seguintes.

1. Confirmar o projeto Firebase de destino, faturação compatível com Cloud Functions e disponibilidade de Cloud Scheduler.
2. Verificar as permissões da identidade de serviço para gerir utilizadores Authentication e documentos Firestore, sem usar uma conta de serviço no cliente iOS.
3. Rever e publicar `firestore.rules`. As regras continuam a negar eliminação direta de perfis pelo cliente e acrescentam a proibição de acesso a perfis com eliminação em curso.
4. Publicar `requestAccountDeletion`, `accountDeletionStatus`, `acknowledgeAccountDeletion` e `processAccountDeletions`, na região `us-central1`.
5. Confirmar que os três endpoints callable exigem App Check, que o worker está agendado e que não existem regras de acesso público às coleções de pedidos e bloqueios.
6. Testar primeiro num projeto Firebase de teste, incluindo falhas de ligação, pedidos repetidos, duas contas e recuperação após reiniciar a app.

O cliente usa o protocolo HTTPS callable através de URLSession, com ID token no pedido destrutivo e App Check em todos os endpoints. Os endpoints de estado e confirmação não exigem Authentication porque a conta já pode ter sido eliminada. Apenas devolvem o estado associado a um recibo aleatório, ou removem um recibo já concluído; não eliminam contas nem revelam dados pessoais.

Os comandos de publicação a rever, sem execução automática, são os seguintes.

```sh
firebase deploy --only firestore:rules --project ID_DO_PROJETO
firebase deploy --only functions:requestAccountDeletion,functions:accountDeletionStatus,functions:acknowledgeAccountDeletion,functions:processAccountDeletions --project ID_DO_PROJETO
```

Não desativar App Check nem publicar o fornecedor Debug em Release. Confirmar os fornecedores registados e a aplicação de App Check no Firebase Console. Validar o Advisor e o Coach num iPhone com uma compilação Release corretamente assinada.

### Modelo de análise corporal

O ficheiro `surfly/Assets.xcassets/PoseLandmarker.dataset/pose_landmarker_full.task` deve permanecer disponível no catálogo de recursos do target.

Utilizar um iPhone físico para testar gravação, permissões e desempenho. No simulador, é possível testar partes do fluxo com vídeo importado, sujeito à compatibilidade das dependências.

## Testes

Existem testes de previsão, fusos horários, localização, conversão de unidades, sessões, persistência de análises e avaliação de movimentos.

No Xcode, selecionar o scheme `surfly` e utilizar **Product → Test**. No terminal de um Mac, listar destinos e executar a suite com os comandos seguintes.

```sh
xcodebuild -project surfly.xcodeproj -scheme surfly -showdestinations

xcodebuild test \
  -project surfly.xcodeproj \
  -scheme surfly \
  -destination 'platform=iOS Simulator,id=UUID_DO_SIMULADOR'
```

Substituir `UUID_DO_SIMULADOR` por um identificador apresentado pelo primeiro comando.

Alguns testes de persistência utilizam containers em memória. A sua aprovação não prova que os dados sobrevivem a reinícios. Essa verificação exige armazenamento persistente.

Antes de distribuir, verificar no iPhone gravação, importação, cancelamento de análise, histórico após reiniciar, troca de conta, permissões, Calendário, texto ampliado e acesso aos controlos junto da tab bar.

Os comandos são instruções de execução. Este README não constitui evidência de compilação ou testes aprovados.

## Resolução de problemas

| Situação | O que verificar |
|---|---|
| A IA não verifica a aplicação | Projeto Firebase, fornecedor App Check, token Debug ou configuração App Attest |
| Modelo de IA indisponível | Nome do modelo, acesso no projeto, ativação da API e quotas |
| Sem sugestão de horário | Dia, amostras diurnas, pôr do sol e condições mínimas |
| Scores diferentes no mapa e Forecast | Data e hora de cada previsão |
| Sem praias próximas | Localização, ligação e cobertura do Apple Maps. Usar pesquisa manual ou mapa |
| Sem previsão num ponto | Proximidade ao mar e cobertura da grelha marinha |
| Corpo não identificado no Coach | Vista lateral, iluminação, enquadramento e recurso MediaPipe no target |
| Análise ausente do histórico | Sessão autenticada, pontuação disponível e eventual aviso de gravação |
| Vídeo não aceite | Formato, limite de um minuto e disponibilidade do ficheiro |
| Aula ausente dos totais | Confirmar a sessão e registar o tempo real na água |
| Evento ligado não pode ser editado ou cancelado | Acesso completo ao Calendário e existência do evento original |

## Limitações atuais

- As previsões representam modelos, não observações diretas na praia.
- O Surfing Score não avalia marés, correntes, fundo, lotação, bandeiras ou vigilância.
- A pesquisa depende do Apple Maps. Um ponto manual não certifica condições de surf.
- A análise corporal depende da qualidade e do ângulo do vídeo. Pontuações e feedback não são uma avaliação profissional validada.
- O histórico de aulas e análises é local, sem sincronização entre dispositivos.
- A conta de escola não representa verificação da escola nem gestão multiutilizador.
- A apresentação está definida para o modo claro.
- A eliminação da conta está implementada no cliente e no backend do repositório, mas depende da publicação e validação das funções e regras.
- A distribuição pública exige validação da configuração de Release e dos fluxos reais em dispositivo.

Não existe um ficheiro de licença do projeto na raiz do repositório. Consultar as condições das dependências, dos modelos e dos fornecedores de dados antes de redistribuir o projeto ou os seus recursos.
