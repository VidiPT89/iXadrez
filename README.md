# ♚ Xadrez — Joga, Aprende, Domina o Tabuleiro (iOS)

> Uma app de xadrez nativa para iPhone e iPad, construída com Swift e SwiftUI — joga 1 vs 1, desafia um bot com 5 níveis de dificuldade, revê as partidas com o Treinador e treina os teus próprios erros.

A versão iOS nativa de [Xadrez para web](https://github.com/VidiPT89/Xadrez). Xadrez é uma app de jogo de tabuleiro completa construída com **Swift** e **SwiftUI** — sem bibliotecas de xadrez externas, sem dependências de terceiros além do Firebase, usado só no multijogador. O motor de regras, a inteligência artificial e toda a interface são feitos de raiz. Joga uma partida local a dois, desafia o bot num dos cinco níveis de dificuldade, ou aprende a jogar do zero com lições interativas sobre movimentação, regras especiais, aberturas, táticas e finais.

## 📦 What's Inside

- ♟️ Motor de regras completo: todos os movimentos das peças, roque (ambos os lados), en passant, promoção, xeque, xeque-mate, afogamento, regra dos 50 lances, material insuficiente e repetição tripla
- 📜 Histórico de lances em notação algébrica simplificada, com desambiguação automática; durante a partida, tocar num lance mostra essa posição sem mexer no jogo
- 🧑‍🤝‍🧑 Modo 1 vs 1 — dois jogadores alternam no mesmo dispositivo, com relógio opcional (5 min, 10 min ou 15 min + 10 s); sem relógio, dá para voltar atrás e avançar lance a lance
- 🤖 Modo Contra o Bot com 5 níveis de dificuldade (Iniciante a Mestre), com Brancas, Pretas ou cor aleatória, livro de aberturas e pistas em dois passos (primeiro a peça, depois o lance), e relógio opcional para os dois lados
- 🧠 O bot pesquisa numa thread de fundo dedicada — nunca bloqueia a interface, mesmo a pensar em profundidade
- 🧑‍🏫 **Treinador** — no fim de cada partida, o motor revê todos os lances no próprio dispositivo (sem internet), classifica-os (melhor lance, bom, imprecisão, erro, erro grave), explica cada erro em português (peça deixada sem defesa, garfo, mate ou captura falhados) com notação portuguesa (R, D, T, B, C), mostra a verde o lance certo e permite "Repetir este momento" a partir da posição antes do erro. Guarda o histórico das partidas revistas, a precisão média e os padrões de erro que mais se repetem, com uma dica para cada um
- 🎯 **Treinar os teus erros** — cada erro das partidas revistas transforma-se num exercício, que volta ao fim de 1, 3, 7 e 21 dias até o dominares. Inclui 6 armadilhas clássicas para começar
- 📈 Gráfico da evolução da partida e nome da abertura jogada
- 📄 Importar e exportar partidas em PGN, o formato usado pelos sites de xadrez
- 💾 A partida em curso fica guardada, mesmo que a app feche
- ♿ Tabuleiro jogável com VoiceOver, e peças que se jogam com toque ou a arrastar
- 🎓 Modo Tutorial com 5 lições interativas, cada uma com um objetivo a cumprir: movimentação das peças, regras especiais, princípios de abertura, táticas básicas (garfos, cravos, espetos) e finais básicos
- ❓ Ajuda com referência rápida de regras, modos de jogo e controlos
- 🧭 Quatro separadores: Jogar, Treinador, Aprender e Definições
- 🎨 Cinco temas de tabuleiro (Aurora, Clássico, Floresta, Oceano, Grafite), aparência escura, clara ou automática, e opções de coordenadas, lances possíveis, rodar o tabuleiro a cada lance no 1 vs 1, som e vibração
- 🎉 Festejo na vitória e registo de vitórias, empates e derrotas contra o bot
- ▶️ O Treinador reproduz a partida sozinho, lance a lance
- 🇵🇹 🇬🇧 Português Europeu e Inglês, à escolha nas Definições e guardado entre sessões; na primeira vez segue o idioma do dispositivo
- 🔊 Efeitos sonoros sintetizados em tempo real via `AVAudioEngine` para lances, capturas, xeque e fim de jogo
- 🎬 Splash de abertura animado, que desaparece automaticamente
- 🖼️ Ecrã de jogo sem scroll, adaptado a iPhone e iPad, ao alto e ao baixo: o tabuleiro ocupa o ecrã, com destaque de lances legais, última jogada e xeque, e uma seta para o lance sugerido
- 🌐 Modo Multijogador — joga online com um amigo: Jogo Rápido (sem código), sala com código de 6 caracteres ou link de convite, nome de jogador, chat em tempo real, indicador de presença do adversário e desistência (compatível com a versão web)

## 🛠️ Tech Stack

![Swift](https://img.shields.io/badge/Swift-F05138?style=flat&logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-0D96F6?style=flat&logo=swift&logoColor=white)
![iOS](https://img.shields.io/badge/iOS-16%2B-black?style=flat&logo=ios&logoColor=white)
![Xcode](https://img.shields.io/badge/Xcode-147EFB?style=flat&logo=xcode&logoColor=white)

## 🏗️ Project Structure

```
iXadrez/
├── project.yml               # XcodeGen project spec (source of truth for the .xcodeproj)
├── iXadrez.xcodeproj          # Generated Xcode project — open this in Xcode
└── iXadrez/
    ├── iXadrezApp.swift        # App entry point, separadores e navegação entre ecrãs
    ├── ChessEngine.swift        # Motor de regras puro (geração e validação de lances, notação)
    ├── ChessAI.swift           # Pesquisa e avaliação do bot e do Treinador, corre em background
    ├── SearchBoard.swift       # Tabuleiro rápido (make/unmake + Zobrist) usado só na pesquisa
    ├── OpeningBook.swift       # Livro de aberturas e respetivos nomes
    ├── PGN.swift               # Importar e exportar partidas
    ├── SavedGame.swift         # Partida em curso e relógio
    ├── TrainingStore.swift     # Exercícios criados a partir dos erros e repetição espaçada
    ├── TrainingView.swift      # Resolver exercícios
    ├── EvalGraph.swift         # Gráfico da avaliação
    ├── ImportGameView.swift    # Colar um PGN
    ├── GameViewModel.swift         # Estado do jogo, liga o motor à interface
    ├── ChessBoardView.swift         # Renderização do tabuleiro, partilhada entre jogo e tutorial
    ├── GameView.swift                 # Ecrã de jogo: tabuleiro, jogadores, lances, ações, chat, promoção, resultado
    ├── HomeView.swift                  # Separador Jogar e folhas de nova partida (cor, nível, relógio)
    ├── LearnView.swift                 # Separador Aprender: treino, lições e ajuda
    ├── SettingsView.swift              # Separador Definições: tabuleiro, aparência, som, vibração, idioma
    ├── ConfettiView.swift              # Festejo da vitória
    ├── ChessCoach.swift          # Treinador: classifica cada lance e explica os erros (PT/EN)
    ├── CoachStore.swift          # Histórico de partidas revistas e progresso
    ├── CoachView.swift           # Revisão pós-partida
    ├── CoachHomeView.swift       # Progresso: precisão e padrões de erro
    ├── TutorialView.swift               # 5 lições interativas
    ├── HelpView.swift                    # Referência de regras e controlos
    ├── SplashView.swift                   # Apresentação inicial
    ├── SoundEngine.swift                   # Sintetizador de efeitos sonoros em tempo real
    ├── Localization.swift                   # Strings PT/EN
    ├── Theme.swift                           # Sistema de design: cores, tipos, botões, cartões, temas de tabuleiro e definições
    ├── MultiplayerService.swift               # Salas, lances, chat e presença via Firestore
    ├── MultiplayerViewModel.swift               # Liga o MultiplayerService ao GameViewModel
    ├── MultiplayerLobbyView.swift                # Criar/entrar numa sala, partilhar convite
    ├── GoogleService-Info.plist                   # Configuração do projeto Firebase (ver secção Multijogador)
    └── Assets.xcassets                             # Ícone da app, logótipo e peças
└── iXadrezTests/
    ├── ChessEngineTests.swift   # Testes do motor (perft, empates, mate) e do bot
    ├── ChessCoachTests.swift    # Testes do Treinador (classificação, temas, notação)
    ├── SearchTests.swift        # Testes do tabuleiro rápido, do bot e das aberturas
    └── FeatureTests.swift       # Testes de PGN, treino, partida guardada, relógio e pistas
└── iXadrezUITests/
    ├── AppFlowTests.swift       # Percorre a app como um jogador
    └── StoreScreenshots.swift   # Gera as imagens da App Store
```

## ⚙️ Game Mechanics

```
Cada lance:
  1. O jogador ativo toca numa peça sua — os lances legais dessa peça ficam destacados
  2. Toca numa casa destacada para jogar (um anel indica captura)
  2b. Em alternativa, arrasta a peça até à casa de destino
  3. Se o lance for uma promoção, uma folha pede a peça de destino (Dama, Torre, Bispo ou Cavalo)
  4. O motor atualiza o estado: roque, en passant e direitos de roque são geridos automaticamente
  5. Após o lance, verifica-se xeque, xeque-mate, afogamento e as três regras de empate
  6. No modo Contra o Bot, quando é a vez do bot, uma thread de fundo calcula o melhor
     lance para o nível escolhido e devolve-o à thread principal assim que termina
```

## 🤖 Níveis do Bot

```
Iniciante — profundidade 1, comete erros propositadamente com frequência
Fácil     — profundidade 2, pequena margem de aleatoriedade
Médio     — profundidade 3, quase sempre joga o melhor lance encontrado
Difícil   — profundidade 4, varia só entre lances quase tão bons como o melhor
Mestre    — aprofunda enquanto tiver tempo (cerca de 2,5 s por lance)

Do Médio para cima, o bot usa o livro de aberturas e quiescence search. A pesquisa usa tabela de
transposição, null move, late move reductions e extensões de xeque.
```

## 🚀 How to Run

```bash
# 1. Clone the repository
git clone https://github.com/VidiPT89/iXadrez.git
cd iXadrez

# 2. (Optional) regenerate the Xcode project from project.yml
brew install xcodegen
xcodegen generate

# 3. Open in Xcode and run on a simulator or device
open iXadrez.xcodeproj
```

Requires Xcode 15+ and iOS 16+.

Engine and bot tests (⌘U in Xcode, or from the command line):

```bash
xcodebuild test -project iXadrez.xcodeproj -scheme iXadrez -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

## 🌐 Multijogador

O modo Multijogador usa [Firebase](https://firebase.google.com/) (Firestore + autenticação anónima) para sincronizar as jogadas e o chat entre dispositivos em tempo real — sem servidor próprio. Para ativar:

1. Cria um projeto gratuito na [Firebase Console](https://console.firebase.google.com/), ativa **Authentication → Anonymous** e cria uma **Firestore Database** em modo produção.
2. Publica as regras de segurança do Firestore.
3. Regista uma app iOS no projeto com o bundle ID `com.vidi.iXadrez`, descarrega o `GoogleService-Info.plist` gerado e substitui o ficheiro placeholder em `iXadrez/iXadrez/`.

Sem esta configuração, a app funciona normalmente em todos os outros modos — o cartão "Multijogador" fica apenas indisponível.

## 📝 Notes

- Todo o motor de xadrez e a IA foram escritos de raiz, sem bibliotecas externas
- O `.xcodeproj` é gerado a partir de `project.yml` com [XcodeGen](https://github.com/yonaskolb/XcodeGen) e está incluído no repositório para que o projeto abra diretamente sem passos extra
- As preferências (idioma, som, vibração, tema do tabuleiro, coordenadas) são guardadas com `UserDefaults`, persistindo entre sessões

---

Developed by **David Arsénio Martins**
