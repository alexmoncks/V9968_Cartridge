# Lutador: teste de animações em SCREEN 8 no V9968

Transforma uma **folha de sprites** numa ROM que toca as animações a 60 quadros/s, com até
31 cores por lutador mais a transparente. Precisa do V9968 com 4 MB; não usa o Geo3D.

As folhas ficam só na sua máquina: `folhas/`, `out/`, PNG e ROM estão no `.gitignore`. Este
repositório traz só um lutador original de teste (`boneco.py`). Sprites de jogos comerciais
pertencem aos seus donos e não devem ser publicados aqui.

## Uso

Linux ou WSL, com python3 (numpy, scipy, Pillow) e z80asm 1.8.

```sh
python3 conv.py separar folhas/minha.png     # acha as poses
#   abra out/MINHA/poses.png (numerada) e edite out/MINHA/animacoes.txt
python3 conv.py rom folhas/minha.png --segundo
openmsx -machine C-BIOS_V9968_JP -cart out/MINHA/MINHA_98.ROM -romtype ASCII16
```

`previa.gif` mostra as animações sem precisar do MSX.

`animacoes.txt`, uma animação por linha:

```
parado: 0-7 @7
soco: 16-19, 20*8, 21-23 @3 uma
salto: 34-36, 37^20, 38^36, 39^42, 40^20, 41-44 @5 uma
```

`@7` = 7/60 s por pose; `20*8` = pose 20 por 8/60 s; `37^20` = 20 pontos mais alto (`v` desce,
`<` e `>` vão para os lados, em pontos da folha); `uma` = golpe, alternado com a primeira.

| Opção de `separar` | |
|---|---|
| `--fundo-cor FF00FF` | cor do fundo, se a detecção errar (transparência também serve) |
| `--grade 120x150` | folha em células iguais; mantém a posição dentro da célula |
| `--juntar 6` | une pedaços soltos da mesma pose (padrão 2 pontos) |
| `--linha-chao` | o chão é o da linha inteira, para saltos desenhados no ar |

| Opção de `rom` | |
|---|---|
| `--segundo` | segundo lutador com outra cor de roupa (dobra a VRAM usada) |
| `--cenario foto.png` | fundo próprio, em 160 cores |
| `--escala 0.667,0.946` | padrão: de 384×224 para 256×212; `1,1` não mexe nos pontos |

Teclas: ← → andam, ↑ ↓ trocam a animação, ESPAÇO pausa, N avança uma pose, M espelha.

## Como desenha

A cada retraço vertical: mostra a tela pronta e, na outra, repõe o cenário atrás de cada
lutador (HMMM) e desenha a pose com LRMM em 1:1 e TIMP. O espelhamento é o LRMM com DIX;
o LMMM não espelha, porque inverte a origem junto. As poses ficam nos bancos 1 a 15.

| Medido | |
|---|---|
| RTL do HRA!, pose de 96×112 | 1,9 ms, normal ou espelhada; 1,2 ms para repor o fundo |
| openMSX, dois lutadores, 98h e 88h | nenhum atraso em 1102 quadros |
| ROM × modelo (`testar.py`) | 551 quadros comparados em cada porta, nenhum ponto diferente |

Nunca rodou no cartucho.

# Luta: quatro lutadores, oito arenas e a abertura

`luta.py` lê `luta.cfg` (folhas em células, cenário animado, linha dos telhados e as poses
de cada golpe) e monta uma ROM de luta em SCREEN 8, de até 8 MB, para o mapper ASCII16-X (o openMSX a reconhece sozinho). As imagens não acompanham o repositório:
o `.cfg` só traz números de poses e coordenadas.

```sh
python3 luta.py luta.cfg        # out/luta/LUTA_98.ROM e LUTA_88.ROM
xvfb-run python3 testar_luta.py 98   # compara a tela do emulador com um modelo da cena
PARTIDA=1 xvfb-run -a python3 testar_luta.py 98   # o mesmo, com K.O. frequentes: rounds e vencedor
xvfb-run -a python3 testar_abertura.py 98    # compara as cenas da abertura com o modelo
```

| | Jogador 1 | Jogador 2 |
|---|---|---|
| andar, pular, abaixar | setas | J L, I, K |
| soco, chute; fortes | Z X; A S | U O; 8 9 |
| Hadouken, Shoryuken, Tatsumaki | C V B | Y H M |
| Super, com um nível da barra de baixo | D | P |
| joystick | porta 1 | porta 2 |

