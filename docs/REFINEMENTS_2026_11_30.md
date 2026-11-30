# Correções do advisor, praias, perfil e horários — 30/11/2026

## Diagnóstico confirmado

- No console do projeto `surfly-1a083`, Firebase AI Logic ainda apresentava o fluxo de ativação; a app `com.surfly` estava **não registada** no App Check. O código ocultava qualquer falha sob uma única mensagem. A documentação oficial confirma que `gemini-3.5-flash-lite` continua suportado: mudar o nome do modelo não resolve uma ativação/autorização em falta.
- A pesquisa convertia resultados geográficos em `SurfBeach`, incluindo cidades. Agora os resultados de endereços só servem para localizar a cidade; apenas POIs classificados como praia são selecionáveis.
- Uma praia sem fuso podia herdar `TimeZone.current`, e a sincronização copiava o fuso do evento para a praia. Ambas as origens podiam introduzir Los Angeles numa aula portuguesa. O fuso da previsão deve representar o local previsto, não o sítio onde foi consultada.

## Alterações funcionais

### AI Surf Advisor

Pedido independente da comparação com outras praias; timeout de 30 s e cache de 15 minutos para candidatos iguais. Gemini seleciona apenas um ID de janela. O equipamento é calculado localmente a partir da previsão dessa janela, evitando rejeitar uma seleção válida por uma lista de equipamento gerada de forma diferente. Respostas fora dos candidatos continuam rejeitadas.

Erros distinguem verificação App Check, acesso/configuração, quota, rede e resposta inválida. Logs de diagnóstico registam domínio/código, sem imprimir tokens, credenciais ou o conteúdo pessoal. A alternativa calculada continua identificada como alternativa, nunca como sucesso da IA.

### Surfing Score

A fórmula original e os números calculados permanecem iguais. Faixas de apresentação:

| Score | Nome | Cor |
| --- | --- | --- |
| 75–100 | Beginner | Verde |
| 60–74 | Intermediary | Amarelo, com texto escuro |
| 30–59 | Pro | Vermelho |
| 0–29 | Surf not recommended | Cinza |

Sem variáveis suficientes: traço e “Insufficient data”, nunca um número inventado. A classificação não certifica segurança nem capacidade do utilizador. Os pins do mapa usam as mesmas faixas.

### Pesquisa de praias

Pesquisa por cidade → resolução de localidade → procura de praias nessa área → lista de praias na própria pesquisa. Uma cidade nunca é uma praia selecionável. Resultados fora do raio da área são excluídos, resultados repetidos são removidos e pesquisas anteriores são canceladas ao escrever. Mantêm-se favoritos, recentes, catálogo regional e escolha manual no mapa para locais não indexados.

Apple Maps não oferece uma lista exaustiva nem uma garantia de fronteiras municipais: a interface diz “Beaches near …”. É preciso confirmar Figueira da Foz e outros nomes no simulador/iPhone.

### Perfil, fotografia e tipo de conta

Perfil com cabeçalho, fotografia, identificação e botão “Edit profile”. Nome/fotografia/tipo de conta são editados num ecrã dedicado, com Guardar/Cancelar. As definições e a explicação dos dados têm páginas próprias.

PhotosPicker permite escolher a imagem, substituí-la ou removê-la. A app cria uma miniatura JPEG com lado máximo de 512 px e limite de 180 KB, sem copiar os metadados da fotografia original. A miniatura privada é guardada no documento Firestore do utilizador e usada também nos avatares das outras páginas. Não requer ativar Cloud Storage/Blaze para esta miniatura.

No registo existem cartões “Sou surfista” e “Sou escola”. Campo persistente `users/{FirebaseUID}.accountType`: `surfer` ou `school`. Não concede permissões administrativas. Contas anteriores sem tipo veem um pedido para completar o perfil; não são automaticamente classificadas. Só se confirma o registo após o perfil ser gravado. Uma falha permite repetir a gravação no mesmo UID, sem criar outra conta.

Esquema de `users/{uid}`: `displayName`, `accountType`, `photoJPEG` (bytes/null), `createdAt` quando criado no registo, `updatedAt`. Regras limitam leitura/escrita ao próprio UID e validam os campos/tamanho. Listagem pública e acesso a perfis de outros utilizadores são negados. A isenção de índices da fotografia foi guardada no Firebase e está também na configuração local.

### Horários das aulas

Resolver o fuso pelas coordenadas da praia antes de permitir gravar uma nova aula. A app usa geocodificação Apple e, como alternativa, o fuso explícito da API meteorológica. Se não conseguir verificar, pede repetição; não usa silenciosamente o fuso do telefone.

Aulas antigas e importadas são verificadas ao abrir Schedule. O fuso do evento Calendar deixa de substituir o fuso da praia. Uma mudança de localização externa invalida a verificação. A correção mantém os instantes absolutos já guardados e mostra um aviso para rever a hora local: não é possível deduzir se a intenção original era 19:34 em Lisboa ou 19:34 em Los Angeles. Não são deslocados eventos existentes sem decisão do utilizador.

## Simulador e iPhone

