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
python3 testar_luta.py 98       # compara com um modelo da cena
```

← → andam, ↑ pula (com direção, salto mortal), ↓ abaixa; Z soco, X chute, A e S fortes;
C Hadouken, V Shoryuken, B Tatsumaki; G vitória; K liga e desliga o adversário; ESPAÇO pausa, N avança.

O cenário achatado vira três camadas (`cenario.py`): a cidade, com a fumaça animada, mais
lenta; galpões e trens; e o chão em faixas de 4 linhas, mais rápidas quanto mais perto. Tudo
é redesenhado a cada quadro. Paleta: 31 cores por lutador, 160 no cenário, 29 nos efeitos.

| Tempo por quadro no openMSX | ms |
|---|---|
| cidade, galpões e trens | 9,8 |
| chão em 19 faixas | 9,0 |
| lutadores, bolas, sombras e nomes | 4,1 |
| lógica (cada passo) | 2,0 |

Passa dos 16,7 ms de um retraço: são 30 quadros/s, com a luta calculada a 60 passos/s.