No joystick (e nas teclas) valem os comandos, com o lutador virado para a direita: ↓↘→ soco Hadouken,
→↓↘ soco Shoryuken, ↓↙← chute Tatsumaki, ↓↘→ com os dois botões Super; frente e botão, golpe forte.

**Defesa**: segurar para trás quando o outro ataca. Em pé, a rasteira passa; abaixado, defende tudo.
Um golpe especial defendido ainda tira 2 de vida. O computador joga com o segundo lutador até alguém
tocar nos controles dele; TAB troca. G vitória, ESPAÇO pausa, N avança.

Antes da luta: título, escolha do lutador e da arena (setas e um golpe). Contra o computador, o jogador 1
escolhe os dois. O mesmo lutador duas vezes ganha outra roupa. `telas.py` desenha as telas; `[telas]`, no `luta.cfg`, põe imagens próprias no lugar.
Depois da partida volta à escolha.

Um golpe comum que acerta pode ser emendado em C, V, B ou D: é assim que se fazem as sequências
que o contador "HITS" mostra. Vence a partida quem ganha
dois rounds; as bolinhas sob as barras de vida contam os ganhos. A tela do vencedor dura quatro
segundos, ou até um golpe, e começa outra partida.

## Placar

Como o do arcade: relógio de 99 no meio, retratos, vida que encolhe para o centro com a faixa vermelha do dano recente, e
embaixo a barra do Super, com três níveis (cada Super gasta um) e que passa de um round para o outro. No fim do tempo ganha quem tem mais vida; empate repete o
round. Os retratos são o rosto da pose parada (`FACES`, em `luta.py`), nas cores da roupa escolhida. A barra do Super tem uma cor por nível. São 38 sprites,
no máximo 16 por linha; só os 14 primeiros mudam durante o round, e só são reenviados quando algo muda (`bars`).

No Super, o cenário escurece (as cores escuras de cada arena ficam em BE00h do banco dela) e o lutador deixa uma sombra
azul; o conjunto branco dos golpes vira azul enquanto isso (`azul`). A sombra não é sprite, porque com os dois lutadores
e a bola passava de 16 por linha e piscava: é copiada no fundo (`sombra.asm`). Durante a abertura escura o VDP monta uma
cópia da tela em três páginas livres dos bancos dos lutadores: uma limpa e duas que se alternam, onde o LRMM desenha a
pose em 8 bits (guardada depois das outras do lutador) e o HMMM repõe o fundo. Enquanto ela dura, o cenário e a câmera
ficam parados. Na abertura do jogo a sombra continua a ser de sprites (`ghost`). Se o Super encerra o round, os raios
amarelos tomam a tela, sem placar, por uns 2 s (`rays`), e só então aparece o "K.O.".

Antes da luta vem o "VS" (`vs_spr`, 3,5 s; um golpe pula) e, no fim, a tela "WINNER" com uma de duas frases do vencedor
(`win_spr`; `PHRASES`, em `luta.py`). Os rostos e as letras vêm de `[rostos]`, no `luta.cfg`: PNG com transparência, até
80 x 107 pontos, 15 cores cada; sem os arquivos, o rosto da pose parada é ampliado e as letras são desenhadas. Cada rosto
usa três fileiras de sprites (64, 32 e 16 linhas) para não dividir linhas com a faixa e a caixa da frase: são 16 por linha.
As cores da luta voltam quando o "VS" acaba.

## Seleção e fases

Contra o computador é uma escada de oito lutas, uma por arena (`fases`, em `fases.asm`): PLAYER SELECT, o mapa com o próximo
adversário ("NEXT"), os vencidos em cinza e o lugar no globo, o raio em Z, o "VS", a luta e o "WINNER". Quem perde tem dez
segundos para continuar. Com dois jogadores (qualquer tecla do segundo na seleção), os dois escolhem e depois a arena.

O papel de parede das duas telas desce uma linha por retraço, atrás do globo, dos retratos e do véu: a cada dois quadros o VDP
refaz a página escondida, com uma cópia de 256 x 212 e as peças por cima. As 32 cores dele vão do azul ao rosa e voltam. As
imagens vêm da pasta `selecao` de `[telas]` (`papel.npz`, `icones.png`, `globo.png`, `titulo.png`); sem ela, `telas.py`
desenha outras.

