# RestAttempted / DenyRest — TRIGGER.IDS 0x4113 / ACTION.IDS 489

## Synopsis

```
RestAttempted()
DenyRest()
```

`RestAttempted` is trigger **0x4113**. `DenyRest` is instant action **489**.

A player rest-button click runs the master script immediately. `RestAttempted()` is true for that pass. `DenyRest()` cancels the rest. If a script tests the trigger and does not deny, the original button handler runs, including the usual enemies, time-stop, rest-movie, and "you cannot rest" feedback. If no script tests the trigger, the click is cancelled.

## Parameters

| Name | Type | Meaning |
|------|------|---------|
| RestAttempted | trigger | No parameters. True only during the rest-button click script pass. |
| DenyRest | instant action | No parameters. Cancels the pending rest click. |

## Example

`DisplayString` takes an object and a string reference, not a literal.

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

## Requirements

- EEex + InfinityLoader
- BGEE / BG2EE **2.6.6.0 or 2.7.3.0 Win64**
- Trigger ID **0x4113**, action ID **489**

## Behaviour notes

### Which clicks are gated

The check runs when the button is pressed:

- World rest button (`CScreenWorld::OnRestButtonClick`)
- Character record (`CScreenCharacter::OnRestButtonClick`)
- Inventory, mage book, priest book, and options screen (`CScreenWizSpell::OnRestButtonClick`; these screens share that function)
- UI Lua rest call (`Infinity_OnRest`)

The click runs the master object's `ProcessAI` on the path that evaluates triggers, then runs that response's instant actions, so `DenyRest()` and a following `DisplayString()` both happen on the click.

A second click while a check is in progress is ignored.

### Left immediate

These do not raise `RestAttempted()` and cannot be cancelled with `DenyRest()`:

- Action 96 `Rest()` (`CGameSprite::Rest`: heal and rememorize one creature, no movie)
- Action 230 `RestParty()` / `RestPartyEx()`
- Sleeping in a rented room (`CScreenStore::RestParty`)
