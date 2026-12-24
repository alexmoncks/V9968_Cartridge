VECTOR RAID - a side-scrolling shooter for the V9968 cartridge with geo3d
=========================================================================

The complete game (1024 KB MegaROM, ASCII16 mapper)
  VECTOR_RAID_98.ROM     V9968 at ports 98h (openMSX: the V9968 is the
                         machine's VDP), geo3d at 9Dh/9Fh
  VECTOR_RAID_88.ROM     V9968 cartridge at ports 88h (real hardware, the
                         DIP switch at 88h), geo3d at 8Dh/8Fh; the picture
                         comes out of the cartridge's HDMI port
These ROMs have no music (see "Adding music" below): the game plays its
sound effects on the PSG.

In the openMSX fork with geo3d (github.com/alexmoncks/openMSX, branch geo3d):
  openmsx -machine C-BIOS_V9968_JP -ext geo3d -cart VECTOR_RAID_98.ROM -romtype ASCII16
  (a ROM built with music: add -ext scc, or -ext moonsound for the OPL4)
  88h: openmsx -machine Panasonic_FS-A1WSX -ext HRA_V9968 -ext geo3d88
       -cart VECTOR_RAID_88.ROM -romtype ASCII16

Controls
  cursor keys or joystick 1     move the ship
  SPACE or trigger A (hold)     fire (autofire)
  M, GRAPH or trigger B         spend the highlighted slot of the power bar
  F1 or STOP                    pause; ESC while paused: back to the title
  menus                         up / down choose, left / right change a
                                value, SPACE confirms, ESC goes back
  name entry                    up / down change the letter, SPACE the next
Without a key on the title the attract mode shows the story, a demo (the
stages in turn, flown by the autopilot; any key ends it) and the high
scores.

The game
  Seven sectors, each with its own terrain on the floor and the ceiling
  (touching it destroys the ship), a mid-boss and a large 3D boss:
    1 ORBITAL FRONTIER   PICKET          GYRE WARDEN
    2 DUST RIVER         QUARRY CRAB     ORE MAW
    3 GLASS REFINERY     TRIVALVE        FURNACE HEART
    4 STORM CROWN        STORM MANTA     STORM TURBINE
    5 RIFT CANYON        TWIN BORERS     SIEGE WALKER
    6 THE FOUNDRY        MIRROR RAIDER   THE ASSEMBLER
    7 AXIOM CORE         PRISM GATE      THE AXIOM, then the escape
  Shooting a whole formation, a flashing carrier, a hive port or a
  mid-boss leaves FLUX CELLs: each one moves the cursor of the power bar
  one slot (BOOST, DROP, FORK, BEAM, DRONE, GUARD); the power button
  spends it. A rare SURGE CELL clears the screen of bullets. A boss is hurt
  only in its core (a pod, an iris, a mouth, a hub, an eye...) while it is
  open; the bosses retreat when their time runs out, the last one does
  not. After the seventh boss and the escape comes the ending, then loop 2
  (harder, every score doubled). A sector cleared without a death gives
  10,000 points. 3 lives, extra lives at 20,000 and every 50,000 points,
  3 continues (fire during the CONTINUE countdown).
  OPTIONS: difficulty, lives, continues, the restart after a death
  (checkpoint or in place), the first sector (among those reached), and a
  SOUND TEST (the music slots and the sound effects: left / right choose,
  SPACE plays).

Adding music (when the ROM is built)
  The music is added by the build, in WSL, from geo3d/game (Python and
  z80asm as for the rest of the project):
    cd geo3d/game
    bash build.sh --music title=~/music/title.mod --music stage1=~/music/s1.mid
  or with one file per slot in a folder (geo3d/game/music/ is ignored by
  git, so the files never go into the repository):
    bash build.sh --music-dir music       (music/title.mod, music/stage1.mid ...)
  The ROMs are written to geo3d/game/out/VECTOR_RAID_98.ROM and _88.ROM.
  Slots (a file named <slot>.mid, .midi or .mod):
    title      title, menus (loops)
    stage1 ... stage7   each sector (loops)
    boss       from the WARNING of bosses 1-6 (loops)
    clear      STAGE CLEAR (once)
    gameover   GAME OVER and the continue countdown (once)
    ending     the ending (loops; without it: title)
    midboss    mid-bosses (optional; without it the sector's music goes on)
    finalboss  THE AXIOM (optional; without it: boss)
    hiscore    name entry (optional; without it: title)
    escape     the escape (optional; without it: finalboss)
  Every file, MIDI or ProTracker MOD, is converted for the PSG, for the
  Konami SCC + PSG and for OPL FM + PSG (an OPL3 or the MoonSound's OPL4);
  the game plays the best chip it finds at boot. A MOD in the title,
  hiscore or ending slot also goes in as a MOD: on a MoonSound it plays
  with its own samples (uploaded into the MoonSound when that screen
  starts). --music-mod-play also plays a MOD in a sector's slot (its
  samples load with the sector; it costs frame time). Other options:
    --music-targets psg,scc,opl,mod   leave some targets out (smaller ROM)
    --music-drop                      when the music does not fit the
                                      ROM (about 650 KB are free), drop the
                                      last slots instead of failing
    --music-credit "TEXT"             the ending's music line (default:
                                      the music files' names)
  The SOUND TEST in OPTIONS plays every slot. Music you do not own, and the
  ROMs built with it, must stay out of the repository and of any release.
  A measurement build for the cartridge: bash build.sh --timing writes
  VECTOR_RAID_98_TIMING.ROM and _88_TIMING.ROM, whose HUD shows the count
  of late frames (shown for 3 blanks or more) in the place of HI.

----------------------------------------------------------------------------
Português

  VECTOR_RAID_98.ROM     o jogo completo, V9968 nas portas 98h (openMSX)
  VECTOR_RAID_88.ROM     o jogo completo, cartucho V9968 nas portas 88h
                         (hardware real, imagem pela HDMI do cartucho)
São MegaROMs de 1024 KB com mapper ASCII16. As ROMs não têm música: o
jogo toca só os efeitos sonoros no PSG.

Controles
  setas ou joystick 1           movem a nave
  ESPAÇO ou botão A (segurar)   atira (tiro automático)
  M, GRAPH ou botão B           gasta a casa marcada da barra de power-ups
  F1 ou STOP                    pausa; ESC na pausa volta ao título
  menus                         cima e baixo escolhem, esquerda e direita
                                mudam o valor, ESPAÇO confirma, ESC volta
  nome do recorde               cima e baixo mudam a letra, ESPAÇO avança
Sem tecla no título, o jogo mostra a história, uma demonstração (as fases
em sequência, com o piloto automático; qualquer tecla encerra) e os
recordes.

O jogo
  Sete setores, cada um com terreno no chão e no teto (encostar destrói a
  nave), um chefe de meio de fase e um chefe grande em 3D. Destruir uma
  formação inteira, um portador que pisca, uma colmeia ou um chefe de meio
  de fase deixa CÉLULAS FLUX: cada uma avança o cursor da barra (BOOST,
  DROP, FORK, BEAM, DRONE, GUARD) e o botão de power gasta a casa marcada.
  O chefe só sofre dano no núcleo, quando ele está aberto. Depois do sétimo
  chefe e da fuga vem o final e a segunda volta (mais difícil, pontos em
  dobro). Terminar um setor sem morrer vale 10.000 pontos. 3 vidas, vida
  extra aos 20.000 e a cada 50.000 pontos, 3 continues.
  OPTIONS: dificuldade, vidas, continues, o recomeço depois de morrer, o
  setor inicial (entre os já alcançados) e o SOUND TEST (as músicas e os
  efeitos: esquerda e direita escolhem, ESPAÇO toca).

Como pôr as músicas (no build da ROM)
  No WSL, na pasta geo3d/game:
    bash build.sh --music title=~/musicas/titulo.mod --music stage1=~/musicas/fase1.mid
  ou com um arquivo por slot numa pasta (geo3d/game/music/ fica fora do
  git, então os arquivos nunca entram no repositório):
    bash build.sh --music-dir music       (music/title.mod, music/stage1.mid ...)
  As ROMs saem em geo3d/game/out/VECTOR_RAID_98.ROM e _88.ROM. Os slots
  são: title, stage1 a stage7, boss, clear, gameover, ending e os
  opcionais midboss, finalboss, hiscore e escape (a lista completa está na
  parte em inglês). Cada arquivo, MIDI ou MOD, é convertido para PSG, SCC +
  PSG e OPL FM + PSG, e o jogo toca no melhor chip que encontra. Um MOD
  nos slots title, hiscore ou ending também entra como MOD: na MoonSound
  ele toca com os próprios samples. --music-mod-play toca também o MOD de
  uma fase (custa tempo de quadro). --music-targets, --music-drop e
  --music-credit estão explicados na parte em inglês. O SOUND TEST em
  OPTIONS toca cada slot. Músicas de terceiros, e as ROMs feitas com elas,
  não vão para o repositório nem para uma versão publicada.

============================================================================
The first release (64 KB): GEO3D_SHOOTER_98.ROM and GEO3D_SHOOTER_88.ROM
(built by geo3d/game/build64.sh)

  GEO3D_SHOOTER_98.ROM   V9968 at ports 98h (openMSX: the V9968 is the
                         machine's VDP), geo3d at 9Dh/9Fh
  GEO3D_SHOOTER_88.ROM   V9968 cartridge at ports 88h (real hardware, the
                         DIP switch at 88h), geo3d at 8Dh/8Fh; the picture
                         comes out of the cartridge's HDMI port
Both are 64 KB MegaROMs, ASCII16 mapper. They are built from geo3d/game
(build.sh). In the openMSX fork with geo3d (github.com/alexmoncks/openMSX,
branch geo3d):
  openmsx -machine C-BIOS_V9968_JP -ext geo3d -cart GEO3D_SHOOTER_98.ROM -romtype ASCII16

Controls
  cursor keys or joystick 1     move the ship
  SPACE or trigger A (hold)     fire (autofire)
  SPACE on the title            start a game
  ESC                           back to the title
Without a key for 20 seconds the title starts the attract demo (the ship
plays itself); SPACE or trigger A starts a game from it, any other key
goes back to the title.

The game
  The intro shows a starfield, then the background tile scrolls in, then
  the foreground band (parallax: it moves twice as fast). Each round has 8
  waves of darts, saucers and rocks and ends with a gunship; the next round
  is faster. 3 lives, an extra life at 20,000 points and every 50,000 after.
  The ship and the enemies are 3D models drawn by geo3d (filled, shaded
  faces), 30 frames per second. Collisions come from invisible hardware
  sprites under the ship, the shots and the enemies (the VDP's sprite
  collision flag): a frame that raised the flag gets a box test on the
  positions it showed. On a VDP that does not report invisible sprites
  (the current openMSX fork) the game tests the same boxes itself every
  frame.

----------------------------------------------------------------------------
Português

  GEO3D_SHOOTER_98.ROM   V9968 nas portas 98h (openMSX)
  GEO3D_SHOOTER_88.ROM   cartucho V9968 nas portas 88h (hardware real)
  No openMSX (fork com o geo3d), use a linha de comando mostrada acima.

Controles
  setas ou joystick 1           movem a nave
  ESPAÇO ou botão A (segurar)   atira (tiro automático)
  ESPAÇO na tela de título      começa o jogo
  ESC                           volta ao título
Depois de 20 segundos no título sem tecla, começa a demonstração (a nave
joga sozinha); ESPAÇO ou o botão A começa um jogo a partir dela, qualquer
outra tecla volta ao título.

A abertura mostra o campo de estrelas, depois entra o tile de fundo e em
seguida o tile da frente (paralaxe). A nave e os inimigos são modelos 3D
desenhados pelo geo3d, a 30 quadros por segundo; as colisões usam sprites
invisíveis (o flag de colisão do VDP).
