# Vídeo para MSX com V9968 de 4 MB

Codificador para PC e simulador do player. **O player do MSX ainda não existe**: os tempos
abaixo são contas, com os custos do Z80 em `MACHINES` (`enc.py`), e ainda não há som.

```sh
python3 enc.py filme.mp4 filme.vd9            # 12 quadros/s; --vbl 4 = 15 quadros/s
python3 sim.py filme.vd9 --ref filme.mp4 --mp4 comparacao.mp4
python3 test.py filme.mp4                     # simulador = codificador, e tudo cabe no tempo
```

Precisa de python3 com numpy e Pillow, ffmpeg e gcc.

## Como funciona

SCREEN 8 com uma paleta de 256 cores (de 32.768) por cena, em blocos de 8×8. O V9968 copia
o quadro anterior para a página escondida e o Z80 só manda o que muda:

| Bloco | Custo no arquivo |
|---|---|
| igual ao anterior | nada |
| movido (até 24 pontos na horizontal e 16 na vertical) | 6 bytes por retângulo, HMMM |
| liso | 5 bytes por retângulo, HMMV |
| já guardado na VRAM | 7 bytes por fila, HMMM |
| novo | 64 bytes, que ficam guardados na VRAM |
| novo em meia resolução | 16 bytes, ampliado por LRMM |

Os 4 MB guardam os últimos 57.344 blocos (bancos 1 a 14) e 16.384 de meia resolução (banco 15).
Os blocos novos podem chegar **antes** de serem usados: o codificador espalha uma troca de cena
pelos quadros anteriores, que têm folga. Ele escolhe o tipo de cada bloco pelo erro na imagem
contra os ciclos de Z80 que custa.

## Formato `.vd9` (little endian)

Setor 0 (512 bytes): `V9VD1\0`, altura/8 (u8), vblanks por quadro (u8), quadros (u16), paletas (u8).
Depois a carga inicial, `u32 tamanho` + remessas, e por quadro `u16 tamanho` seguido de:

1. **remessas**: `u16 n`, cada uma `banco u8, y u16, x u8, largura u8, altura u8` e os pontos, linha a linha;
2. **paleta**: `u8`; se 1, 768 bytes (R, G, B de 0 a 31), válida a partir da exibição deste quadro;
3. **movidos**: `u16 n`, cada um `sx, sy, dx, dy, nx, ny`;
4. **lisos**: `u16 n`, cada um `dx, dy, nx, ny, cor`;
5. **guardados**: `u16 n`, em ordem de banco, cada um `banco u8, sy u16, sx, dx, dy, nx`; altura 8;
6. **meia resolução**: igual, com a origem de 4 linhas e `nx/2` colunas, ampliada 2×.

Largura 0 quer dizer 256.