`fases.asm` fica num banco só dele, em 8000h, onde o resto do programa tem as tabelas: `fa_0` a `fa_5` chamam esse código, e
ele chama com `b1` as rotinas que leem as tabelas. A próxima luta começa a carregar no "WINNER", e o raio espera por ela.

## Velocidade da CPU

Medido no openMSX, 13 s de luta com os mesmos comandos: a 3,58 MHz, 56 quadros/s em Ryu x Sagat e 46 em Birdie x Rose, a
dupla mais pesada, e a luta desacelera junto; a 5,37 e 7,16 MHz e no R800, 60 nas duas. No R800, com o V9968 em 98h, algumas
emendas das faixas do chão trocam de rolagem dentro da linha (cerca de 100 pontos): o turbo R espera entre dois acessos ao VDP,
e R#26 e R#27 não cabem juntos no fim da linha.

## ROM de 8 ou de 16 MB

`python3 luta.py` compacta as páginas da VRAM que podem esperar e a ROM cabe em 8 MB. Com `--inteira` nada é compactado: a ROM
passa a 16 MB (em `out/luta16`) e, a 3,58 MHz, a carga da primeira luta no mapa cai de 14 para 7 s. O ASCII16-X vai até 64 MB;
no openMSX, só o deste projeto lê mais de 8 (`RomAscii16X.cc` escolhe a flash pelo tamanho da ROM).

## Mais lutadores

São treze, o máximo da grade de seleção: cada um é uma seção de `luta.cfg` com as mesmas 25 animações, a folha em `[cenario]` e, em `luta.py`, o
nome, as frases, o lugar na seleção (`GRID`) e na escada (`LADDER`). O que falta a um lutador é substituído: sem retrato,
o rosto da pose ampliado; sem tema, a música gravada. Três espécies de folha: uma pose por célula;
faixas com rótulo e várias poses viradas para a direita (`nome_tipo: faixas`); ou poses soltas num fundo liso, também para a
direita (`soltas`; `nome_dentro` diz a altura e a largura mínimas). Uma pose vai até 112 x 128 pontos, e cada lutador até 24 páginas
de 16 KB na VRAM, com as sombras do Super; os mais largos (`birdie`, `rose`) andam com quatro quadros por isso.

A escada tem dois caminhos (`LADDER`), sorteados na seleção. As frases ficam num banco só delas, um bit por ponto; `diz`
desenha a do vencedor na VRAM quando a luta acaba, e `quadro` carrega a imagem dele (`vitoria` em `[rostos]`).

Um round que acaba num Super tem outro fundo (`super` em `[telas]`): uma imagem só, de 12 cores, e 28 passos de paleta que
`gira` manda um a cada dois quadros. A animação original é isso mesmo: 28 quadros do mesmo desenho, com as cores andando.

As poses e as animações dos lutadores ficam em dois bancos da ROM só delas. `anim_ptr`, `step_ptr` e `posture` trazem oito
bytes por vez para a RAM (`far8`) e guardam os últimos de cada jogador, porque quase sempre são os mesmos.

## Como chega a 60 quadros/s

| Parte | Como é feita |
|---|---|
| lutadores, bolas, faíscas, sombras, barras | sprites do modo 3, 15 cores cada; a pose nova é copiada para a folha de sprites só quando muda |
| trens e chão | uma imagem parada de 512 pontos; uma interrupção de linha troca a rolagem a cada 6 linhas |
| cidade e telhados | a única parte redesenhada (81 linhas), e só quando a câmera ou a fumaça mudam |
| fundo do Super | outra página da VRAM: basta apontar para ela |

Os comandos do VDP ficam numa fila, e ele desenha enquanto o Z80 calcula a luta. `SPLITNOP`, em
`luta.asm`, acerta o instante da troca de rolagem; foi ajustado no openMSX e pode precisar de
ajuste no cartucho.

## Lutadores e arenas

Cada lutador é uma seção do `.cfg` com as mesmas 25 animações, na mesma ordem, e as poses da folha dele;
`voo_nome` e `rajada_nome`, em `[fx]`, são a bola e o Super (poses de 2000 em diante vêm da folha do terceiro
lutador; de 3000, do quarto). `[arenas]` tem uma linha por cenário: arquivo, nome, `topo` (linhas cortadas),
`chao` (onde começa o piso), `vel` (do fundo), `quadros` (lista, ou `/2` para um sim, um não) e `tempo` de cada um. São figuras inteiras: o
fundo anda numa velocidade só e o piso, em faixas. Só a primeira arena, a de `[cenario]`, tem a cidade separada.

