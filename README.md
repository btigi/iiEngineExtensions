## BG1
| Component                           | 2.6 | 2.7 |
|------------------------------------|:----:|-----|
| 1 - Stackable secondary abilities   |     |  
| 2 - Action: CentreCameraOn          |     |  
| 3 - Record: party area visit path   | ✔  |  ✔
| 4 - Action: SetStoreFlag            | ✔  |  ✔
| 5 - Action: SetStoreRooms           | ✔  |  x (updates STO but not display)
| 6 - Action: StoreDrinks             | ✔  |  ✔
| 7 - Action: StoreLore               |  x  |  ✔
| 8 - Action: RoomPrice               |  ✔ |  ✔
| 9 - Trigger: StolenItemTrigger      |  ✔ |  ✔
| 10 - Action: StoreCures             |  ✔ |  ✔
| 11 - Trigger: StoreHasItem          |  ✔ |  ✔
| 12 - UI: Crafting                   |  ✔ |  ✔
| 13 - Feature: Cancellable rest      |  x |  x (prevents normal rest)


## BG2
| Component                           | 2.6 | 2.7 |
|------------------------------------|:----:|-----|
| 1 - Stackable secondary abilities   |     |  
| 2 - Action: CentreCameraOn          |     |  
| 3 - Record: party area visit path   |  ✔  |  ✔
| 4 - Action: SetStoreFlag            |  ✔  |  ✔
| 5 - Action: SetStoreRooms           |  ✔  |  ✔
| 6 - Action: StoreDrinks             |  ✔  |  ✔
| 7 - Action: StoreLore               |  ✔  |  ✔
| 8 - Action: RoomPrice               |  ✔  |  ✔
| 9 - Trigger: StolenItemTrigger      |  ✔  |  ✔
| 10 - Action: StoreCures             |  ✔  |  ✔
| 11 - Trigger: StoreHasItem          |  ✔  |  ✔
| 12 - UI: Crafting                   |  ✔  |  ✔
| 13 - Feature: Cancellable rest      |  x  |  x (prevents normal rest)


# iiEngineExtensions

iiEngineExtensions is a Weidu mod for Baldur's Gate Enhanced Edition and Baldur's Gate 2 Enhanced Edition, built on top of EEex, providing a couple of engine extensions.

Note: The creation of this mod relied heavily on AI.
    
## Requirements

