# Pátio ferroviário

Demo técnica de parallax para o V9968: céu, serra, cidade, pátio, trilhos e plataforma, cada um na sua velocidade, com um trem
que passa nos trilhos de vez em quando e outro ao longe. São 60 quadros por segundo num Z80 de 3,58 MHz. A arte é original e feita
por código (`arte.py`). Precisa de um V9968; a ROM é ASCII16 de 1 MB.

Teclas: esquerda e direita movem a câmera, espaço devolve o passeio automático, ESC congela a cena.

## Recompilar

Uma vez só, instale o montador e as bibliotecas (Linux, ou WSL no Windows):

    sudo apt install z80asm python3-numpy python3-pil python3-scipy

Depois, a cada mudança:

    python3 montar.py

Saem `out/PATIO_98.ROM` (V9968 no lugar do VDP da máquina) e `out/PATIO_88.ROM` (V9968 em cartucho, na porta 88h).

## Trocar a arte

Cada plano é um PNG em `camadas/`. Edite o arquivo ou aponte outro em `patio.cfg`, e rode `montar.py`. O que for transparente deixa
ver o plano de trás. O montador reduz tudo junto a 254 cores e avisa se um tamanho estiver errado.

| arquivo | tamanho | o que é |
|---|---|---|
| `ceu.png` | 512 x 76 | o céu alto, com as nuvens |
| `serra.png` | 512 x 64 | os morros, com o céu do horizonte junto |
| `cidade.png` | 512 x 46 | casas, igreja e árvores |
| `patio.png` | 512 x 140 | o que está de pé atrás dos trilhos |
| `trilhos.png` | 512 x 24 | brita, dormentes e trilhos |
| `chao.png` | 512 x 48 | a plataforma, como aparece com a câmera no meio |
| `trem1_...` a `trem4_...` | até 256 x 128 | a locomotiva e os vagões |
| `trem_longe.png` | até 256 x 100 | o trem distante |
| `painel.png`, `algarismos.png` | 256 x 12, 80 x 12 | o medidor |

- Em `[planos]`, cada linha é `nome = arquivo, primeira linha na tela, velocidade`, do mais longe ao mais perto. Cabem até 6.
- Juntos, os planos têm de cobrir todas as linhas acima do chão: onde ninguém desenha, fica o quadro anterior.
- A altura do chão pode mudar (20 a 100); os planos ocupam o que sobra das 212 linhas.
- Áreas sem nenhum furo são copiadas mais depressa, e áreas vazias não são copiadas. O montador acha os retângulos sozinho.
- A tela mostra 256 pontos por vez, e os pontos do MSX são mais largos que altos: um círculo sai um pouco achatado.
- `arte.py` **refaz todos os PNGs** e apaga suas edições. Rode-o só se quiser mudar a arte pelo código.

Use arte sua ou com licença que permita: a ROM leva as imagens dentro dela.

## Velocidades, trens e chão

Ficam em `patio.cfg`, com um comentário em cada um.

- Velocidade 1 é a da linha dos pés; quanto menor, mais longe parece.
- `composicao` é a ordem dos vagões a partir da locomotiva (`1, 2, 3, 4, 2`), e `distancia`, quantos pontos há entre um e outro.
- `comeca` é a velocidade da primeira linha do chão. Se mudar, mude junto a perspectiva do desenho: em `arte.py`, é a constante `C`
  (`comeca` = C / (C + 36)).
- `faixa`: quantas linhas do chão andam juntas. Menor é mais liso e gasta mais Z80 e barramento, porque cada faixa é uma interrupção.

Se o medidor sair de 60, tire vagões com muita transparência, junte planos ou aumente a `faixa`.

## Como funciona

| arquivo | papel |
|---|---|
| `patio.asm` | o programa em Z80 |
| `montar.py` | PNGs + `patio.cfg` -> tabelas, cores, ROM |
| `arte.py` | desenha os planos |
| `testar.py` | compara a tela do emulador, ponto a ponto, com o que os planos deveriam dar |

1. As imagens ficam nos bancos 0 e 2 da VRAM. A tela tem dois lugares de 256 x 164 no banco 1: um aparece e o outro é redesenhado.
2. O montador grava na ROM, para cada posição da câmera, os comandos do VDP que desenham os planos, já cortados na tela. O Z80 só os
   manda; calcular na hora custava mais que as próprias cópias. Só os trens são calculados na hora.
3. Retângulos sem furo vão por HMMM, e os outros por LMMM, em que a cor 0 não desenha.
4. O chão é uma imagem parada de 512 pontos. Uma interrupção por faixa muda R#26 e R#27.
5. A câmera acelera e freia: o passeio automático é um seno, e as teclas mudam a velocidade aos poucos.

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
| Z80 3,58 MHz, porta 88h | 60 | iguais |
| R800, porta 88h | 60 | iguais |
| R800, porta 98h | 60 | cerca de 250 pontos errados nas emendas do chão |

No último caso o turbo R espera uns 8 µs entre dois acessos ao VDP, e R#26 e R#27 não cabem juntos no fim da linha.
