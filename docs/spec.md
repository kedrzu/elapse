# Dwell — specyfikacja produktowa

Dokument źródłowy: ustalenia z 2026-09-17. README jest streszczeniem; tutaj żyje uzasadnienie decyzji.

## 1. Problem

Wcześniejszy tryb: Pomodoro 45/5 na fizycznym Mini Timerze. Działało jako profilaktyka
wielogodzinnego zasiedzenia, ale przestało pasować do nieregularnej, agentowej pracy:

- praca bywa przerwana po 30 minutach i po powrocie zostaje bezsensowne „15 minut do końca cyklu”,
- ręczne pause/resume to friction, którego nikt nie utrzyma przez cały dzień,
- większość aplikacji z tej kategorii wymaga administracji (projekty, kategorie, potwierdzenia),
- nie ma potrzeby skrupulatnego śledzenia **nad czym** idzie praca.

Realna potrzeba:

> „Chcę wiedzieć, jak długo aktywnie siedzę przy komputerze bez porządnej przerwy, i chcę dostać
> subtelny feedback, kiedy zaczynam siedzieć za długo.”

## 2. Cel

Automatyczny, pasywny monitor długości ciągłego korzystania z komputera, który subtelnie pojawia się
wtedy, kiedy użytkownik zaczyna siedzieć za długo. Nie wymusza przerwy — przywraca świadomość czasu.

**Kryterium sukcesu**: cały dzień użycia bez ani jednej świadomej interakcji z interfejsem.

## 3. Model aktywności

Źródło prawdy: systemowy idle time macOS (`hs.host.idleTime()` w prototypie; HID/Quartz w wersji
natywnej). Bez event tapa rejestrującego zdarzenia.

```
idle < IDLE_PAUSE_THRESHOLD        → ACTIVE       continuousWorkTime rośnie
IDLE_PAUSE ≤ idle < REAL_BREAK     → SHORT_IDLE   licznik stoi, sesja trwa
idle ≥ REAL_BREAK_THRESHOLD        → REAL_BREAK   continuousWorkTime = 0, HUD znika
pierwszy input po REAL_BREAK       → nowa sesja od zera, automatycznie
```

Progi konfigurowalne. Domyślnie 120 s i 300 s.

**Dlaczego dwa progi**: 2 minuty bez klawiatury to często czytanie dokumentu — uznanie tego za przerwę
psułoby pomiar. 5+ minut ciszy to sensowne przybliżenie odejścia od komputera.

**Liczenie czasu**: `delta = now - lastTick`, doliczane tylko w stanie `ACTIVE`. Nigdy `+1` na tick —
timer bywa throttlowany, a system uśpiony.

Stan aplikacji: `continuousWorkSeconds`, `lastTick`, `isInRealBreak`, `todayActiveSeconds`.

## 4. HUD

MVP:

```
continuousWorkTime < HUD_SHOW_THRESHOLD  → ukryty
continuousWorkTime ≥ HUD_SHOW_THRESHOLD  → widoczny, licznik rośnie dalej
```

Format: `45:00`, `52:13`, `1:04:37` (albo skrócony `52m`, jeśli sekundy rozpraszają).

Wymagania: always-on-top, mały, półprzezroczysty, bez ramki lub z bardzo lekkim tłem, click-through,
nie przejmuje focusu, zero wymaganej interakcji, nie zasłania istotnej części interfejsu, w miarę
możliwości widoczny nad fullscreenem. Pozycja: prawy górny lub prawy dolny róg + offset.

Progresja intensywności (po MVP): 40–45 min bardzo subtelny → 45–60 normalny →
60–75 większa opacity / mocniejszy font → >75 dodatkowo krótka, delikatna animacja.

**Zakazane**: fullscreen overlay, okna modalne, wymuszony countdown przerwy, „Skip break”,
blokowanie inputu, konieczność kliknięcia czegokolwiek, poleganie na menu barze (bywa ukryty).

## 5. Dane i prywatność

MVP nie wymaga statystyk. Opcjonalnie lokalnie: `todayActiveTime`, `longestContinuousSession`,
`numberOfBreaks`; minimalny widok typu `47m / today 4h12`.

Nie logujemy klawiszy, nie zapisujemy treści, nie robimy screenshotów, nie zbieramy aktywności
per aplikacja. Bez konta, chmury i backendu.

## 6. Implementacja

### Wariant A — Hammerspoon (prototyp)

```lua
IDLE_PAUSE_THRESHOLD = 120
REAL_BREAK_THRESHOLD = 300
HUD_SHOW_THRESHOLD   = 2700
UPDATE_INTERVAL      = 1
```

`hs.canvas` jako floating, click-through, bez focusu; aktualizacja raz na sekundę; konfiguracja
stałymi na górze skryptu.

### Wariant B — natywna app (Swift/SwiftUI/AppKit)

Jeśli prototyp się obroni: accessory app bez ikony w Docku (lub opcjonalna), autostart przy logowaniu,
borderless `NSPanel` z `canBecomeKey = false` i `ignoresMouseEvents = true`, panel nad zwykłymi oknami,
poprawna obsługa Spaces/fullscreen, bardzo niskie zużycie CPU. Idle time przez HID/Quartz.

## 7. Konfiguracja MVP

| Ustawienie | Domyślnie |
|------------|-----------|
| Show reminder after | 45 min |
| Pause counting after idle | 2 min |
| Reset after idle | 5 min |
| HUD corner | top-right |
| HUD opacity | 70% |
| Launch at login | yes |

Opcjonalnie: font size, corner offset, show seconds, show today's total.

## 8. Scenariusz referencyjny

| Godzina | Co się dzieje |
|---------|---------------|
| 08:30 | start pracy, HUD ukryty |
| 09:15 | `45:00` — HUD pojawia się sam |
| 09:22 | `52:00` — praca trwa, użytkownik nic nie klika |
| 09:25 | odejście od komputera |
| 09:27 | po 2 min idle licznik przestaje rosnąć (sesja wciąż żyje) |
| 09:30 | 5 min idle — reset licznika, HUD znika |
| 09:34 | powrót; pierwszy input startuje nową sesję od zera |

## 9. Poza zakresem v1

Klasyfikacja „work / personal” wg aplikacji na pierwszym planie:

```
work:     Claude, Terminal, VS Code, Xcode, Cursor, Slack, Linear
non-work: Lightroom, Photos, Chess, Steam
```

Przeglądarka wymagałaby klasyfikacji domen. Do rozważenia dopiero, gdyby okazało się wyjątkowo proste —
użytkownik uznał to za funkcję poboczną wobec głównego celu.
