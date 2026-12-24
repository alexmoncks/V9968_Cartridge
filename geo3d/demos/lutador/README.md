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

# Luta: dois lutadores num cenário com paralaxe

`luta.py` lê `luta.cfg` (folhas em células, cenário animado, linha dos telhados e as poses
de cada golpe) e monta uma ROM de luta em SCREEN 8. As imagens não acompanham o repositório:
o `.cfg` só traz números de poses e coordenadas.

```sh
python3 luta.py luta.cfg        # out/luta/LUTA_98.ROM e LUTA_88.ROM
xvfb-run python3 testar_luta.py 98   # compara a tela do emulador com um modelo da cena
```

← → andam, ↑ pula (com direção, salto mortal), ↓ abaixa; Z soco, X chute, A e S fortes; abaixado,
Z e X são os golpes baixos; C Hadouken, V Shoryuken, B Tatsumaki; **D Super**, com a barra de baixo
cheia; G vitória; K liga e desliga o adversário; ESPAÇO pausa, N avança.

Um golpe comum que acerta pode ser emendado em C, V, B ou D: é assim que se fazem as sequências
que o contador "HITS" mostra. A vida acaba em K.O. e a luta recomeça.

## Como chega a 60 quadros/s

| Parte | Como é feita |
|---|---|
| lutadores, bolas, faíscas, sombras, barras | sprites do modo 3, 15 cores cada; a pose nova é copiada para a folha de sprites só quando muda |
| trens e chão | uma imagem parada de 512 pontos; uma interrupção de linha troca a rolagem a cada 6 linhas |
| cidade e telhados | a única parte redesenhada (81 linhas), e só quando a câmera ou a fumaça mudam |
| fundo do Super | outra página da VRAM: basta apontar para ela |

Os comandos do VDP ficam numa fila, e ele desenha enquanto o Z80 calcula a luta. `SPLITNOP`, em
`luta.asm`, acerta o instante da troca de rolagem; foi ajustado no openMSX e pode precisar de
ajuste no cartucho. Os sons são do PSG (`sons.py`).

| Medido no openMSX, 98h e 88h | |
|---|---|
| tempo por quadro | cerca de 11 ms em média, dos 16,7 disponíveis |
| atrasos | 10 em 4215 quadros |
| tela real × modelo (`testar_luta.py`) | 48 telas, nenhum ponto diferente |

O V9968 mostra até 16 sprites por linha: com três efeitos sobre os dois lutadores, algum pedaço
pode sumir por um instante. A versão anterior, com 31 cores por lutador e 30 quadros/s, está no
commit d21486e.
