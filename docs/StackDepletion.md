# Stack Depletion — Fix

## Synopsis

Using secondary abilities on stackable items now decrements the stack by one, instead of consuming the whole stack.

No scripting API — this is an engine behaviour fix.

## Requirements

- EEex + InfinityLoader
- BGEE / BG2EE **2.6.6.0 or 2.7.3.0 Win64**

## Behaviour notes

Source: EEex `function_names.db` (from PDB) + local `Baldur.exe` (FileVersion 2.6.6.0); Beamdog PDB + local `BaldurII.exe` (FileVersion 2.7.3.0).

Image base (preferred): `0x140000000`. Runtime addresses = module base + RVA (ASLR).

### Key symbols (BG2EE / BGEE)

| Symbol | RVA (2.6.6.0) | RVA (2.7.3.0) |
|--------|---------------|---------------|
| `CItem::GetAbility` | `0x1FB0D0` | `0x1FB330` |
| `CItem::GetMaxStackable` | `0x1FB940` | `0x1FBBA0` |
| `CItem::GetUsageCount` | `0x1FF4B0` | `0x1FF710` |
| `CItem::SetUsageCount` | `0x2004B0` | `0x200710` |
| `CGameSprite::UseItem` | `0x3BA8C0` | `0x3BAF00` |
| `CGameSprite::UseItemPoint` | `0x3BB9C0` | `0x3BC000` |
| `CMessageUseItemCharges::Run` | `0x218EA0` | `0x219100` |

InfinityLoader already patterns `CItem::GetAbility` (`7535488B4B08`, `ADD -40`). Offsets from that label (the same in both builds):

| Target | Offset from `CItem::GetAbility` |
|--------|----------------------------------|
| `GetMaxStackable` | `+0x870` |
| `GetUsageCount` | `+0x43E0` |
| `SetUsageCount` | `+0x53E0` |

IWDEE 2.6.6.0 uses different RVAs — not supported by this mod’s offset table.

### `CItem` usage fields (x64)

| Offset | Field |
|--------|-------|
| `0x18` | `m_nAbilities` |
| `0x1C` | `m_useCount1` (ability 0 / stack for stackables) |
| `0x1E` | `m_useCount2` (ability 1) |
| `0x20` | `m_useCount3` (ability 2) |

`Item_Header_st.maxStackable` @ `0x38`. Ability `maxUsageCount` @ header `0x22`, depletion @ `0x24`.

### Bug mechanism

`CItem::GetUsageCount` / `SetUsageCount`:

- Ability **0** + `GetMaxStackable() > 1` → read/write **`m_useCount1`** (stack).
- Ability **1 / 2** → always read/write **`m_useCount2` / `m_useCount3`**, ignoring max stack.

`CGameSprite::UseItem` depletes with:

```text
count = GetUsageCount(item, abilityIndex)
SetUsageCount(item, abilityIndex, count - 1)
```

Primary (ability 0) on a potion stack therefore decrements the stack. Secondary abilities decrement a separate charge field (often `1`); hitting zero triggers vanish and the **whole stack** disappears.

Call sites that hit this path include `UseItem` (`0x3BB8E9`), `UseItemPoint` (`0x3BC3C9`), and `CMessageUseItemCharges::Run` (`0x218F43`). Those are 2.6.6.0 RVAs; in 2.7.3.0 they are `0x3BBF29`, `0x3BCA09`, and `0x2191A3`.

### Hook site

Entry of `GetUsageCount` and `SetUsageCount`: if `nAbility > 0` and `GetMaxStackable(this) > 1`, force `nAbility = 0` so secondary uses share the stack counter (IESDP stack-depletion rule).

Console: `[iiEEexStackFix] Stackable secondary-ability deplete fix installed.`
