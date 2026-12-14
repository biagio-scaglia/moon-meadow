<div align="center">

# 🌙 Vespera — Distesa Lunare

**Una strega studiosa, una radura sotto la luna e tanta nostalgia PS1.**

![Godot](https://img.shields.io/badge/Godot-4.7-478cbf?logo=godotengine&logoColor=white)
![Stile](https://img.shields.io/badge/stile-PSX%20426x240-6b4fa0)
![Renderer](https://img.shields.io/badge/renderer-GL%20Compatibility-2f6f5e)

<img src="docs/media/intro.gif" alt="Lady Vespera saluta davanti al santuario del tè" width="720">

</div>

## ✨ Si muove

<div align="center">
<img src="docs/media/anim.gif" alt="Camminata, corsa, saluto ed evocazione" width="840">

`Walk` · `Run` · `Wave` · `Summon`
</div>

## 🔮 Spacca le rocce

<div align="center">
<img src="docs/media/magia.gif" alt="Il cerchio magico lancia un colpo che frantuma un masso" width="600">
</div>

Tieni premuto **F** (o il tasto destro) per aprire il cerchio magico, rilascia per lanciare.

## 🎮 Comandi

| Tasto | Azione |
|---|---|
| `W` `A` `S` `D` / frecce | Esplora |
| `Shift` | Corri |
| `Spazio` | Salta (o salta l'intro) |
| `F` / tasto destro | Cerchio magico |
| Mouse | Guarda intorno |
| `T` | Giorno / notte |
| `M` | Musica sì / no |
| `E` | Interagisci |
| `X` | Siediti per terra / alzati |
| `C` | Accovacciati / rialzati |
| `V` | Inchino |
| `Esc` | Libera o cattura il mouse |

## 🖐️ Cose da toccare

Avvicinati e premi **E**: il tè del santuario, il cristallo delle rovine, la panchina del belvedere, le candele dell'edicola, le lapidi, la porta della cripta e le zucche. Nel camposanto c'è un piccolo segreto: leggi bene.

## 👻 Ombre Erranti

Di notte tre spettri incappucciati vagano vicino alle rovine, nel bosco a ovest e nel camposanto. Se ti vedono ti inseguono: **due incantesimi** (`F`) li disperdono, oppure corri. Il loro tocco ti toglie una delle **tre lune**; finite quelle, ti risvegli nella radura. Il tè le restituisce, il santuario e il belvedere sono luoghi sicuri, e di giorno le Ombre spariscono.

## ⚔️ Il Cavaliere del Sole

Il cavaliere di Vespera aspetta al suo fianco nella radura: premi **Tab** per guidarlo, e di nuovo Tab per tornare da lei. Chi resta indietro rimane dov'è.

| Tasto | Azione |
|---|---|
| Clic sinistro / `F` | spada: tre colpi di fila, il terzo vale doppio |
| Tasto destro / `Q` | parata: un'Ombra che arriva da davanti rimbalza sulla lama |
| `Spazio`, poi clic in aria | salto e picchiata: onda d'urto che colpisce tutt'intorno e spacca le rocce |
| `Shift` | corsa |
| `V` | giuramento in ginocchio; se Vespera è vicina, lei ricambia l'inchino |

![Il cavaliere in gioco](renders/cavaliere_in_gioco.png)

## 🎼 Colonna sonora

Tre brani originali, sintetizzati da zero in Python, che sfumano l'uno nell'altro in base a dove sei.

| Brano | Dove suona | Atmosfera |
|---|---|---|
| [Carillon](vespera_meadow_godot/assets/music/carillon.wav) | intro e camposanto | carillon malinconico da horror in pixel art |
| [Valzer della luna nera](vespera_meadow_godot/assets/music/valzer_luna_nera.wav) | radura e sentieri | valzer barocco-gotico: clavicembalo, archi, organo, coro |
| [Betulla](vespera_meadow_godot/assets/music/betulla.wav) | lago e rovine | ambient sognante e un po' storto |

## 🗺️ La mappa

<div align="center">
<img src="docs/media/mappa.png" alt="Mappa dall'alto con sentieri e luoghi" width="520">
</div>

Dallo spawn partono sentieri veri, fino al **camposanto delle zucche** con la sua cripta. Le lanterne fanno da segnaletica: **azzurre** verso il lago, **viola** verso le rovine, **dorate** verso il belvedere. Una fascia di bosco chiude la radura.

Sentieri, luoghi e confine si modificano in [`map_layout.gd`](vespera_meadow_godot/scripts/map_layout.gd).

## 🚀 Avvio

Apri `vespera_meadow_godot/project.godot` con Godot 4.7 e premi **F5**.

## 🛠️ Sotto il cofano

```text
3d/
├── generators/              # Python: mesh, rig (35 ossa), 14 animazioni, atlas
├── exports/                 # GLB / OBJ / texture generati
├── web/                     # Viewer Three.js e reel 9:16
├── renders/                 # Video e PNG renderizzati
├── docs/                    # Immagini di questo README e script per rigenerarle
└── vespera_meadow_godot/    # Il gioco
```

**Rigenerare il personaggio** (serve `numpy`):

```powershell
python generators/build_vespera.py
copy exports\vespera_ps1.glb vespera_meadow_godot\assets\vespera_ps1.glb
```

**Rigenerare la musica** (serve `numpy`):

```powershell
python generators/build_ost.py
```

**Rigenerare le GIF** (serve `Pillow`):

```powershell
python docs/tools/make_media.py "C:\percorso\Godot_v4.7.2-stable_win64.exe"
```

**Viewer web:** `python -m http.server 8000`, poi `http://localhost:8000/web/preview.html` (anche `pfp.html` e `reel.html`).

Gli errori già incontrati, da non ripetere, sono in [GOTCHA.md](GOTCHA.md).

## 📦 Asset di terze parti

- **SBS – Tiny Texture Pack 2** (texture 128×128), licenza in [`License.txt`](vespera_meadow_godot/assets/textures/tiny_texture_pack_2/License.txt). Negli shader usa `filter_nearest` e `repeat_enable` per restare in stile PS1.
- **PSX Forest Asset Collection** di StarkCrafts (alberi, rocce, fiori, terreno) e i due cieli HDR `PSX_NIGHTSKY.hdr` / `DAYSKY.hdr`: **non sono nel repository** perché il pacchetto non include una licenza di ridistribuzione. Scaricali dalla pagina di StarkCrafts e mettili in `vespera_meadow_godot/assets/psx_forest/` e `vespera_meadow_godot/assets/psx_sky/` prima di aprire il progetto.
- **[KayKit Halloween Bits](https://kaylousberg.itch.io/halloween-bits)** di Kay Lousberg, CC0 (camposanto, zucche, candele).
- **Font** Cinzel, Cinzel Decorative e Alegreya, licenza SIL OFL (testi in [`assets/fonts`](vespera_meadow_godot/assets/fonts)).
