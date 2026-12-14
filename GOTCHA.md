# GOTCHA.md — Errori noti & regole del progetto

Raccolta degli errori incontrati nello sviluppo di **Vespera (Godot 4 + PSX)** per non ripeterli.

---

## 1. GDScript 4 — Type Inference (`:=`)
- **Errore**: `Parser Error: Cannot infer the type of "..." variable because the value doesn't have a set type.`
- **Cause ricorrenti**:
  1. **Ternari con tipi misti o `StringName` vs `String`**: `t.get_parent().name if t.get_parent() else ""` restituisce `Variant` (mix `StringName` / `String`), quindi `.to_lower()` e `:=` falliscono.
  2. **Loop su array letterali non tipizzati**: `for s in [-0.52, 0.52]: var p := ... + s` rende `s` di tipo `Variant`.
  3. **Accesso a `Dictionary` senza tipo**: `item["chiave"]` restituisce `Variant`.
- **Regola**: usare sempre tipizzazione esplicita (`var n_low: String = ...`, `for s: float in [...]`, `var v: Vector3 = ...`, `var sc: float = float(item["norm_sc"])`) ogni volta che c'è un ternario, un `StringName`, un `Dictionary` o un array letterale.

## 2. `SubViewport` (`426x240`) vs HUD (`1280x720`)
- **Errore**: bande letterbox enormi e testi sgranati al centro dello schermo.
- **Causa**: aggiungere `CanvasLayer` dentro `Main` lo inserisce nel `SubViewport` PSX (`426x240`, `stretch_shrink = 3`), quindi `64px` diventano più di metà schermo.
- **Regola**: tutto l'UI/HUD (letterbox, sottotitoli, prompt) va agganciato a `/root/Root/HUD` (risoluzione nativa `1280x720`), fuori dal `SubViewport`.

## 3. `Skeleton3D` + `AnimationPlayer`
- **Errore**: moltiplicare le rotazioni delle ossa in `_process()` (`cur * offset`) su ossa non azzerate dall'animazione accumula la rotazione 60 volte al secondo, deformando il modello.
- **Regola**: per cutscene e movimenti del personaggio, pilotare solo le clip native dell'`AnimationPlayer` (`Idle`, `Walk`, `Run`, `Jump`, `Talk`, `Wave`) oppure animare solo il nodo padre `Visual` (es. `turn_bank`), mai moltiplicare pose su `Skeleton3D` in `_process()`.

## 4. Importazione FBX (`PSX_Forest_AssetCollection_byStarkCrafts.fbx`)
- **Errore 1 (scala collider)**: scalare il `Node3D` padre con `norm_sc` (es. `0.012` per FBX in centimetri) rimpicciolisce anche i `StaticBody3D` figli a pochi millimetri.
  - **Regola**: tenere `holder.scale = Vector3.ONE`, applicare la scala normalizzata solo alla `MeshInstance3D` (`clone.transform`), e creare `CollisionShape3D` in metri reali (`1:1`).
- **Errore 2 (modelli multipli nello stesso FBX)**: usare un array unico mescola alberi (`PSX_Tree1..4`), fiori (`PSX_Lavender`, `PSX_Dandelion`) e canneti (`PSX_Reed`), rischiando fiori giganti con collider.
  - **Regola**: filtrare e separare sempre per nome del nodo/genitore e piazzare ciascuna categoria nel proprio contesto (es. `PSX_Reed` solo lungo la riva del lago, senza collider).
- **Errore 3 (pivot FBX decentrato e dimensioni giganti)**: alcuni mesh FBX (es. `PSX_Rock`) hanno il pivot decentrato in X/Z o dimensioni fuori scala (`3–5m` se la soglia è `> 4.0`). Se si sposta solo `Y`, la mesh visiva resta decentrata rispetto al `StaticBody3D` e il personaggio ci entra dentro.
  - **Regola**: normalizzare sempre rispetto a `max(size.x, size.y, size.z)` e centrare `X` e `Z` della `MeshInstance3D` con `(-cx * sc, -min_y * sy, -cz * sc)` così mesh e `CollisionShape3D` coincidono al millimetro.

## 5. Mesh rettangolari per l'acqua e livello terreno
- **Errore**: un `PlaneMesh` rettangolare grande per il lago fa spuntare angoli d'acqua sotto le pedane o nelle valli vicine.
- **Regola**: generare la mesh del lago tramite `SurfaceTool` solo dentro il perimetro organico (`lake_dist <= LAKE_RADIUS + 2.2`) e spianare altopiani dedicati in `terrain_height()` sotto santuario, rovine e belvedere per evitare compenetrazioni.

## 6. Path relativi con `../` su `res://` e `Image.load_from_file`
- **Errore**: `Error opening file '.../tiny_texture_pack_2/../psx_forest/...'` (`Failed to load image. Error 7`).
- **Causa**: `_load_pack_texture` preponeva `assets/textures/tiny_texture_pack_2/`, quindi `../psx_forest` finiva in `assets/textures/psx_forest/` invece di `assets/psx_forest/`.
- **Regola**: usare sempre helper separati `_load_res_texture("res://assets/...")` con path assoluti `res://`, mai `../`.


## 7. `visibility_range_end` e MultiMesh grandi quanto la mappa
- **Errore**: allontanandosi dal centro, tutta l'erba sparisce di colpo.
- **Causa**: la distanza di `visibility_range_end` è misurata dal nodo nel suo insieme, non da ogni istanza.
- **Regola**: dividere la vegetazione in più `MultiMeshInstance3D` per cella, ognuno posizionato al centro della propria cella.

## 8. Disposizione della mappa
- Sentieri, luoghi e confine stanno in `scripts/map_layout.gd`: modificare lì, terreno e vegetazione si adeguano.
- La capsula del giocatore non sale scalini da 10-25 cm: per pedane usare una collisione a rampa (`_add_ramp`).

## 9. Animazioni del GLB
- Il GLB non salva il loop: le clip cicliche vanno elencate in `LOOPING` (`player.gd`), altrimenti ripartono a scatti.
- Cambiando falcata o velocità, riallineare `WALK_ANIM_SPEED` / `RUN_ANIM_SPEED` per non far pattinare i piedi.
- Dopo `python generators/build_vespera.py` copiare `exports/vespera_ps1.glb` in `vespera_meadow_godot/assets/`.

## 10. Gonna e pose sedute
- La gonna ha ossa proprie (`SkirtF_*`, `SkirtB_*`): se segue le cosce, da seduta si apre a secchio.
- Nelle clip normali quelle ossa copiano le cosce; nelle pose si impostano angolo (`skirt=`) e schiacciamento (`flat_skirt`).
