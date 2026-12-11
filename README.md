# lidwake

Drž MacBook hore aj so **zaklapnutým vekom**, na presne zadaný čas.

## Prečo to Amphetamine nevie

Amphetamine je sandboxovaná App Store aplikácia. Jediné, čo mu macOS dovolí,
sú `IOPMAssertion` volania — a tie blokujú len **idle sleep** (uspanie po
nečinnosti). Zaklapnutie veka je iná cesta: **clamshell sleep**, ktorú zastaví
jedine `pmset disablesleep`. To vyžaduje root, a sandboxovaná appka sa tam
nedostane ani teoreticky.

Overiteľné:

```
codesign -d --entitlements - /Applications/Amphetamine.app
    com.apple.security.app-sandbox      ← sandbox
                                        ← žiadny privilegovaný helper
```

`lidwake` je tá chýbajúca root vrstva. Od verzie 1.1 drží menu bar appka aj
obrazovku zapnutú (idle sleep), takže Amphetamine už netreba.

## Inštalácia

```sh
sudo ./install.sh
```

Nainštaluje šesť vecí:

| Čo | Kam |
|---|---|
| CLI | `/usr/local/bin/lidwake` |
| Teplotný helper | `/usr/local/bin/lidwake-thermal` |
| NOPASSWD pravidlo | `/etc/sudoers.d/lidwake` |
| Watchdog daemon | `/Library/LaunchDaemons/io.github.yeshihellocode.lidwake.watchdog.plist` |
| Menu bar appka | `/Applications/LidWake.app` |
| Auto-štart | `~/Library/LaunchAgents/io.github.yeshihellocode.lidwake.menu.plist` |

## Menu bar

Po inštalácii máš vpravo hore ikonu:

| Ikona | Význam |
|---|---|
| `💤` | uspávanie je normálne aktívne |
| `☕ 1:32` | drží hore, ostáva 1 h 32 min |
| `⚠️ 1:32` | drží hore, ale notebook sa prehrieva |

Klik otvorí menu s presetmi (30 min / 1 h / 2 h / 4 h / 8 h), položkou
**Vlastný čas…** (`2h`, `90m`, `45`, `1h30m`), **Do času…** (`23:00`)
a **Vypnúť teraz**. Hlavička ukazuje zostávajúci čas aj aktuálnu teplotu.

Kým je session aktívna, appka drží IOPMAssertion
`PreventUserIdleDisplaySleep` — obrazovka nezhasne ani nenaskočí šetrič.
Platí aj pre session zapnuté z terminálu (appka číta stav každú sekundu).
Overíš cez `pmset -g assertions | grep LidWake`. Ak appku ukončíš, uspávanie
s vekom drží ďalej watchdog, ale obrazovka môže zhasnúť.

Appka sa spúšťa po prihlásení cez LaunchAgent. Je podpísaná ad-hoc (bez Apple
Developer ID), čo pre osobné použitie stačí — appku si každý postaví
lokálne z `main.swift` cez `menubar/build.sh`.

Prestavba po zmene kódu:

```sh
./menubar/build.sh && sudo ./install.sh
```

## Použitie z terminálu

```sh
lidwake 2h                 # drž hore 2 hodiny
lidwake 90m                # 90 minút
lidwake 45                 # číslo bez jednotky = minúty
lidwake 1h30m              # kombinácia
lidwake until 23:00        # do konkrétneho času
lidwake status             # koľko ešte ostáva + teplota
lidwake off                # vypni hneď
```

## Poistky

Sú presne dve. Napájanie sa **nerieši** — na batérii to beží rovnako ako na
nabíjačke.

### 1. Povinná expirácia

Nedá sa zapnúť „navždy". `disablesleep` prežíva reštart, takže raz zapnuté by
ti ostalo zapnuté donekonečna.

### 2. Teplotná ochrana

Čítame `ProcessInfo.thermalState` — oficiálne Apple API. Na Apple Silicone je
to jediná rozumná cesta; `pmset -g therm` tam vracia len
*„No thermal warning level has been recorded"*, a čítanie SMC senzorov by
znamenalo `powermetrics` alebo privátne API.

| Stav | Reakcia |
|---|---|
| `nominal` / `fair` | nič, počítadlo sa resetuje |
| `serious` | vypne po **3 po sebe idúcich** meraniach (90 s) |
| `critical` | vypne **okamžite** |

Tolerancia troch meraní je zámerná — jednorazový špic pri kompilácii alebo
exporte videa nemá zhodiť bežiacu session. Musí to byť pretrvávajúci stav.

Pri `critical` sa `lidwake` ani nedá zapnúť, kým notebook nevychladne.

### Ďalšie dve veci, ktoré watchdog robí

- **Cleanup osirelého stavu** — ak `SleepDisabled` ostane zapnutý bez
  stavového súboru (napr. po reštarte), vráti ho späť.
- **Re-assert** — ak niečo iné nastavenie zhodí, obnoví ho.

Watchdog beží každých 30 s cez `launchd`, takže všetko platí aj keď zavrieš
terminál, ukončíš menu bar appku alebo sa odhlásiš. Appka je len ovládanie,
nie zdroj pravdy.

## Log

```sh
tail -f /var/log/lidwake.log
```

## Odinštalovanie

```sh
sudo ./uninstall.sh
```

Vráti uspávanie do normálu a odstráni všetko nainštalované.
