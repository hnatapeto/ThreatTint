# ThreatTint

Addon pre **World of Warcraft: Forever** (Interface 16001). Farbí health bary na **default Blizzard nameplatoch** podľa toho, ako stojíš s threatom, a na targete vypíše percentá threatu.

## Čo to robí

Tri farby (dajú sa prestaviť):

| Stav | Default farba |
| --- | --- |
| Mám threat (tankujem) | červená |
| Strácam threat | žltá |
| Nemám threat | oranžová |

- Percentá threatu ako text vpravo od health baru tvojho targetu.
- Farbí len to, čo má zmysel: nepriateľské NPC v boji, keď si aj ty v boji. Hráčov, mobov tagnutých niekým iným (tap denied) a mobov mimo boja nechá na pokoji — tam zostane Blizzard farba.
- Keď prestane byť dôvod farbiť, vráti baru originálnu farbu, takže sa ti nameplaty "nezaseknú" v červenej.
- Vlastný options panel (Interface > AddOns) s color pickerom na všetky tri farby.

## Forever a skryté threat hodnoty

Vo Forever môže API vrátiť threat ako **secret value**, s ktorou sa nedá normálne počítať. ThreatTint to rieši v troch krokoch a vždy vezme prvý, ktorý v danom klientovi funguje:

1. **readable** — hodnota je čitateľná, farba sa vyberie priamo.
2. **curve** — hodnota je skrytá, farba sa získa cez `C_CurveUtil` color curve (step krivka 0-3).
3. **bool** — fallback cez `EvaluateColorValueFromBoolean`, teda len "tankujem / netankujem".

Ak ani jedno nejde, addon farbu nechá na Blizzarde (stav `unsupported`). Ktorá cesta sa práve používa, zistíš cez `/tt debug`.

## Inštalácia

Zložku `ThreatTint` skopíruj do:

```
World of Warcraft\_forever_\Interface\AddOns\
```

Výsledná cesta musí byť `...\Interface\AddOns\ThreatTint\ThreatTint.toc`.

Ak si stiahol ZIP z GitHubu, rozbalená zložka sa bude volať `ThreatTint-main` — premenuj ju na `ThreatTint`.

**Pozor:** nový addon klient načíta až pri štarte. Keď ti WoW beží, `/reload` nestačí — treba ho úplne vypnúť a znova zapnúť.

## Príkazy

| Príkaz | Čo robí |
| --- | --- |
| `/tt` (`/threattint`) | otvorí nastavenia (farby, percentá) |
| `/tt test` | nafarbí nepriateľské nameplaty testovacou farbou a napíše 100 % — na overenie, že addon žije |
| `/tt debug` | na targetnutom mobovi v boji vypíše, ktorou cestou sa farba počíta a či je threat hodnota skrytá |

## Poznámky

- Je písaný na **default Blizzard nameplaty**. S Platerom alebo iným nameplate addonom si farby prebíja ten druhý addon.
- Nastavenia sa ukladajú lokálne do `ThreatTintDB` (SavedVariables), nikam sa nič neposiela.
- Nameplaty sa prekresľujú 5x za sekundu (ticker 0,2 s) plus na hooku `CompactUnitFrame_UpdateHealthColor`.

## Licencia

MIT — pozri [LICENSE](LICENSE).
