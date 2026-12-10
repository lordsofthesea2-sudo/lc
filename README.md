# olliE / blox fruits autofarm

Luau, cliente, ejecutable desde un executor. Los módulos viven en `src/`; lo que
se pega en el executor es `dist/autofarm.lua`, generado por `build.ps1`.

## build

```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1
```

Sale `dist/autofarm.lua`. Pegar ese archivo completo en el executor, o servirlo
y cargarlo con `loadstring`.

### cargar en Delta (móvil)

Opción A, archivo local. Copiar `dist/autofarm.lua` a la carpeta `Workspace` de
Delta (se llega desde el gestor de archivos de la propia app, o por USB a la
carpeta de Delta en el almacenamiento interno). Después, en el editor:

```lua
loadstring(readfile("autofarm.lua"))()
```

Opción B, remoto. Es la cómoda en móvil, porque mover 62 KB al teléfono cada
rebuild cansa:

```lua
local ok, src = pcall(game.HttpGet, game, "https://raw.githubusercontent.com/<usuario>/<repo>/main/dist/autofarm.lua?t=" .. tick())
if not ok then return warn("[olliE] HttpGet: " .. tostring(src)) end
local chunk, err = loadstring(src)
if not chunk then return warn("[olliE] loadstring: " .. tostring(err)) end
chunk()
```

El `?t=` no es decoración: sin él el raw de GitHub sirve copias viejas varios
minutos y depuras una versión que ya cambiaste.

## controles

En cliente con teclado:

| Tecla | Acción |
|---|---|
| `INSERT` | muestra / oculta el menú |
| `F` | arranca / para el farm |
| `END` | descarga el script y limpia todo |

En móvil (Delta y cualquier executor táctil) no se bindea ninguna tecla:

| Control | Acción |
|---|---|
| botón redondo `ollE` | tap abre / cierra el panel, arrastrarlo lo reubica |
| `FARM` / `STOP` en el header | arranca / para el farm |
| `X` en el header | cierra el panel |
| `MISC` → `UNLOAD` | descarga el script y limpia todo |

El panel se dimensiona desde el viewport y se recoloca solo al rotar el
teléfono o al abrir el teclado. El botón redondo se pone verde mientras el farm
corre, así que sirve de indicador con el panel cerrado.

### notas de móvil

- Sube `tick budget` en `MOVE` si el teléfono se calienta o cae el framerate;
  0.03–0.05 es suficiente para farmear y pide la mitad de CPU que 1/60.
- Si `PRINT CAPABILITIES` en `MISC` no lista `hookmetamethod`, la captura queda
  inerte en tu executor y el remote hay que elegirlo a mano en el cycler
  `remote`.
- Las barras tienen un área de toque más alta que la barra visible; se arrastran
  con el dedo, no hace falta precisión.

## qué funciona sin ningún dato de la build

- `mode = nearest`: resuelve la carpeta de mobs escaneando `Workspace`, elige el
  más cercano vivo, se mantiene encima con `CFrame` y golpea con el `Tool`
  equipado. No necesita ni un offset ni un nombre de remote.
- hitbox expand sobre el root part del objetivo, con restauración al parar.
- plataforma invisible, zero velocity, anti-afk, menú y config JSON.

## qué está gateado y por qué

| Gate | Falta | Cómo se llena |
|---|---|---|
| `mode = quest` | `Config.quests` está vacío | añadir entradas `{ minLevel, maxLevel, mobName }` |
| accept de quest | `Config.remote.questArgs` es `nil` | capturar una aceptación real |
| nombre del remote | sin dump | capturar tráfico o elegirlo a mano en MISC |

Ninguno de esos tres para el módulo. El farm sigue en `nearest` y lo imprime
una vez en el log.

## recipe para llenar los gates

1. Cargar el script. `INSERT` → pestaña `MISC`.
2. `capture hook` **ON**.
3. En el juego, caminar hasta el NPC de quest y aceptar **una** quest a mano.
4. `RESOLVE` → el remote con más tráfico queda elegido y el log dice por qué.
5. `DUMP CAPTURE -> olliE_bf_capture.json` → el dump queda en la carpeta de
   workspace del executor y en el clipboard si el executor expone
   `setclipboard`.
6. Abrir el dump. La entrada con más `calls` trae `samples`, y cada sample trae
   el método (`FireServer` / `InvokeServer`) y los argumentos tal cual salieron.
7. En `src/config.lua`:
   - `Config.remote.explicitName` = el nombre exacto del remote.
   - `Config.remote.questArgs` = la tupla literal del sample, por ejemplo
     `{ "StartQuest", "SomeQuestId", 1 }` con los valores que viste.
   - `Config.remote.questArgSlots` = en qué índice de esa tupla va el id de
     quest y en cuál el nivel.
   - `Config.quests` = una entrada por quest, con el `mobName` exacto que
     aparece en la carpeta de mobs.
8. Rebuild, recargar, `mode = quest`.

El nivel se pone a mano en el slider `quest level`. Leerlo de la data del
jugador es un valor dependiente de la build y no hay dump para eso todavía.

## tiers de los valores

- **confirmed**: ninguno todavía. No se entregó dump.
- **derived**: los límites de plausibilidad en `Config.world` (cordura de float
  de Roblox, no una medida de este mapa).
- **unknown**: remote, tupla de quest, tabla de quests, carpeta de mobs. Los dos
  últimos se resuelven en runtime; los dos primeros necesitan la captura.
