# Pátio ferroviário

Demo técnica de parallax para o V9968: fundo, trem distante, frente recortada e chão em perspectiva, a 60 quadros por segundo num
Z80 de 3,58 MHz. A arte é original e feita por código (`arte.py`). Precisa de um V9968; a ROM é ASCII16 de 512 KB.

Teclas: esquerda e direita movem a câmera, espaço devolve o passeio automático, ESC congela a cena.

## Recompilar

Uma vez só, instale o montador e as bibliotecas (Linux, ou WSL no Windows):

    sudo apt install z80asm python3-numpy python3-pil python3-scipy

Depois, a cada mudança:

    python3 montar.py

Saem `out/PATIO_98.ROM` (V9968 no lugar do VDP da máquina) e `out/PATIO_88.ROM` (V9968 em cartucho, na porta 88h).

## Trocar a arte

Cada camada é um PNG em `camadas/`. Edite o arquivo ou aponte outro em `patio.cfg`, e rode `montar.py`. O que for transparente no
PNG deixa ver a camada de trás. O montador reduz tudo junto a 254 cores e avisa se um tamanho estiver errado.

| arquivo | tamanho | o que é |
|---|---|---|
| `fundo.png` | 256 a 512 x 142 | céu e serra; se for mais estreito que 512, repete para o lado |
| `frente.png` | 512 x 142 | o que está de pé no pátio, com transparência |
| `chao.png` | 512 x 70 | o chão, desenhado como aparece com a câmera no meio |
| `trem.png` | 256 x até 142 | passa entre o fundo e a frente |
| `ferroviario.png` | 4 quadros iguais lado a lado, até 63 de largura cada | a animação |
| `painel.png`, `algarismos.png` | 256 x 12, 80 x 12 | o medidor |

- A altura do chão pode mudar (20 a 100): a do fundo e a da frente têm de completar 212 linhas com ela.
- A tela mostra 256 pontos por vez, e os pontos do MSX são mais largos que altos: um círculo sai um pouco achatado.
- Quanto mais vazia a frente, mais rápido: o montador só copia as caixas que têm desenho, e mostra a porcentagem.
- `arte.py` **refaz todos os PNGs** e apaga suas edições. Rode-o só se quiser mudar a arte pelo código.

Use arte sua ou com licença que permita: a ROM leva as imagens dentro dela.

## Velocidades e lugares

Ficam em `patio.cfg`, com um comentário em cada um.

- `fundo` e `frente`: 1 é a velocidade da linha dos pés; quanto menor, mais longe parece.
- O chão começa na velocidade da frente e acelera até a linha dos pés, para nada escorregar sobre ele.
- Se mudar `frente`, a perspectiva do desenho do chão deveria mudar junto: em `arte.py`, é a constante `C`.
- `faixa`: quantas linhas do chão andam juntas. Menor é mais liso e gasta mais Z80 e barramento, porque cada faixa é uma interrupção.

## Como funciona

| arquivo | papel |
|---|---|
| `patio.asm` | o programa em Z80 |
| `montar.py` | PNGs + `patio.cfg` -> tabelas, cores, ROM |
| `arte.py` | desenha as camadas |
| `testar.py` | compara a tela do emulador, ponto a ponto, com o que as camadas deveriam dar |

1. As camadas ficam no banco 0 da VRAM. A tela tem dois lugares de 256 x 142 no banco 1: um aparece e o outro é redesenhado.
2. A cada quadro o VDP copia o fundo (HMMM) e, por cima, o trem, a frente e o ferroviário (LMMM, a cor 0 não desenha).
3. O chão é uma imagem parada de 512 pontos. Uma interrupção por faixa muda R#26 e R#27, com valores prontos na ROM para cada
   posição da câmera.
4. Os comandos esperam numa fila: o Z80 prepara o próximo enquanto o VDP trabalha.

Para mudar o programa: o `z80asm` lê nomes começados por `A_` ou `L_` como registradores em `LD (HL),nome & 255`, sem avisar. E o
trecho da interrupção que troca R#26 e R#27 é contado em ciclos: depois de mexer nele, rode o teste.

## Testar

    OPENMSX=/caminho/do/openmsx python3 testar.py 98 C-BIOS_V9968_JP 8
    OPENMSX=/caminho/do/openmsx EXT=HRA_V9968 python3 testar.py 88 C-BIOS_MSX2+ 8

Precisa do openMSX com V9968 e de uma máquina que o tenha. `MHZ=7159090` muda a velocidade do Z80.

Medido no emulador; nenhuma versão rodou ainda num V9968 de verdade:

| máquina | quadros por segundo | telas |
|---|---|---|
| Z80 3,58 / 5,37 / 7,16 MHz, porta 98h | 60 | iguais ao modelo |
| Z80 3,58 MHz, porta 88h | 60 | iguais, com 1 ponto de vez em quando |
| R800, porta 88h | 60 | iguais |
| R800, porta 98h | 60 | cerca de 250 pontos errados nas emendas do chão |

No último caso o turbo R espera uns 8 µs entre dois acessos ao VDP, e R#26 e R#27 não cabem juntos no fim da linha.
