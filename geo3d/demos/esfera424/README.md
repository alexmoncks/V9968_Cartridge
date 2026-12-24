# Esfera 424: SCREEN 7 em 512×424 com Geo3D v2.0

Uma esfera texturizada de 288 faces gira e quica numa tela de **512×424 pontos em 16
cores**, a 30 quadros por segundo. É a `sphere7` (512×212) refeita para o entrelaçado
contínuo do V9968 (FIL, bit 5 do R#20) e os 4 MB de VRAM.

| Banco da VRAM (256 KB) | Conteúdo |
|---|---|
| 0 e 1 | as duas telas de 512×424; as letras ficam embaixo da primeira (linha 512) |
| 2, 3 e 4 | seis texturas de 240×204, cada uma em 5 níveis de luz |

A troca de tela é uma escrita no R#29; o alto do R#30 escolhe onde desenhar e o baixo, a
textura. O R#30 só muda com CE = 0 e o Geo3D parado, porque o V9968 o lê a cada ponto.

```sh
./build.sh          # python3 com numpy e Pillow, z80asm 1.8
openmsx -machine C-BIOS_V9968_JP -ext geo3d -cart out/ESFERA424_98.ROM -romtype ASCII16
```

Precisa do fork do openMSX a partir do commit 2d07bfd5d: antes dele o emulador procurava o
FIL no registrador errado e mostrava a imagem esticada. ESPAÇO troca a textura, ESC recomeça.

| Medido | |
|---|---|
| openMSX | 30 quadros/s; 3 atrasos em 900 quadros, 2 deles na partida |
| RTL (Geo3D + comandos do HRA!), 2 quadros | 13,3 ms de desenho e 1,6 ms de limpeza, dos 33 disponíveis, sem contar o Z80 nem a disputa com a exibição |
| RTL × openMSX, 4 quadros | nenhum ponto diferente em 217.088 |
| Porta 88h × 98h, 4 quadros | iguais |

Nunca rodou no cartucho. Numa TV ou monitor o entrelaçado pode tremer, por isso as letras
e as estrelas têm 2 linhas de altura.

`sim/`: `trace.tcl` grava um quadro da ROM no openMSX, `rom2sys.py` o transforma em
estímulo e `tb_system_s7i.v` o desenha no RTL.
