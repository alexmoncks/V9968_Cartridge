# Órbita: demo 3D para V9968 + Geo3D v2.0

Um foguete visto de vários ângulos, a decolagem com a câmera dando 360°, a
separação dos estágios, a órbita e a acoplagem com a ISS. 121 s, 30 quadros por
segundo, SCREEN 8 texturizado, com os 4 MB de VRAM.

Estado: **etapa 1, prévia no navegador**. Nada disto rodou ainda no openMSX nem no
cartucho.

## A prévia

`npm install && npm run build` gera `dist/orbita.html` (um arquivo, sem rede). As mesmas
malhas, câmeras e tempos passam por dois renderizadores:

- **three.js**: a referência de como a cena deve parecer.
- **Geo3D**: 256×212, 256 cores, com as regras do Geo3D: vértices inteiros de
  16 bits, 7 níveis de luz por face, textura afim por linha, ordem do pintor pela
  soma dos Z, face que cruza o plano próximo descartada. Imita as regras, não o
  arredondamento: a conferência bit a bit é a de `geo3d/sim`.

## Roteiro

| # | Ato | Duração | Entrada | O que mostra |
|---|---|---|---|---|
| 1 | Alvorada | 8 s | abre do preto | título, volta lenta na plataforma |
| 2 | Vista de baixo | 5 s | cortina | foguete em contraluz, vapor |
| 3 | Braço da tripulação | 5 s | caixa | cápsula de perto, braços recolhem |
| 4 | Ignição | 7 s | empurra | contagem, motores, fumaça |
| 5 | Decolagem 360° | 17 s | corte | uma volta inteira em torno do foguete que sobe |
| 6 | Subida | 13 s | clarão de nuvem | nuvens, céu escurece, soltam-se os propulsores |
| 7 | 1º estágio | 9 s | cortina | separação e ignição do 2º |
| 8 | Torre e 2º estágio | 9 s | caixa | torre de escape e 2º estágio se soltam |
| 9 | Em órbita | 15 s | clarão branco | Terra texturizada, painéis se abrem |
| 10 | Aproximação da ISS | 20 s | zoom com giro | três câmeras, acoplagem |
| 11 | Final | 13 s | cortina | anoitece, luzes das cidades, créditos |

## Paleta (SCREEN 8 com EPAL = 1: cada byte é um índice em 256 cores de 32.768)

| Cores | Uso | Fixa ou variável |
|---|---|---|
| 0-7 | transparente e texto | fixa |
| 8-95, 112-119 | materiais lisos, 7 luzes cada | muda devagar com o sol |
| 96-111 | fogo | animada a cada quadro |
| 120-127 | estrelas | cintilam, somem de dia |
| 128-223 | texturas | fixa por parte: Terra firme (atos 1-8), espaço (9-11) |
| 224-255 | céu e horizonte em 32 faixas | animada: alvorada, dia, estratosfera, espaço |

A troca das cores de textura acontece no clarão branco entre os atos 8 e 9. As
transições com duas imagens na tela só ligam atos com a mesma paleta.

Regra do Geo3D: face lisa usa BASE abaixo de 128, porque o bit 7 marca textura.

## VRAM: 16 bancos de 256 KB (R#30 escolhe origem e destino)

| Banco | Conteúdo |
|---|---|
| 0 | duas páginas de tela, letras |
| 1, 2, 11 | foguete (256×144), plataforma e estação (256×128), 7 cópias de luz cada |
| 3 | fumaça e nuvens |
| 4 | página anterior, para as transições |
| 5-10 | Terra: faixa de 174° × 66° ao longo da órbita, 6 blocos de 256×146 com 7 luzes; as escuras têm as cidades acesas |
| 12-15 | livres |

## Orçamento

Ciclos de 85,9 MHz medidos no `vdp_command.v` v0.99.16 simulado, SCREEN 8, alta
velocidade: face lisa 4,0 por ponto (HMMV), cópia 9,5, textura 15,3. Um quadro
tem 33,3 ms. São estimativas, sem a disputa da VRAM com a exibição.

| Ato | Médio (ms) | Pior (ms) | Vértices residentes (máx. 1023) |
|---|---|---|---|
| Alvorada | 13,7 | 15,3 | 689 |
| Vista de baixo | 15,5 | 22,3 | 689 |
| Braço da tripulação | 17,6 | 22,5 | 689 |
| Ignição | 25,6 | 29,9 | 730 |
| Decolagem 360° | 16,2 | 23,9 | 730 |
| Subida | 14,1 | 21,3 | 453 |
| 1º estágio | 6,3 | 12,2 | 432 |
| Torre e 2º estágio | 5,2 | 10,8 | 230 |
| Em órbita | 10,3 | 11,0 | 675 |
| Aproximação da ISS | 13,3 | 18,2 | 979 |
| Final | 12,2 | 18,4 | 979 |

## Como cada coisa vira Geo3D

- **Um objeto rígido = um RUN**, com VFIRST/FFIRST. O Z80 manda uma matriz por
  objeto e ordena os objetos; o Geo3D ordena as faces de cada um.
- **Céu**: faixas de HMMV na altura do horizonte. **Estrelas**: arestas de um ponto.
- **Fumaça e nuvens**: um LRMM com escala e TIMP para cada uma.
- **Fogo**: o nível de luz de cada anel vem da normal, com luz fixa no objeto.
- **Atmosfera**: anel de faces com a normal apontando para fora da Terra, então o
  dia e a noite aparecem também no horizonte.
- **Transições**: cortina, caixa e empurra são HMMM; o zoom é um LRMM da página.

## Riscos a resolver na passagem

1. **Carga das texturas.** São cerca de 2,2 MB na VRAM com as cópias de luz. Mandar tudo
   pelo Z80 leva mais de 10 s: carregar por parte, atrás do título e das cenas leves.
2. **Ignição**: é o quadro mais caro. Se passar do tempo no VDP real, cai a fumaça
   primeiro.
3. **Geo3D v2.0** ainda não está no firmware oficial nem rodou em hardware. Na v1.0
   (255 vértices) a cena precisa ser recarregada por partes.
4. Faces que cruzam o plano próximo somem: as câmeras foram escolhidas para evitar isso.
5. Não há música ainda.

## Próximas etapas

1. Aprovar roteiro, câmeras e cores nesta prévia.
2. Exportar malhas, matrizes por quadro, atlas e paletas para binário.
3. Conferir quadros no modelo bit a bit (`geo3d/sim`) contra a prévia.
4. ROM em Z80 e teste no openMSX com 4 MB; depois o cartucho.
