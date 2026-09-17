# Elapse — specyfikacja produktowa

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

---

## 10. Zmiany podjęte przy implementacji (2026-09-17)

Specyfikacja powyżej opisuje zamysł produktowy i zostaje w mocy. Poniżej to, co zmieniło się
w trakcie budowania — wraz z uzasadnieniem, bo to jest wartość tego dokumentu.

**Etap prototypu w Hammerspoon odpada.** Budujemy od razu natywną aplikację. Powód: `NSGlassEffectView`
i swobodne przeciąganie panelu nie mają odpowiednika w `hs.canvas`, więc prototyp odpowiadałby na
pytania, których i tak nie zadajemy.

**HUD pokazuje dwie liczby, pionowo.** Bieżąca sesja u góry, dzisiejsza suma pod spodem. Rozróżniają
się bez żadnej etykiety — stopniem pisma, grubością, kolorem i formatem (`:` kontra `h`).

**HUD jest przeciągalny.** To kolidowało z wymogiem click-through, bo okno łapiące mysz nie przepuszcza
kliknięć. Rozwiązanie: panel jest przezroczysty dla kliknięć, dopóki kursor na nim **nie spocznie przez
180 ms**. Kursor przejeżdżający po HUD nigdy go nie aktywuje, a gdyby przełączenie spóźniło się o klatkę,
kliknięcie przelatuje do okna pod spodem — czyli tam, gdzie użytkownik celował. Bezpieczny kierunek awarii.

**Róg + offset z konfiguracji zastąpione swobodną pozycją.** Zapisywaną jako `(UUID monitora, róg,
offset)`, nie jako punkt bezwzględny — punkt nie przeżywa zmiany rozdzielczości ani przepięcia monitora.

**Pigułka jest zawsze ciemna**, niezależnie od trybu systemu. Podążanie za wyglądem systemu dawało
w Light mode ciemny tekst na szkle próbkującym ciemne okno pod spodem — nieczytelne. Zweryfikowane
na żywo, nie wydedukowane.

**Sekundy znikają po godzinie.** `52:13` → `1h04`. Tykająca cyfra sekund przyciąga wzrok peryferyjny
najmocniej wtedy, gdy sesja jest najdłuższa i najbardziej zależy nam na spokoju.

**Doba zaczyna się o 4:00**, nie o północy — inaczej sesja po północy traci sumę dzienną w środku pracy.

**Uśpienie ekranu liczy się natychmiast jako przerwa.** Zwykła logika idle złapałaby to i tak w ciągu
5 minut; jawna obsługa czyni poprawnymi także te pierwsze 5 minut, w kierunku zachowawczym.

**Menu bar jednak istnieje** — jako furtka do ustawień, nigdy jako nośnik czasu. Zasada „menu bar nie
niesie informacji” zostaje nienaruszona. Dochodzą dwie inne drogi: prawy klik na HUD i ponowne
uruchomienie aplikacji (reopen otwiera ustawienia).

**Dwa strażniki obecności, których specyfikacja nie przewidywała, a które okazały się obowiązkowe:**
ekran blokady (wpisanie hasła to input HID, więc zerowałoby bezczynność) oraz przełączenie użytkownika
(licznik idle jest systemowy, więc pisanie drugiej osoby dopisywałoby się do naszego czasu).

**Bundle identifier: `dev.kedrzu.Elapse`.**
