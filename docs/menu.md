# The Last Beacon

Run `make menu` from a Bamboo checkout. Your job is to carry a flame to
Cinder Peak. Each crossing calls for a different mix of equipment.

![Embertrail title menu beside the lake at moonrise](assets/menu-title.png)

## Controls

The footer follows the last device you used. The gamepad column uses Xbox
labels. You can also click cards, buttons and settings with the mouse.
These are the default assignments.

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Move focus or adjust a setting | Arrow keys | D-pad or left stick |
| Select or inspect | Enter or Space | A (bottom) |
| Go back or cancel | Esc | B (right) |
| Open or close Inventory | I | Y (top) |
| Previous or next gear category | Q or E | LB or RB |
| Pause or resume on the trail | P | Menu / Start |

## Remap controls

Open **Settings → Controls** from the title or Pause. Select a keyboard
or gamepad binding, then press the new key or button. For example, select
**Inventory** in the gamepad column and press **X**. Return to the trail
to see the new prompt. The keyboard shortcut stays the same.

![Gamepad Inventory changed to X and the keyboard shortcuts for Inventory and Pause swapped](assets/menu-controls.png)

You can change Inventory, Pause and both filter shortcuts on either
device. Bell Island also lets you change all four movement keys. The
arrows, D-pad, stick and menu controls stay available. If the new input
already has an assignment, review both changes and choose **Swap** or
**Cancel**. Cancel has focus first.

| While listening | Keyboard | Gamepad |
| --- | --- | --- |
| Assign | Letters, digits, F1–F12, Home, End, Page Up, Page Down, Insert or Delete | X, Y, LB, RB or Menu |
| Cancel | Esc | B |
| Restore one binding | Backspace | A |

You can also click **Use default**. Choose **Restore all** to reset both
devices after confirmation. Changes apply across both journeys and save
automatically. Older profiles start with the default bindings.

## Choose a journey

**Continue** starts at Pinewatch the first time. **Choose save** previews
the current checkpoint and gear for each slot. Slot two starts at Silver
Ford. Slot three is empty. Choose it to start a fresh journey.

![Three save cards showing two checkpoints and an empty slot](assets/menu-saves.png)

**Restart journey** resets the current journey after confirmation. You
can return to the title and switch slots at any time from Pause.

## Autosave

Crossings, equipment changes, island discoveries and settings save
automatically. Close the window, launch `make menu` and choose **Continue**
to return to the last trail slot you played. Launch `make island` to resume
Bell Island at the center of the path with your equipment and progress.

Both commands use `~/.local/share/ocotillo-bamboo/embertrail.scm`. If you
set `XDG_DATA_HOME`, it replaces `~/.local/share`. To try a separate profile,
run `BAMBOO_SAVE_FILE=/tmp/another-trail.scm make menu`. Use the same file
with `make island` to share that profile. The first change creates the file.

If a write fails, fix the cause shown in the terminal, then open
**Choose save** to retry. If two windows save to the same file, the older
copy stops saving when it detects a change. Reopen the game to load the
newer progress. If the file is unreadable or uses an unknown version,
the game starts with defaults and disables autosave. Keep the original
file for recovery and set `BAMBOO_SAVE_FILE` to a new path to start over.

## Light the beacon

1. Choose **Continue**, then **Cross the pass**. Your starter gear already
   gives you the required 8 Defense.
2. Open **Inventory** and select the **Willow bow**. Compare the new stats
   with your current ones. The dialog starts on **Cancel**. Move right to
   **Equip** and confirm. Go back to the trail and **Ford the river** with
   9 Agility.
3. Open Inventory again. Press **Q** or **LB** once to go from **All gear**
   to **Charms**. Equip the **Sun shard** to reach 8 Attack. Return to the
   trail and choose **Light the beacon**.

![Inventory with gear cards and a comparison of the current and proposed stats](assets/menu-inventory.png)

![The beacon shining over the valley after the last crossing](assets/menu-victory.png)

## Bell Island

Choose **Explore Bell Island** or start directly with `make island`. This
short 3D journey has its own equipment and checkpoints.
During the crossing, **Esc**, **B** or **Cancel crossing** returns to
the title. After arrival, use Pause to return without disturbing any of
the trail saves. Reduced motion skips the fade.

Listen for the wind to fade into waves. The keeper's footsteps follow
distance traveled and the chest and bell play from their positions on
the island. Pause lowers the world mix while the Settings preview keeps
its usual level. See the [mixer walkthrough](audio.md).