- Baldur's Gate: EE 2.6.6.0 or 2.7.3.0 (Win64)
- Baldur's Gate II: EE 2.6.6.0 or 2.7.3.0 (Win64)
- [EEex](https://github.com/Bubb13/EEex)

## Install

1. Install EEex and confirm the game starts with InfinityLoader
2. Copy this package into the game directory (so the `iiEngineExtensions` folder sits next to `Baldur.exe` / `BaldurII.exe`)
3. Run `setup-iiEngineExtensions.exe`
4. Start the game with InfinityLoader

## Components

### 1 - Fix: stackable secondary abilities deplete one from stack

Using secondary abilities on stackable items now decrement the stack by one, instead of consuming the whole stack.

Console: `[iiEEexStackFix] Stackable secondary-ability deplete fix installed.`

Details: [docs/StackDepletion.md](docs/StackDepletion.md)


### 2 - Action: CentreCameraOn

Centres the camera on a global object, switching the visible area when the object is on another map.

Adds scripting action:

```
480 CentreCameraOn(O:Object*)
```

Example usage:

```
IF
  Global("iiDemo","GLOBAL",1)
THEN
  RESPONSE #100
    SetGlobal("iiDemo","GLOBAL",2)
    MakeGlobal("my_beacon")
    MoveGlobalObject(Player1, "my_beacon")
    CentreCameraOn("my_beacon")
END
```

Console: `[iiEEexCam] CentreCameraOn (action 480) installed.`

Details: [docs/CentreCameraOn.md](docs/CentreCameraOn.md)


### 3 - Record: party area visit path

When portrait 0 enteres a n area append the area resref to GLOBAL variables (`II_PATH_LEN`, `II_PATH_0`...). Intended to be used in post-game analysis to track where the party travelled.

Console: `[iiEEexPath] Area visit path tracker installed (II_PATH_* globals).`

Details: [docs/AreaVisitPath.md](docs/AreaVisitPath.md)


### 4 - Action: SetStoreFlag

Sets or clears a bit in a store's header flags (e.g. disable drink sales with bit 6 / `DRINKS`), updating the buttons displayed for those services.
Note: the engine allows four buttons; if more services are enabled, **Drinks** is omitted first, then **Cures**.

Adds scripting action:

```
481 SetStoreFlag(S:Store*,I:Flag*Stoflag,I:SetReset*Boolean)
```

Example usage:

```
IF
  Global("iiDemo","GLOBAL",3)
THEN
  RESPONSE #100
    SetGlobal("iiDemo","GLOBAL",4)
    SetStoreFlag("INN2616",DRINKS,FALSE)
    SetStoreFlag("BERNARD",CURES,TRUE)
    SetStoreFlag("TEM4802",DONATE,TRUE)
END
```

Console: `[iiEESetStoreFlag] SetStoreFlag (action 481) installed.`

Details: [docs/SetStoreFlag.md](docs/SetStoreFlag.md)


### 5 - Action: SetStoreRooms

Sets or clears a bit in a store's room flags dword (`STO` offset `0x005c`, e.g. disable royal rooms with bit 3 / `ROYAL`).

Adds scripting action:

```
482 SetStoreRooms(S:Store*,I:Room*Storeroom,I:SetReset*Boolean)
```

Example uage:

```
IF
  Global("iiDemo","GLOBAL",5)
THEN
  RESPONSE #100
    SetGlobal("iiDemo","GLOBAL",6)
    SetStoreRooms("INN2616",ROYAL,FALSE)
END
```

Details: [docs/SetStoreRooms.md](docs/SetStoreRooms.md)

Console: `[iiEESetStoreRooms] SetStoreRooms (action 482) installed.`

### 6 - Action: StoreDrinks

Adds or removes a drink entry in a store (rumour DLG, name strref, alcohol strength, price).

Adds scripting actions:

```
483 AddStoreDrink(S:Store*,I:NameStrRef*,S:Rumour*,I:Alcohol*,I:Price*)
484 RemoveStoreDrink(S:Store*,I:NameStrRef*)
```

Example usage:

```
IF
  Global("iiDemo","GLOBAL",7)
THEN
  RESPONSE #100
    SetGlobal("iiDemo","GLOBAL",8)
    AddStoreDrink("INN2616",4098,"RUUMDR01",10,2)
    RemoveStoreDrink("INN2616",4098)
END
```

Console: `[iiEEStoreDrinks] AddStoreDrink (483) / RemoveStoreDrink (484) installed.`

Details: [docs/StoreDrinks.md](docs/StoreDrinks.md)

### 7 - Action: StoreLore

Sets a store's lore value and marshals the STO so the change persists in save games.

Adds scripting action:

```
485 SetStoreLore(S:Store*,I:Lore*)
```

Example uage:

```
IF
  Global("iiDemo","GLOBAL",9)
THEN
  RESPONSE #100
    SetGlobal("iiDemo","GLOBAL",10)
    SetStoreLore("INN2616",100)
END
```

Console: `[iiEESetStoreLore] SetStoreLore (action 485) installed.`

Details: [docs/SetStoreLore.md](docs/SetStoreLore.md)


### 8 - Action: RoomPrice

Sets a store room rental price (`PEASANT` / `MERCHANT` / `NOBLE` / `ROYAL` via `STOREROOM.IDS`).

Adds scripting action:

```
486 SetRoomPrice(S:Store*,I:Room*Storeroom,I:Price*)
```

Usage example:

```
IF
  Global("iiDemo","GLOBAL",11)
THEN
  RESPONSE #100
    SetGlobal("iiDemo","GLOBAL",12)
    SetRoomPrice("BERNARD",PEASANT,1)
    SetRoomPrice("BERNARD",ROYAL,50)
END
```

Console: `[iiEESetRoomPrice] SetRoomPrice (action 486) installed.`

Details: [docs/SetRoomPrice.md](docs/SetRoomPrice.md)


### 9 - Trigger: StolenItemTrigger

Returns true if the object is carrying any inventory item marked Stolen.

Adds scripting trigger:

```
0x4111 HasStolenItem(O:Object*)
```

Usage example:

```
IF
  HasStolenItem(Player1)
THEN
  RESPONSE #100
    DisplayStringHead(Player1,1)
END
```

Console: `[iiEEHasStolenItem] HasStolenItem (trigger 0x4111) installed.`

Details: [docs/HasStolenItem.md](docs/HasStolenItem.md)


### 10 - Action: StoreCures

Adds or removes a temple cure (SPL + price) on a store.

Adds scripting actions:

```
487 AddStoreCure(S:Store*,S:Spell*,I:Price*)
488 RemoveStoreCure(S:Store*,S:Spell*)
```

Usage example:

```
IF
  Global("iiDemo","GLOBAL",13)
THEN
  RESPONSE #100
    SetGlobal("iiDemo","GLOBAL",14)
    AddStoreCure("TEMPLE1","SPPR103",50)
    RemoveStoreCure("TEMPLE1","SPPR103")
END
```

Console: `[iiEEStoreCures] AddStoreCure (487) / RemoveStoreCure (488) installed.`

Details: [docs/StoreCures.md](docs/StoreCures.md)


### 11 - Trigger: StoreHasItem

Returns true if the specified store contains the specified item for sale.

Adds scripting trigger:

```
0x4112 StoreHasItem(S:Store*,S:Item*)
```

Usage example:

```
IF
  StoreHasItem("RIBALD","SW2H01")
THEN
  RESPONSE #100
    DisplayStringHead(Player1,1)
END
```

Console: `[iiEEStoreHasItem] StoreHasItem (trigger 0x4112) installed.`

Details: [docs/StoreHasItem.md](docs/StoreHasItem.md)


### 12 - UI: Crafting

Adds a crafting UI based on the HLA-style screen.

The crafting UI lists the selected character’s inventory (optionally filtered by item type), with + / − per stack.

**Craft** matches the selection against `IICRAFT.2DA` (or another 2DA), consumes the ingredients, and `GiveItemCreate`s the result.

The screen can be opened by LUA:
```lua
II_Craft_Open({ itemType = 9, recipes = "IICRAFT" })
```

Example usage from a script:

```
IF
  Global("iiDemo","GLOBAL",15)
THEN
  RESPONSE #100
    SetGlobal("iiDemo","GLOBAL",16)
    EEex_Lua("II_Craft_Open({itemType=9,recipes='IICRAFT'})")
END
```

Console: `[iiEECraft] Crafting UI installed.`

Details: [docs/Crafting.md](docs/Crafting.md)

Also available as the standalone **iiCrafting** mod (same override files). Install only one of the two.


### 13 - Feature: Cancellable rest

Allows the clicking of the rest button to be intercepted by script and optionally denied
Action 96 `Rest()`, `RestParty()`, and inn-room rests are not handled so as not to interfere with in-game functions.

Adds scripting trigger and instant action:

```
0x4113 RestAttempted()
489 DenyRest()
```

Usage example:

```
IF
  RestAttempted()
  !PartyHasItem("CampSupplies")
THEN
  RESPONSE #100
    DenyRest()
    DisplayString(Player1,12345)
END
```

Console: `[iiEERestAttempt] RestAttempted (trigger 0x4113) / DenyRest (action 489) installed.`

Details: [docs/RestAttempted.md](docs/RestAttempted.md)


## Credit

- Bubb for EEex
- Beamdog for public EE debug symbols
- All contributors to the IESDP