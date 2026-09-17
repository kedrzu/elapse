# Dwell

Pasywny monitor ciągłego siedzenia przy Macu. Liczy, jak długo pracujesz **bez porządnej przerwy**,
i po przekroczeniu progu pokazuje mały, półprzezroczysty HUD w rogu ekranu:

```
╭─────────╮
│  47:18  │
╰─────────╯
```

Licznik dalej rośnie. Nic nie miga, nic nie blokuje ekranu, nic nie trzeba kliknąć.

## Zasada naczelna

**Zero ręcznej obsługi w normalnym użyciu.** Kryterium sukcesu: da się używać Dwell przez cały dzień
i nie wykonać ani jednej świadomej czynności w jego interfejsie.

Nie ma: Start/Stop, projektów, tagów, timesheetów, potwierdzania przerw, „Skip break”, okien modalnych,
wymuszonego countdownu. Menu bar nie jest nośnikiem informacji (bywa ukryty na dużym monitorze).

## Czym Dwell **nie** jest

- nie jest Pomodoro (sztywne cykle nie znoszą nieregularnego trybu pracy),
- nie jest time trackerem (nie interesuje go, **nad czym** pracujesz),
- nie jest aplikacją do zarządzania produktywnością.

Jedyny cel: **przywrócenie świadomości upływu czasu**, kiedy zaczynasz siedzieć za długo.

## Model aktywności

Źródłem prawdy jest systemowy idle time macOS (czas od ostatniego inputu) — bez event tapów,
bez logowania klawiszy.

| Idle | Stan | Efekt |
|------|------|-------|
| `< 2 min` | `ACTIVE` | `continuousWorkTime` rośnie |
| `2–5 min` | `SHORT_IDLE` | licznik stoi, sesja **nie** jest resetowana |
| `>= 5 min` | `REAL_BREAK` | `continuousWorkTime = 0`, HUD znika |
| pierwszy input po przerwie | — | nowa sesja startuje sama, od zera |

Rozdzielenie 2/5 min jest celowe: dwie minuty czytania dokumentu to nie przerwa, pięć minut ciszy to
sensowne przybliżenie odejścia od biurka.

Czas liczony jest z różnicy timestampów (`delta = now - lastTick`), nie przez `+1` na tick — timery
i tak bywają throttlowane, a Mac bywa uśpiony.

## HUD

- widoczny dopiero po przekroczeniu progu (domyślnie 45 min),
- always-on-top, click-through, nigdy nie przejmuje focusu,
- mały, półprzezroczysty, typograficzny, macOS-native, bez alarmowych kolorów,
- róg ekranu do wyboru + offset,
- docelowo także nad aplikacjami fullscreen.

Możliwa progresja intensywności (po MVP): 40–45 min bardzo subtelny → 45–60 normalny →
60–75 mocniejszy → >75 krótka, delikatna animacja.

## Konfiguracja (MVP)

| Ustawienie | Domyślnie |
|------------|-----------|
| Pokaż HUD po | 45 min |
| Wstrzymaj licznik po idle | 2 min |
| Reset sesji po idle | 5 min |
| Róg HUD | prawy górny |
| Opacity | 70% |
| Start przy logowaniu | tak |

Opcjonalnie: rozmiar fontu, offset od rogu, sekundy on/off, dzisiejsza suma on/off.

## Dane

MVP nie potrzebuje statystyk. Lokalnie (i wyłącznie lokalnie) można trzymać:
`todayActiveTime`, `longestContinuousSession`, `numberOfBreaks`.

**Prywatność**: żadnego keyloggingu, żadnych treści, żadnych screenshotów, żadnej aktywności
per-aplikacja w MVP. Zero chmury, zero backendu, zero kont.

## Plan implementacji

1. **v0 — prototyp w Hammerspoon**: `hs.host.idleTime()` + `hs.canvas`, stałe na górze skryptu.
   Szybka pętla zwrotna, sprawdzenie czy model aktywności i progi są dobrze dobrane.
2. **v1 — natywna aplikacja Swift/AppKit** (jeśli prototyp się obroni): accessory app bez ikony w Docku,
   borderless `NSPanel` (`canBecomeKey = false`, `ignoresMouseEvents = true`), poprawna obsługa
   Spaces/fullscreen, autostart, bardzo niski CPU.

## Poza zakresem v1

Klasyfikacja „work / personal” wg aplikacji na pierwszym planie (i domen w przeglądarce) — funkcja
poboczna. Najważniejsze jest zapobieganie zasiedzeniu się.