![The keeper on a path between a treasure chest and a bell tower](assets/menu-island.png)

1. Hold **Left** on the D-pad or stick, or use the arrow keys or **WASD**.
   Walk toward the chest until the label turns gold.
2. Press **A** or **Enter** to open it. Open Inventory with **Y** or **I**.
   Inspect the Willow bow, move right to **Equip** and confirm.
3. Back out with **B** or **Esc**. The keeper now carries the bow.
   Walk right to the tower and interact again to ring the bell.
4. Interact once more to return to the title. To play again, choose
   **Restart journey** in the island's Pause menu.

![The open chest and the keeper ringing the east bell](assets/menu-bell.png)

## Try pausing

Watch the ripples on the lake and press **P**. The water stops while
fireflies keep drifting over the menu. Open **Settings**, switch the sky
to Sunset and turn on **Reduce motion**. Adjust **Sound volume** and
choose **Play test sound** to hear the level. If the stick takes too much
travel to move focus, try **High** sensitivity. Back out of Settings and
focus returns to the same button in Pause.

## Follow the code

Start at `setup!` in [menu.scm](https://github.com/vidjuheffex/ocotillo-bamboo/blob/main/demos/menu.scm).
It mounts the scenery and a [navigator](navigation.md) with one shared
dialog layer. `open!` pushes a screen and `back!` restores the previous
group, including its focus. A confirmation dialog temporarily takes focus
through an [overlay](controls.md#overlays-and-focus-scopes).

`prepare-pack!` [prepares Inventory](navigation.md#prepare-a-screen-during-loading)
during startup. The four checkpoint captions share one set of gear
totals. The two prompt strips use the keyboard and gamepad bindings.
Changing checkpoint or input device switches which labels are visible.
Changing equipment or picking up the bow on Bell Island refreshes the
gear comparison.

Only the trail and island screens run simulation updates. The lake uses
`on-update!`, so pausing stops it. The fireflies use `on-frame-sync!`
and keep moving until you disable them or reduce motion. Both callbacks
move existing nodes. The scenery textures come from `demos/menu-art.scm`.

`demos/menu-journey.scm` holds the checkpoint rules. Trying on gear
produces a new journey value. Confirming an equipment change writes that
value to the active slot. The rules can run in a test without a window.

`demos/menu-controls.scm` uses [capture and swap](actions.md#capture-edit-and-save)
to edit the first binding for each action. `demos/menu-input.scm` checks
saved assignments against a temporary action map before applying them.
An incompatible control layout falls back to defaults and keeps the
rest of the profile playable.

`demos/menu-profile.scm` turns the slots, island, settings and bindings into one
versioned Scheme datum. Reactive's `define-mutation` with `snapshot`
keeps the newest change during a write. An Ocotillo worker compares the
previous snapshot with the file under a short-lived lock and replaces
it atomically. The game processes completions on the scene thread even
while paused, and drains pending writes when the window closes.
If a forced exit leaves an empty `embertrail.scm.lock` directory, close
all demo windows before removing that empty directory.

The [scene director](transitions.md) starts preparing the island when
you choose Explore. Back at the title the camera is restored, the child
scene is disposed and the two ambient streams can finish crossfading.

In [island.scm](https://github.com/vidjuheffex/ocotillo-bamboo/blob/main/demos/island.scm),
`travel-frame!` reads movement while the walking input context is active.
The camera follows the keeper. `position-hint!` projects the chest or bell
onto the HUD after the camera moves. An isolated worker runs the painters
from `demos/island-art.scm`. The four shore batches in `demos/bell_mesh.sld`
combine into a single mesh. Each moving part has its own transform.

`demos/menu-audio.scm` connects the master volume, pause fade, ambient
streams and island effects. The five mono WAVs in `demos/audio/` come
from `tools/make-island-audio.scm`. Regenerate them from the checkout
root with `uv run --locked ocotillo tools/make-island-audio.scm`.

Run `make check-menu` for the scripted walkthrough in `demos/menu-tour.scm`.
It writes fourteen screenshots to `dist/menu-*.png` and checks that
remapped inputs and progress survive a second launch with a temporary
profile. Tours and benchmarks leave your
profile untouched. To measure navigation,
run the [menu benchmarks](benchmarks.md#the-last-beacon).
