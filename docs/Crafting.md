# Crafting UI

Lua-only HLA-style crafting screen. The selected character’s inventory is listed, the player marks quantities with + / −, and **Craft** matches the selection against a 2DA recipe table.

## Synopsis

```lua
II_Craft_Open({
  itemType = 9,          -- optional ITEMTYPE.IDS filter (9 = potions)
  recipes  = "IICRAFT",  -- optional 2DA resref (default IICRAFT)
  title    = "Alchemy",  -- optional window title (string or strref)
})
```

`II_Craft_Open("MYCRAFT")` is shorthand for `II_Craft_Open({ recipes = "MYCRAFT" })`.

From a dialog or BCS script (EEex already provides this action):

```
EEex_LuaAction("II_Craft_Open({itemType=9,recipes='IICRAFT'})")
```

`II_Craft_Close()` pops the menu if it is open.

## Parameters

| Field | Type | Meaning |
|---|---|---|
| itemType | number or nil | If set, only inventory items with this ITM `itemType` are listed. Omit to list every carried item. |
| recipes | string | 2DA resref without extension. Default `IICRAFT`. |
| title | string or strref | Window title. Default `"Crafting"`. |
| craftLabel | string | Craft button caption. |
| cancelLabel | string | Cancel button caption. |

## Recipe 2DA

Default file: `IICRAFT.2DA` (template row 0 is ignored). Other mods can `APPEND` extra rows, or pass a different 2DA via `recipes`.

```
2DA V1.0
*
           ING1      QTY1 ING2      QTY2 ING3      QTY3 RESULT    RQTY SUCCESS SUCCESS_SND
0          *         0    *         0    *         0    *         0    *       *
1          POTN08    1    POTN52    1    *         0    POTN55    1    12345  GAM_09
```

| Column | Meaning |
|---|---|
| ING1–ING3 | Ingredient ITM resrefs (`*` / empty = unused) |
| QTY1–QTY3 | Quantity required of that ingredient |
| RESULT | Created ITM resref |
| RQTY | Stack/charges to create (default 1) |
| SUCCESS | TLK strref shown after a successful craft (`*` = built-in text) |
| SUCCESS_SND | WAV resref (≤8 chars, no extension) played on success (`*` / empty = silent) |

Up to three ingredients per row. The first matching row wins.

**Match rule:** the multiset of selected `{resref → total qty}` must **equal** the recipe. Extra or missing items fail. Failure does **not** consume items.

WeiDU example:

```
APPEND ~IICRAFT.2DA~ ~1 POTN08 1 POTN52 1 * 0 POTN55 1 12345 GAM_09~
  UNLESS ~POTN08.*POTN52.*POTN55~
```

## Behaviour notes

- Target creature: `EEex_Sprite_GetSelected()`, else portrait 0.
- Scans all `CGameSprite` equipment slots (`m_equipment.m_items`, 39 slots). One list row per occupied slot.
- Does **not** recurse into bag/container contents.
- On success, selected stacks are decremented in those slots (`DestroyItemInSlot` when a stack hits 0), then `GiveItemCreate` runs as an instant action on that sprite (full inventory still drops the result at the character’s feet).
- The window stays open after Craft so further recipes can be attempted; the list is rebuilt from current inventory.
- The menu is a separate `II_CRAFT.MENU` resource (not a `UI.MENU` edit). Reloaded on F5 UI reload.

## Requirements

- EEex + InfinityLoader
- BGEE / BG2EE **2.6.6.0 Win64**
- No other iiEngineExtensions components
- Lua bootstrap file must be an **8-character** resref: `M_IICRFT.lua` (not `M_IICRAFT.lua` — IE truncates longer names)

Console: `[iiEECraft] Crafting UI installed.`