## Carga por partes

A VRAM é dividida em partes (`SEGS`, em `luta.py`). O programa carrega pedaços delas sempre que espera o
retraço, na ordem que o momento pede; `need`, em `abertura.asm`, espera por uma parte que falta. Barras e
efeitos ficam sempre na memória; o resto, só enquanto serve:

| | |
|---|---|
| lutadores | só os dois escolhidos, com dois bancos cada (512 KB, quase a folha inteira). No menu vêm antes as poses de pé e de vitória; o resto, ao fundo. A abertura mostra quatro, um banco cada, só com as poses que usa |
| arena | uma, em dois bancos: duas cópias da figura e uma folha com todos os estados de cada pedaço que se move |

A animação da arena é por pedaços: `arenas.py` acha as caixas que mudam entre os quadros do GIF, e `patch` copia
as do quadro seguinte para a figura escondida, que então é a mostrada. Cabem todos os quadros (27 na maior), em 40 a
260 KB, sem custo para a cadência. Ela começa quando a folha chega: até 5 s depois do início da luta a 3,58 MHz para
quem correu pelos menus (14 s na maior), e normalmente já está lá.

## Páginas compactadas

O que não tem hora certa para chegar vai compactado na ROM (`lz.py`, `lzpack.c`, que precisa de um compilador C; sem
ele a ROM sai maior). O formato é um LZ por bytes feito para o Z80: cada página de 16 KB são quatro blocos de 4 KB,
abertos em E000h e copiados para a VRAM. `unpack` trabalha em fatias de 128 bytes, para caber no fim de um quadro da
luta. As partes da abertura vão inteiras, porque abrir uma página leva cerca de três vezes o tempo de copiá-la.

| | |
|---|---|
| gráficos desta ROM, se tudo fosse compactado | 3648 KB em 1282 KB |
| compactados de fato | cerca de metade; a ROM foi de 6240 para 5456 KB, já com as animações completas (6048 KB com as seis músicas) |
| um lutador, com as poses usadas / com a folha inteira | cerca de 65 KB / 190 a 250 KB |
| espera ao entrar na luta, correndo pelos menus (9 s) | cerca de 4 s a 3,58 MHz, com o tema |

## Temas em notas

Na luta toca o tema do segundo lutador e nos menus o da escolha (`selecao`), em notas (`musicas.py`, `musica.asm`). A
seção `[musicas]` do `luta.cfg` aponta um registro VGM de uma placa com QSound para cada um; os arquivos ficam só na sua
máquina, como as folhas.

- `vs` é a música da tela "VS": entra com ela, e 5,2 s depois dá lugar ao tema, como no original. Só os instrumentos dela
  ficam sempre na memória; os da escolha e os do tema da luta usam o mesmo lugar, um de cada vez (uns 100 KB). O tema
  chega durante o "VS", em cerca de 4 s; na volta aos menus a música da escolha espera menos de 1 s, em silêncio. Quem
  pula o "VS" continua a ouvir a música dele até o tema chegar. As vozes ficam em 11 kHz para caber tudo em 508 KB.
- Os 16 canais do QSound viram as vozes 8 a 23 do OPL4, um para um; as amostras viram os instrumentos. As que quase não
  têm agudos vão numa taxa menor, para um tema, com os do "VS", caber em 206 KB.
- Um poço de amostras na ROM serve a todas as músicas. Ao ligar chegam as do "VS", as dos menus e então as vozes.
- A partitura é um fluxo de comandos por retraço (`score`): nota, volume, altura, silêncio, espera. Num quadro cheio, o
  que pode esperar vai para o seguinte.
- Precisa de 512 KB de RAM no OPL4. Com menos, ou sem os arquivos, toca a gravada.
- `testar_opl4.py` compara a memória inteira do OPL4, nos menus e em cada tema, com o que foi posto na ROM.