- **Debug (simulador e iPhone de desenvolvimento):** `AppCheckDebugProviderFactory`. Arrancar com `-FIRDebugEnabled` nos argumentos do scheme do Xcode; copiar o token de depuração mostrado na consola para Firebase → App Check → Apps → Surfly → Gerir tokens de depuração. Cada instalação pode ter um token diferente. Não guardar tokens no Git.
- **Release/iPhone físico:** `SurflyAppCheckProviderFactory`, com App Attest quando suportado; fallback DeviceCheck. O ficheiro de entitlements usa App Attest `production`, como exigido pelo Firebase. É necessário selecionar uma equipa Apple elegível em Signing, ativar a capability App Attest e registar o mesmo Team ID no Firebase. Se se usar DeviceCheck, é necessário configurar esse fornecedor no Firebase também.
- Os dois modos são separados em compilação. Não desativar App Check para fazer o simulador funcionar. O ambiente Windows desta tarefa não tem acesso à consola do Xcode da máquina virtual.

## Configuração remota concluída e dependências locais

- Firestore `(default)` criado em **eur3 (Europa)**, edição Standard, plano Spark. Base inicialmente em modo de produção, com acessos dos clientes negados; sem dados fictícios.
- `firestore.rules` publicado após autorização do utilizador: cada conta pode ler/escrever exclusivamente o seu próprio perfil. Publicação confirmada pelo console.
- Firebase AI Logic com Gemini Developer API ativado, após autorização explícita da ativação e aceitação dos termos. Configuração concluída no console, com App Check básico aplicado automaticamente à IA. Sem ativar faturação nem monitoramento opcional. A chave Gemini fica gerida pelo serviço, não é copiada para a app.
- A isenção de índice de `users.photoJPEG` foi guardada: crescente, decrescente e matrizes desativados para esse campo.
- **Simulador:** token real fornecido pelo utilizador registado no Firebase com o nome `Surfly simulador VM - 2026-11-30`; registo confirmado na lista de tokens. O valor não está guardado neste documento nem no código. Falta reiniciar a app no Xcode e confirmar um pedido Gemini de ponta a ponta nessa instalação.
- **iPhone Release futuro:** registar o Apple Team ID/provedor correspondente à assinatura. A seleção dos fornecedores e o entitlement estão preparados no projeto, mas não substituem esse registo.

## Inventário de ficheiros

Alterados: `surfly.xcodeproj/project.pbxproj` (produto Firestore e assinatura); `surfly/surflyApp.swift` (fornecedores App Check); `surfly/Core/Components/SurflyCards.swift` (avatar); `surfly/Models/Forecast.swift` e `SurfLesson.swift` (fuso conhecido/verificação); `surfly/Services/Beaches/BeachDiscoveryService.swift` (pesquisa por cidade); `surfly/Services/Calendar/LessonCalendarService.swift` (fuso geográfico); `surfly/Services/Forecast/OpenMeteoService.swift` e `SurfAdvisorService.swift`; `surfly/ViewModels/AuthViewMode.swift` e `ForecastViewModel.swift`; `surfly/Views/Auth/RegisterView.swift`; `surfly/Views/Forecast/ForecastHomeView.swift` e `LessonScheduleView.swift`; `surfly/Views/Map/BeachSearchView.swift` e `ExploreBeachesView.swift`; `surfly/Views/Profile/ProfileView.swift`; `surfly/Views/Schedule/LessonDetailView.swift` e `MyScheduleView.swift`; `surflyTests/ForecastTests.swift`; `README.md`.

Adicionados: `surfly/Models/AccountProfile.swift`, `SurfingLevel.swift`; `surfly/Services/Beaches/BeachTimeZoneService.swift`; `surfly/Services/Profile/AccountProfileService.swift`; `surfly/surfly.entitlements`; `surflyTests/RefinementsTests.swift`; `firebase.json`; `firestore.rules`; `firestore.indexes.json`; `scripts/verify_place_timezone.py`; este documento.

## Validação

Verificação de sintaxe tree-sitter: 37 ficheiros Swift, sem erros na revisão final. Não equivale a compilação/typecheck iOS. `git diff --check` passou; JSON de configuração e XML dos entitlements válidos. Sete novos testes XCTest cobrem limites das faixas, rejeição de cidade como praia, reparação de fuso sem mover datas, ausência de fallback para o dispositivo, valores dos tipos de conta, preparação da fotografia e distinção de erros AI. O teste existente de IA também cobre a resposta apenas com `windowID`.

O script `scripts/verify_place_timezone.py` passou em 30/11/2026: geocodificação e meteorologia reais devolveram `Europe/Lisbon` para Figueira da Foz. As coordenadas da cidade não são usadas como praia na app. Resultado local em `tmp/timezone-verification.json` (ignorado pelo Git).

As regras compilaram no Rules Playground do Firebase e passaram três simulações de leitura: anónimo negado, proprietário permitido, outra conta negada. Estes testes não criaram documentos. As gravações e validações de campos ainda precisam de teste integrado iOS/Firestore.

Por executar em Xcode/iOS: compilação e XCTest; pesquisa de praias de Figueira; seleção rápida de cidades; escolha/remoção de foto; registo dos dois tipos e leitura após logout/login; erro de rede; aula nova e aula antiga corrigida; Calendar com fuso do dispositivo diferente; pedido Gemini com token válido; instalação física com assinatura elegível.

Referências: [modelos Gemini](https://firebase.google.com/docs/ai-logic/models), [erros de Firebase AI Logic](https://firebase.google.com/docs/ai-logic/error-codes), [App Attest](https://firebase.google.com/docs/app-check/ios/app-attest-provider), [App Check Debug](https://firebase.google.com/docs/app-check/ios/debug-provider), [gravação Firestore](https://firebase.google.com/docs/firestore/manage-data/add-data).
