# Elapse — instrukcje dla agenta

Pasywny monitor ciągłej pracy na macOS. Swift 6 (`SWIFT_STRICT_CONCURRENCY: complete`),
AppKit + SwiftUI, XcodeGen, zero zależności zewnętrznych.

Produkt i architektura: `README.md`. Uzasadnienia decyzji projektowych: `docs/spec.md`.
Tu jest tylko to, czego z samego kodu nie widać.

## Elapse działa tutaj na żywo

Michał używa Elapse naprawdę, cały dzień, z `/Applications/Elapse.app`. Aplikacja, którą
edytujesz, liczy w tej chwili jego realny dzień, a `~/Library/Application Support/Elapse/`
to jego dane. Nie ma cofnięcia — przetrwanie restartu to dokładnie zadanie tego pliku.

## Po zmianie w kodzie przeładuj aplikację sam

Po zmianie w `Sources/`, która zmienia zachowanie albo wygląd, nie pytaj o pozwolenie — zrób:

```bash
make test && make install
```

Nie instaluj buildu, na którym testy nie przechodzą: to jedyna kopia Elapse, jaką Michał ma.

`make install` jest bezpieczny dla trwającej sesji — z projektu, nie ze szczęścia:

- `pkill -x Elapse` wysyła SIGTERM, a `TerminationSignals` przepuszcza go przez normalne
  zamknięcie: `applicationWillTerminate` → `appStopped` w dzienniku → synchroniczny zapis stanu.
- Ten czysty znacznik kupuje `cleanRestartWindow` (10 min) na odtworzenie sesji w locie,
  zamiast `recoveryBreak` (5 min), które dostaje zabity albo padnięty proces.
- Build Release jest prerekwizytem targetu, więc leci **przed** `pkill`. Między zabiciem
  a `open` zostaje `rm -rf` + `cp -R`, czyli kilka sekund — nie czas kompilacji.

Przez restart przechodzą: licznik bieżącej sesji, suma dzienna, najdłuższa sesja dnia.
Sam restart jest nieunikniony — to natywna aplikacja, nie ma hot reloadu.

`StateRecovery.restore` utrzyma sesję tylko przy: tym samym boocie, luce < 10 min i idle
< 5 min w chwili startu. Czyli przeładowuj, kiedy Michał jest przy maszynie — po jego
własnej prośbie o zmianę zwykle jest.

## Kiedy nie restartować

Zmiany w `docs/`, `README.md`, testach i komentarzach nie dotykają działającej apki — zostaw ją.

Sam wygląd oceniaj podglądami, które renderują prawdziwe widoki i prawdziwy model do PNG
i nie zapisują żadnego stanu:

```bash
make hud-preview       # pigułka we wszystkich stanach → Tools/out/hud.png
make settings-preview  # okno na Ustawieniach       → Tools/out/settings{,-narrow}.png
make history-preview   # okno na Historii (zmyślony wrzesień) → Tools/out/history{,-narrow}.png
make menubar-preview   # glif w menu bar           → Tools/out/menubar.png
```

## Komendy

| Komenda | Co robi |
|---|---|
| `make test` | Testy jednostkowe (XCTest host to sama apka — patrz pułapki) |
| `make install` | Release → `/Applications/Elapse.app` + restart. **Tak Michał widzi zmiany.** |
| `make run` | Debug + `ELAPSE_FAST=1`. Osobne dane, ustawienia fabryczne — *nie* pokaże jego sesji |
| `make gen` | Regeneruje `Elapse.xcodeproj` z `project.yml` |
| `make uninstall` | Usuwa apkę; login item trzeba skasować ręcznie w Ustawieniach systemu |

## Pułapki

- **`ELAPSE_FAST=1` to inna aplikacja.** Dzieli progi przez 60. `StorageLocation` trzyma ją
  w `Elapse (fast)` i w osobnej domenie preferencji, więc nie tknie realnych danych — ale
  z tego samego powodu startuje od zera i nigdy nie pokaże bieżącego dnia. Schemat „Run"
  w Xcode też ustawia `ELAPSE_FAST=1`: uruchomienie z Xcode to zawsze fast mode.
- **`recoveryBreak` i `cleanRestartWindow` są zwolnione z akceleracji.** Skrócenie ich razem
  z resztą sprawiało, że pętla deweloperska niszczyła stan, który miała ćwiczyć.
- **`project.yml` jest źródłem prawdy.** `Elapse.xcodeproj` jest generowany i gitignorowany —
  nie edytuj go; zmiany wnoś do `project.yml` i rób `make gen`.
- **Nowy język w `Localizable.xcstrings` wymaga wpisu w `knownRegions`** w `project.yml`,
  inaczej Xcode nie wkompiluje lokalizacji do bundla. Pilnuje tego `LocalizationCatalogueTests`.
- **`AppDelegate` nie buduje środowiska pod testami** (`XCTestConfigurationFilePath`): bundle
  testowy hostuje prawdziwa apka, więc inaczej `make test` wpuściłby drugą instancję do
  żywego dziennika zdarzeń.
- **`DEVELOPER_DIR` jest przypięty w `Makefile`** — Xcode stoi poza aktywnym developer dir
  na tej maszynie, `xcode-select -s` nie jest potrzebny.
- Komunikaty commitów i dokumentacja są po polsku, komentarze w kodzie po angielsku.
