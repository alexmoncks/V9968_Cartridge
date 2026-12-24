# Órbita: demo 3D para V9968 + Geo3D v2.0

Um foguete visto de vários ângulos, a decolagem com a câmera dando 360°, a
separação dos estágios, a órbita e a acoplagem com a ISS. 121 s, 30 quadros por
segundo, SCREEN 8 texturizado, com os 4 MB de VRAM.

Estado: **a ROM toca o filme inteiro no openMSX** (fork com V9968 de 4 MB e Geo3D
v2.0). Ainda não rodou no cartucho. Não há música.

## A ROM

`rom/export.cjs` roda a prévia sem tela e exporta malhas, atlas, letras e, para
cada quadro, a lista de operações; `rom/build.py` monta `rom/out/ORBITA_98.ROM` e
`_88.ROM` (4 MB, ASCII16); `rom/orbita.asm` é o tocador, uns 4 KB com tabelas.

```sh
npm install && npm run build
node rom/export.cjs 3,3,3,3,3,2,2,2,2,2,2   # vblanks por quadro em cada ato
python3 rom/build.py                         # precisa de z80asm 1.8
openmsx -machine C-BIOS_V9968_JP -ext geo3d -cart rom/out/ORBITA_98.ROM -romtype ASCII16
```

| Medido no openMSX | |
|---|---|
| Ritmo | atos 1-5 a 20 quadros/s, 6-11 a 30; 122 s no total |
| Fora do ritmo | 6 de 140 quadros na ignição e 15 de 600 na ISS; os seguintes recuperam |
| Carga | cerca de 4 s antes do título; o resto (2 MB) durante os atos 1 a 4 |
| ROM | 229 de 256 bancos |

**R800** (máquina de teste com C-BIOS; a ROM não troca de CPU sozinha): com o V9968 em
88h nenhum quadro sai do ritmo, porque só as portas 98h-9Bh têm espera no Turbo R; em 98h
o ganho é pequeno. A imagem é idêntica à do Z80 em 10 quadros. O filme todo a 30 quadros/s
ainda não cabe: na ignição, 178 de 210 quadros levam 3 vblanks.

`rom/sim` passa quadros do filme pelo RTL do Geo3D e pelo `vdp_command.v` do HRA!. Em 9
quadros, de 0 a 11 pontos diferentes em 54.272 contra o openMSX. Tempo de desenho no
RTL: ignição 31 ms (limite 50); pior dos quadros medidos a 30 quadros/s 16 ms (limite 33).
Falta somar o Z80 e a disputa da VRAM com a exibição, que a simulação não tem.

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
| 12, 13 | cápsula e fumaça com a paleta do espaço |
| 14, 15 | livres |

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

## O que mudou em relação à prévia

- Os atos 1 a 5 são a 20 quadros por segundo: o Z80 gasta de 10 a 15 ms mandando ordens.
- Peças que se movem juntas (estágios, nave, braços) vão num RUN só.
- A Terra usa a mesma cópia para os dois níveis de luz mais altos, para caber na ROM.
- No espaço, foguete e fumaça têm outra cópia, com a paleta de lá (bancos 12 e 13).

## Falta

1. Rodar no cartucho: precisa do firmware com Geo3D v2.0, que ainda não é o oficial.
2. Música e sons.