| Medido | |
|---|---|
| cinco músicas | 432 KB de instrumentos e 224 KB de notas; a gravação de uma só ocupa 1,3 MB |
| emulador × QSound calculado do mesmo registro, músicas inteiras | timbre 0,99; notas 0,98; ritmo 0,86 a 0,93 (correlações); 2,3 a 2,4 dB de diferença média |
| emulador × o que `musicas.py` prevê | timbre 1,00; notas 1,00; ritmo 0,94 a 0,98; 1,0 a 1,3 dB |
| volta do tema, a 3,58 e a 5,37 MHz | contínua, sem deriva |
| quadros atrasados, Charlie × Chun-Li, 1200 quadros a 3,58 MHz | 1 no coliseu; 12 na festa, enquanto a animação carrega; no pátio cerca de 50, como antes dos temas |

## Z80 mais rápido

Ao ligar, `speed` conta as voltas de um laço entre dois retraços. Num Z80 acelerado, a interrupção de linha espera um
pouco antes de trocar a rolagem (sem isso, meia linha sai errada em cada faixa) e a voz no PSG mantém a altura.
Testado no openMSX a 3,58, 5,37 e 7,16 MHz (`TURBO=5369318` nos testes). A velocidade não pode mudar com o jogo ligado.

## Abertura

`[cenario] abertura` aponta para um vídeo da abertura do fliperama, que fica na sua máquina. Nada dele é tocado
como vídeo: `abertura.py` separa fundos que se repetem, figuras e estados de paleta, e `filme.py` faz disso um
roteiro com um registro por retraço, tocado por `abertura.asm`. Duas cenas são o próprio jogo, com as teclas da
seção `[demo]`. O relógio são os retraços, então as cenas ficam junto da música mesmo que um quadro atrase.
Qualquer golpe pula para o título, que volta à abertura depois de 20 segundos. Sem o vídeo, a ROM começa no título.

| Medido no openMSX, com OPL4 | |
|---|---|
| logotipo parado, esperando a carga | cerca de 4 s |
| do começo da primeira luta ao título | 22,36 s, para 22,33 s no roteiro |
| cenas × modelo | 162 telas nas portas 98h e 88h, nenhuma diferença que fique na tela |

Ao trocar 240 cores de uma vez, as primeiras linhas podem mostrar as cores antigas por um quadro.

## Som

`[sons]`, em `luta.cfg`, diz o trecho em segundos de cada música, efeito e voz. Os arquivos ficam em
`folhas/sons/` e não acompanham o repositório; sem eles ficam só os efeitos do PSG. A abertura tem a sua própria música, tirada do vídeo; nela os efeitos do
jogo calam. O terceiro e o quarto lutador ainda não têm vozes.

| | Com OPL4 (MoonSound) | Sem OPL4 |
|---|---|---|
| música | 8 bits, 22050 Hz, da ROM para um anel de 1,4 s na RAM do OPL4 | não há |
| efeitos, vozes e narrador | 11025 Hz, 7 canais; 8958 Hz se a placa tem 256 KB | efeitos sintetizados no PSG |
| vozes no PSG | | 4 bits, 7800 Hz, no Super, na derrota e no narrador (menos o K.O.): o jogo para enquanto fala |

A ROM leva as amostras em duas qualidades e escolhe pela RAM da placa: 384 KB ou mais, ou 256 KB;
com 128 KB entram a música, os efeitos e parte das vozes. O timer 2
do chip conta os blocos tocados. Ele só pode interromper entre o retraço e a linha 70, para não
atrasar a troca de rolagem; os blocos que terminam fora daí são deduzidos pelos retraços (`tick`).
A escrita na RAM com a música tocando foi testada só no openMSX, com a ROM de timbres vazia.

| Medido no openMSX, 98h e 88h | |
|---|---|
| tempo por quadro | cerca de 11 ms em média, dos 16,7 disponíveis (antes da música) |
| atrasos | 0 a 2% dos quadros, com música; sem OPL4, mais as paradas da voz no PSG |
| tela real × modelo (`testar_luta.py`) | 180 telas, com e sem OPL4, nas oito arenas e com os quatro lutadores, nenhum ponto diferente (raramente uma troca de rolagem atrasa e uma linha do chão sai com alguns pontos fora do lugar)|

O V9968 mostra até 16 sprites por linha: com três efeitos sobre os dois lutadores, algum pedaço
pode sumir por um instante. A versão anterior, com 31 cores por lutador e 30 quadros/s, está no
commit d21486e.
