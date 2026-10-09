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
                                                  sesja zapisana skrócona do ostatniego inputu
pierwszy input po REAL_BREAK       → nowa sesja od zera, automatycznie
```

Dowiedziona nieobecność (sen systemu, sen ekranu, ekran blokady, przełączenie użytkownika,
uruchomiona wykluczona aplikacja — §23) wchodzi
od razu w `SHORT_IDLE`, z pominięciem karencji `IDLE_PAUSE`, i przechodzi w `REAL_BREAK` po tym samym
progu `REAL_BREAK_THRESHOLD` — poza wykluczoną aplikacją, której wystarcza `IDLE_PAUSE`. Szczegóły w §10.

Progi konfigurowalne. Domyślnie 120 s i 300 s.

**Dlaczego dwa progi**: 2 minuty bez klawiatury to często czytanie dokumentu — uznanie tego za przerwę
psułoby pomiar. 5+ minut ciszy to sensowne przybliżenie odejścia od komputera.

**Karencja jest cofana przy uznaniu przerwy.** Dopóki sesja żyje, `IDLE_PAUSE` liczy się jako praca.
Gdy cisza przekroczy `REAL_BREAK_THRESHOLD`, okazuje się, że tych dwóch minut jednak nie było — więc
`longestSessionToday` i `todayActiveSeconds` dostają czas do ostatniego realnego inputu. Cofane jest
tylko to, co faktycznie zostało zaliczone: nieobecność zamraża licznik w swojej własnej chwili, więc
oddaje `min(IDLE_PAUSE, absentSince − lastInput)`, nie pełne dwie minuty. Szczegóły w §10.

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

Progresja intensywności: poniżej progu **cisza** → na progu pełna pigułka (czas sesji i suma dnia
naraz) → +15 min mocniejszy font → +30 min dodatkowo krótki, delikatny „oddech". Nic przed progiem:
pigułka pojawiająca się wcześniej, wyszarzona i bez połowy treści, czyta się jak usterka, a wydaje
tę jedną chwilę uwagi, o którą ta aplikacja może poprosić, na liczbę, o którą nikt jeszcze nie pytał.

**Zakazane**: fullscreen overlay, okna modalne, wymuszony countdown przerwy, „Skip break”,
blokowanie inputu, konieczność kliknięcia czegokolwiek, uzależnienie od menu baru — pasek bywa
ukryty (auto-hide, notch, pełny ekran), więc cokolwiek pokazuje, jest dodatkiem do HUD, a nigdy
jedynym kanałem.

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
| 09:30 | 5 min idle — reset licznika, HUD znika; do statystyk trafia sesja **55:00** (do 09:25), nie 57:00 |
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

**Uśpienie ekranu zatrzymuje licznik natychmiast, ale przerwą staje się dopiero po `REAL_BREAK`.**
Pierwotnie było „natychmiast jako przerwa" i to było za ostre: zamknięcie pokrywy na minutę, żeby
przesiąść się na inne krzesło, kasowało sesję. Nieobecność podlega więc tej samej logice czasowej co
cisza na klawiaturze — z jedną różnicą: karencja `IDLE_PAUSE` się nie rozciąga, bo dwie minuty
łaskawości są dla kogoś, kto czyta przy biurku, a nie dla zamkniętego laptopa.

**Karencja jest łaskawością dla trwającej sesji, nie premią do jej zapisanej długości.** Pierwotnie
`IDLE_PAUSE` zostawało w liczniku na zawsze: odejście od biurka po 20 minutach pracy zapisywało sesję
22-minutową, bo nikt tych dwóch minut nie odejmował. Przy uznaniu przerwy sesja jest więc cofana do
ostatniego realnego inputu — w `longestSessionToday` i w sumie dziennej. Konsekwencja do przyjęcia:
suma dzienna na HUD potrafi w tej jednej chwili cofnąć się o do dwóch minut.

Odejmowane jest to, co naprawdę zostało zaliczone, a nie ryczałt. Przy ciszy na klawiaturze wychodzi
pełne `IDLE_PAUSE`, bo licznik zdążył je policzyć. Przy nieobecności licznik zamarł w chwili zdarzenia,
więc oddaje `min(IDLE_PAUSE, absentSince − lastInput)`: pokrywa zamknięta 40 sekund po ostatnim
kliknięciu oddaje 40 sekund. Ryczałt ukradłby tam minutę realnej pracy.

**Nieobecność kończy pierwszy input, nie notyfikacja wybudzenia.** `willSleep`/`didWake` i
`screensDidSleep`/`screensDidWake` nie mają odpytywanego odpowiednika, więc wiara w nie bez końca
znaczy, że jedno zgubione wybudzenie zamraża licznik do restartu aplikacji — a dark wake, który
generuje notyfikacje bez żadnego inputu, cofałby odliczanie 5 minut. Dlatego sen systemu i sen ekranu
tylko *zaczynają* nieobecność; podtrzymują ją wyłącznie ekran blokady i stan konsoli, czytane z sesji
okienkowej przy każdym ticku. Wyjątek od reguły „input dowodzi obecności": gdy trzyma nas twardy
powód, input to hasło na ekranie blokady albo pisanie drugiego użytkownika, więc nie dowodzi niczego.

**Stanu pokrywy nie czytamy.** `screensDidSleep` leci tylko wtedy, gdy zasypiają wszystkie ekrany,
a `willSleep` w trybie clamshell nie leci wcale — więc praca z zamkniętą pokrywą na monitorze
zewnętrznym liczy się dalej i tak ma być. `AppleClamshellState` byłby prawdziwy dokładnie wtedy, gdy
użytkownik normalnie pracuje.

**Jedno wybudzenie zamiast odpytywania.** W nieobecności licznik stoi i nic nie może go ruszyć aż do
progu przerwy, więc scheduler prosi o dokładnie jeden tick — w tym momencie. Timer nigdy nie jest
źródłem prawdy: deadline'y `DispatchTime` stoją podczas snu, więc długie czekania idą na zegar
ścienny, a i tak każdy tick przelicza różnicę z `CLOCK_MONOTONIC_RAW`.

**Menu bar niesie czas, ale go nie zastępuje.** Pierwotna zasada brzmiała „menu bar jest furtką do
ustawień, nigdy nośnikiem czasu”; ustąpiła, bo licznik obok ikony nie kosztuje ani jednego wybudzenia
ponad te, które i tak bierzemy — piętnastosekundowy takt docinamy tylko do granicy pełnej minuty,
a piętnaście dzieli sześćdziesiąt — a odpowiada na pytanie „ile już przy tym siedzę?” przez całą
godzinę, zanim HUD ma cokolwiek do powiedzenia. Granulacja jest minutowa i tylko minutowa, niezależnie
od ustawienia sekund w HUD: migająca cyfra sekund w pasku, do którego oko wraca setki razy dziennie,
byłaby dokładnie tym rozpraszaczem, którego cała aplikacja unika. Licznik jest obecny zawsze, także
w przerwie (`0m`) — znikający tekst przesuwałby wszystkie pozostałe ikony paska w bok i z powrotem.
Kliknięcie nie pokazuje już żadnych liczb w samym menu — podnosi pigułkę (§15); świeży odczyt tuż
przed otwarciem menu zostaje, bo przy ukrytym HUD ostatni bywa piętnaście sekund stary, a tytuł
przycisku jest widoczny przez cały czas rozwinięcia. Zasada „nie polegamy na menu barze” zostaje
nienaruszona: pasek bywa ukryty, więc HUD pozostaje jedynym gwarantowanym kanałem, a sam licznik da
się wyłączyć jednym przełącznikiem. Do ustawień prowadzą dwie drogi: menu paska i prawy klik na
HUD — reopen od §18 podnosi pigułkę, a nie okno ustawień.

**Dwa strażniki obecności, których specyfikacja nie przewidywała, a które okazały się obowiązkowe:**
ekran blokady (wpisanie hasła to input HID, więc zerowałoby bezczynność) oraz przełączenie użytkownika
(licznik idle jest systemowy, więc pisanie drugiej osoby dopisywałoby się do naszego czasu).

**Bundle identifier: `dev.kedrzu.Elapse`.**

---

## 11. Zmiany podjęte po pierwszym dniu używania (2026-09-18)

**Tier „szeptu” przed progiem usunięty.** HUD pojawiał się pięć minut przed ustawionym czasem, przy
50% krycia i bez sumy dziennej — `hudWhisper = hudShow − 5 min`. W zamyśle miało to sprawić, że
dojście do progu jest „przybyciem, a nie zdarzeniem”. W praktyce czytało się jak usterka: aplikacja
zjawia się nie wtedy, kiedy jej kazano, wyszarzona i bez połowy treści. Teraz poniżej progu nie ma
nic, a na progu jest wszystko naraz. Przy okazji znikła patologia: przy progu ustawionym na minimum
(5 min) `max(0, hudShow − 300)` dawało zero, więc sesja zerowej długości już kwalifikowała się jako
widoczna i pigułka nie schodziła z ekranu w ogóle — także w trakcie przerw.

**Przerwa ma własny licznik.** Gdy licznik sesji zamarza, pigułka przełącza się na czas trwania
przerwy. Pokazuje się **zawsze**, także po krótkiej sesji: „jak długo już nie siedzę” to pytanie,
które dziesięciominutowa sesja stawia równie często co czterdziestopięciominutowa. Kosztem jest to,
że pigułka zjawia się po każdych dwóch minutach ciszy — w tym ciszy spędzonej na czytaniu — więc
doszedł przełącznik `Show break timer`.

**Widoczność HUD nie wynika już z licznika.** Nie mogła: `endSessionIfAny` zeruje
`continuousWorkSeconds` dokładnie w chwili, w której przerwa robi się warta pokazania, więc cokolwiek
pytało licznika, gasiło pigułkę wtedy, gdy miała coś do powiedzenia. Silnik publikuje teraz gotową
decyzję (`HUDPresentation`), a widok jej nie wyprowadza ponownie.

**Podsumowanie przerwy mieszka w silniku, nie w kontrolerze HUD.** Kuszące było zatrzaśnięcie się na
*przejściu* „przerwa → nic” po stronie widoku. Nie działa: absencja trwająca całą noc jest rozpoznana,
zaksięgowana i zamknięta wewnątrz jednego `tick()`, więc obserwator przejść nie zobaczy stanu przerwy
ani razu — dokładnie wtedy, gdy „byłeś poza komputerem dziewięć godzin” jest warte powiedzenia. Stan
w snapshocie to przeżywa.

**Czapka wybudzeń kluczuje po „ekran zgaszony”, nie po „HUD widoczny”.** Limit 60 s istniał na wypadek
zgubionego `didWake`, który zostawiłby zamrożony zegar w rogu ekranu. Z pigułką przerwy `shouldShowHUD`
jest prawdziwe przez całą nieobecność, więc zamknięta na noc klapa brałaby wybudzenie co minutę przez
dziesięć godzin. `screenIsOff` (niepusty zbiór powodów nieobecności) jest predykatem uczciwym i wciąż
nakłada czapkę w tym jednym przypadku, dla którego ją napisano.

**Asercja aktywności obejmuje żywy licznik przerwy.** W trakcie przerwy stan to `.realBreak`, czyli
dokładnie moment, w którym asercja jest normalnie zwalniana — a przydławiony przez App Nap timer
pokazałby licznik, który skacze zamiast tykać.

**Kolor i ikony wchodzą do pigułki.** Zasada „żadnego tintu, nigdy” została świadomie złamana: przerwa
naprawdę *jest* innym stanem, a odróżnienie jej od trwającej sesji rzutem oka to cały sens tej zmiany.
Granice, które po niej zostały: rampa temperatury (biel → ciepła kość → bursztyn), nigdy czerwień;
przerwa w chłodnym błękicie, poza rampą sesji; tint tła ≤ 0.12 krycia i nigdy na tierze, na którym
pigułka przybywa. Tint idzie warstwą `backgroundColor` wewnątrz szkła, a nie przez
`NSGlassEffectView.tintColor` — ta ostatnia nie jest animowalna, a skok barwy na największej barwnej
plamie na ekranie to ten sam „motion attractor”, którego ta aplikacja unika.

**`make hud-preview`.** Pigułka w każdym ze swoich stanów, nad białym i czarnym tłem, renderowana
prawdziwym `HUDModel` i prawdziwym `HUDContentView` — nie kopią. Kopia to dokładnie ten dryf, przed
którym powstał podgląd glifu w menu barze, a ta kompozycja ma znacznie więcej ruchomych części.

**Sekundy wracają po godzinie — i to jest odwrócenie decyzji z §10.** Tamta mówiła: `52:13` → `1h04`,
bo tykająca cyfra sekund przyciąga wzrok peryferyjny najmocniej wtedy, gdy sesja jest najdłuższa.
Po dniu używania okazało się to niewygodne w drugą stronę: licznik, który przestaje tykać, przestaje
wyglądać na żywy, a przy tym gubi rozdzielczość akurat tam, gdzie człowiek najbardziej chce wiedzieć,
ile dokładnie już siedzi. Licznik sesji i przerwy jest teraz zegarem na całej długości — `1:22:05` —
a `keepSecondsPastHour` zniknęło jako ustawienie, bo jego stan „wyłączony" przestał istnieć.

Gramatyka się przy tym zaostrzyła i wyszła na tym lepiej: **to, co żyje, jest zegarem (same dwukropki);
to, co stoi, nosi jednostki (`4h 07m`)**. Pasek menu pozostaje przy minutach niezależnie od ustawienia
sekund — tam argument z §10 nadal obowiązuje w całości.

---

## 11. Przebudowa HUD na mikro-panel (2026-09-18)

Pigułka została przeprojektowana na kanwie `design.pen` (kierunek **C2 — Mikro-panel z ikoną
statusu**, węzeł `VIds0`). Ramka „Diagnoza i wspólne zasady" w tym samym pliku wypisuje, co
w poprzednim układzie nie działało; poniżej to, co z tego wynikło dla kodu. Trzy decyzje z §10
zostają odwrócone i to jest właśnie treść tego rozdziału.

**HUD jest poziomy, nie pionowy — odwrócenie „HUD pokazuje dwie liczby, pionowo" z §10.**
Kwadratowy kafel ze stanem po lewej, obok kolumny `ETYKIETA / liczba` rozdzielone pionowymi
włosowymi kreskami. Powód jest geometryczny: w pionie widget miał raz jedną linię, raz dwie,
raz trzy, więc jego wysokość skakała przy każdym przejściu i oko musiało od nowa szukać liczby
głównej. Teraz wysokość bierze się z kafla (12 + 40 + 13 = 65 pt) i jest **identyczna we
wszystkich stanach** — pilnuje tego test `heightIsConstant`.

**Punkt zaczepienia okna ma w poziomie trzy stany, nie dwa — `HUDPlacement.Corner` znika.**
Szerokość pigułki zmienia się, gdy dochodzi albo znika kolumna kontekstu, więc okno musi rosnąć
w tę stronę, która zostawia w spokoju to, co użytkownik faktycznie ustawił. Przy lewej krawędzi
rośnie w prawo, przy prawej w lewo, a **zaparkowane na środku ekranu rośnie w obie strony naraz**
— inaczej HUD ładnie wycentrowany na monitorze zjeżdżałby z osi przy każdym wejściu w przerwę.
O przydział decyduje podział ekranu na trzy części: środek pigułki w skrajnej trzeciej to
krawędź, wszystko pomiędzy to środek. Oś pionowa została dwustanowa, bo tam nic nie zmienia
wysokości. Stary zapis czterech rogów dalej się dekoduje — offsety znaczą to samo, a nieudane
dekodowanie odrzucałoby użytkownikowi HUD do rogu domyślnego.

**Liczba główna ma stały punkt zaczepienia.** Jej odległość od krawędzi, którą przypięte jest
okno, to padding + kafel + odstęp — nic, co zależy od liczby kolumn. Przy lewej krawędzi
wystarczyło liczyć od lewej. Przy prawej układ jest **lustrzany**: kafel przy tej krawędzi,
kolumny czytane do środka, tekst w kolumnie dosunięty do prawej. `HUDContentView.layout` chodzi
po elementach od strony kotwicy, żeby luz z zaokrąglenia szerokości okna lądował po przeciwnej
stronie, a nie pod liczbą. Pigułka wycentrowana nie jest lustrzana i nie ma tam czego kotwiczyć
— przypięta jest oś okna, nie krawędź, a odbijanie układu przy przeciąganiu przez środek ekranu
byłoby ruchem dla samego ruchu. Lustro nie zmienia rozmiaru, więc `metricsDiffer` świadomie go
nie widzi: przeciągnięcie pigułki przez oś przerysowuje ją w miejscu.

**Tint szkła znika — odwrócenie „kolor i ikony wchodzą do pigułki" z §10.** Tamta decyzja
zostaje w połowie: kolor nadal rozróżnia stany, ale nie barwi już szkła. Diagnoza z `design.pen`
jest bezlitosna i słuszna — bursztyn na cyfrach, tle i ikonie naraz zlewał się nad jasnym
edytorem w brudnoszarą plamę zamiast krzyczeć. Zasada, która to zastępuje: **kolor stanu tylko
na kaflu, jego ikonie i liczbie głównej; szkło zostaje neutralnie ciemne zawsze.** Eskalację
niesie ciepło barwy (biel → `#F2C275` → `#FF8A55`, dalej nigdy w czerwień) plus krycie tła kafla
(0.10 → 0.12 → 0.14). Razem z tintem odpadła rampa `+1 pt` i `.bold` na wyższych tierach: to były
zmiany kształtu, a kształt ma stać.

**Suma dzienna traci własne pudełko.** Chip był zaokrąglonym tłem wewnątrz zaokrąglonego tła —
dwa promienie i dwa wypełnienia na dwustu punktach szerokości. Teraz to po prostu kolejna kolumna,
oddzielona kreską i cichszym krojem. Razem z chipem odpadł glif kalendarza, który przy „4h 07m"
nie wnosił żadnej informacji ponad etykietę `DZIŚ`.

**Ikony są z Lucide, nie z SF Symbols.** Pierwsze podejście brało najbliższe nazwy systemowe
(`hourglass`, `pause`, `shoeprints.fill`) i to był błąd: SF Symbols mieszają warianty konturowe
z wypełnionymi i są dostrajane optycznie do wag Apple, więc trzy glify w tym samym kaflu wyszły
trzema różnymi rodzajami rysunku. Lucide to jedna siatka 24 pt, jeden kontur 2 pt i zaokrąglone
końce — dokładnie ta „jedna rodzina ikon i jedna waga", której żąda ramka diagnozy. SVG-e leżą
w `Resources/Icons`, `NSImage` czyta je natywnie jako wektor, więc suwak rozmiaru nic nie kosztuje.
Klepsydra zamiast monitora z arkusza: monitor mówi „patrzysz w ekran", klepsydra mówi „czas leci",
a odlicza go liczba tuż obok. `design.pen` został zsynchronizowany, żeby arkusz i kod się nie
rozjechały.

**JetBrains Mono zamiast `monospacedDigitSystemFont`.** Tamten wariant SF trzyma cyfry tabularne,
ale litery zostawia proporcjonalne, więc `4h 07m` siedziało w innym rytmie niż `1:04:37` obok.
W czytniku zbudowanym z samych kolumn liczb to jest cała gra. Dwa kroje (Regular 400, Medium 500)
w `Resources/Fonts`, licencja OFL obok nich, rejestracja przez `CTFontManagerRegisterFontsForURL`
zamiast `ATSApplicationFontsPath` — bo `make hud-preview` kompiluje te źródła do narzędzia
bez bundla i ma iść tą samą drogą. Brak pliku kosztuje krój (fallback na SF Mono), nie HUD.

**Etykiety są po polsku i zlokalizowane od pierwszego dnia.** `PRACA`, `PRZERWA`, `PAUZA`, `DZIŚ`
— wszystkie rzeczowniki, wszystkie wersalikami, wszystkie nazywają odcinek czasu. Poprzednio
„today", „sat" i „paused" pojawiały się raz za liczbą, raz pod nią, za każdym razem w innym
rozmiarze. Idą przez `String(localized:defaultValue:)`, więc build bez katalogu — podgląd, test —
i tak rysuje prawdziwe słowa. Okno Ustawień zostaje na razie po angielsku; to osobna robota.

**`Settings.fontSize` domyślnie 20, suwak 12…28.** Znaczenie się nie zmienia — to rozmiar licznika
sesji — ale w nowej kompozycji licznik ma 20 pt i cała reszta jest jego proporcją, więc przy 20
HUD wychodzi 1:1 z arkuszem. `register(defaults:)` nie zapisuje, więc kto nie ruszał suwaka,
dostaje nową wartość bez migracji.

**Promień rogu ma jedną definicję.** Był liczony w trzech miejscach (`HUDHostView`, chip w
`draw(_:)`, kopia w `RenderHUDPreview`). Teraz wylicza go `HUDContentView.cornerRadius(scale:size:)`
z tej samej skali co wszystko inne, a okno i podgląd o niego pytają. Obrys pigułki rysuje sam
`HUDContentView` — dzięki temu jest identyczny na szkle i na ścieżce reduce-transparency.

## 12. Sesja przeżywa restart aplikacji (2026-09-18)

Sesja miała przeżywać restart od pierwszego dnia — `state.json` i `StateRecovery` istnieją po to.
W pętli deweloperskiej nie przeżywała nigdy, z trzech powodów naraz, i każdy trzeba było ruszyć
osobno.

**Dziennik zdarzeń obok migawki liczników.** `state.json` jest agregatem uchwyconym w przypadkowym
momencie: każda sekunda między zapisami to sekunda dryfu, a start aplikacji musi zgadywać, co się
działo, na podstawie wieku pliku. `events.jsonl` ma odwrotny kształt — rzadkie, ostemplowane
rekordy, dopisywane w chwili zdarzenia: `sessionStarted`, `sessionEnded`, `breakStarted`,
`breakEnded`, `dayRolled`, `appStarted`, `appStopped`. Jedna linia to jeden rekord, więc linia,
która się nie parsuje, kosztuje jedno zdarzenie, a nie cały plik — inaczej niż pojedynczy dokument
JSON, który `StateStore` może tylko odłożyć na bok w całości.

Zdarzenie nosi znacznik chwili, **którą opisuje**, a nie chwili zapisu. Sesja kończy się przy
ostatnim realnym wejściu przed ciszą, a tick, który to zauważa, potrafi przyjść długo potem —
przerwa zaczęta i zakończona wewnątrz jednego spóźnionego okna jest księgowana jednym przebiegiem.
Stąd też `sessionStartedWall`: sesja nie miała dotąd żadnego momentu startu, tylko narastający
licznik, więc nie mogła mieć tożsamości przeżywającej wyłączenie procesu.

**SIGTERM i SIGINT idą przez normalne zamknięcie.** AppKit nie instaluje żadnego handlera, więc
domyślna dyspozycja zabijała proces, zanim `applicationWillTerminate` zdążyło cokolwiek zapisać.
To nie jest przypadek brzegowy: `make run` i `make install` robią `pkill` na działającej kopii,
czyli każdy rebuild wyrzucał do minuty liczników i — co ważniejsze — nie zostawiał żadnego śladu,
że aplikacja została *poproszona* o wyjście. `signal(SIG_IGN)` przed założeniem `DispatchSourceSignal`
jest obowiązkowe: źródło sygnał obserwuje, nie konsumuje.

**Czyste wyjście jest dowodem.** Odtwarzanie rozróżnia teraz dwa przypadki. Proces zabity albo
padnięty nie mówi nic, więc przerwa musi być krótsza niż przerwa w pracy, żeby sesja się ostała
(`recoveryBreak`). Proces poproszony o wyjście zostawił `appStopped` tuż przed ostatnią migawką,
i to kupuje szersze okno (`cleanRestartWindow`, 10 minut) — bo czas od tamtej chwili to rebuild
albo aktualizacja, a nie nieobserwowana nieobecność. Znacznik musi należeć **do tej** migawki
(starszy jest resztką po innym uruchomieniu) i nie może pochodzić z wyjścia w trakcie nieobecności,
bo wyjście z zamrożonym licznikiem nie mówi nic o tym, czy ta nieobecność stała się przerwą.

Szersze okno kupuje ciągłość, nie kredyt. Ile z luki liczy się jako praca, nadal odpowiada
`ActivityAccounting.creditedSeconds`, a dla przedziału, którego nikt nie obserwował, ta odpowiedź
to najwyżej `pause` — trzydzieści minut ślepej luki daje dwie minuty, nie trzydzieści. Dlatego
poluzowanie bramki nie produkuje fałszywej pracy; bramka decyduje o *ciągłości sesji*, arytmetyka
o *ilości czasu*, i tylko to pierwsze wymagało zmiany.

**`recoveryBreak` i `cleanRestartWindow` są zwolnione z `ELAPSE_FAST`,** tak jak wcześniej
`breakLinger`. Akceleracja istnieje po to, żeby przejść *zachowanie* w minutę. Skrócenie razem
z nią progu odtwarzania sprawiało, że pętla deweloperska niszczyła dokładnie ten stan, który miała
ćwiczyć: przy `realBreak = 5 s` żaden rebuild się nie mieści.

**Sesja zamknięta przez odtwarzanie dostaje swój koniec w dzienniku.** Uruchomienie, które
stwierdza, że sesji nie da się utrzymać, dopisuje `sessionEnded` z `reason: "recovery"`,
ostemplowane ostatnim realnym wejściem. Przebieg, do którego ta sesja należała, już nie istnieje —
nikt inny tego nie zapisze, a dziennik bez końca sesji kłamie.

**Bundle testowy nie dotyka już żywego stanu.** `ElapseTests` ma `TEST_HOST = Elapse.app`, więc
`make test` uruchamiał prawdziwą aplikację na prawdziwym `~/Library/Application Support/Elapse`.
Kosztowało to liczniki i było do zniesienia; z dziennikiem przestało być — błędna para
`appStarted`/`appStopped` wpływa na to, czy prawdziwa sesja przeżyje następny restart.
`AppDelegate` rozpoznaje przebieg testowy po `XCTestConfigurationFilePath` i nie buduje środowiska.

---

## 13. Powrót z pauzy nie jest przerwą (2026-09-19)

**Ruch myszą po pauzie wracał na ekran słowem `PRZERWA`.** Po dwóch minutach ciszy pigułka
przełączała się na `PAUZA`, a pierwszy input ustawiał `breakEndedAt` — i `publish()` bezwarunkowo
wybierał `BreakKind.returned`, który rysuje się etykietą przerwy, glifem przerwy i chłodnym
akcentem. W chwili powrotu użytkownik dostawał więc zmianę słowa, ikony i koloru na „przerwa",
stojącą osiem sekund (`breakLinger`), podczas gdy licznik za nią już znowu rósł.

Podsumowanie ma sens tylko wtedy, gdy przerwa faktycznie **zamknęła sesję**. Pauza jej nie zamyka —
z definicji: dwie minuty czytania to nie przerwa, a łaska poniżej progu jest zaliczana jako praca.
Powrót z pauzy nie jest więc końcem czegoś, tylko po prostu dalszym ciągiem. Pigułka wraca na
`PRACA` w chwili inputu, liczy dalej i schodzi z ekranu po `resumeLinger` (4 s) zamiast po
`breakLinger` (8 s) — tyle, żeby nie zniknęła w tej samej klatce, w której dotknięto klawiatury.

**Kryterium to „sesja przeżyła", a nie „to była bezczynność".** Krótkie uśpienie ekranu albo
blokada poniżej `realBreak` też niczego nie zamknęły, więc wracają tą samą drogą. Jedna reguła
zamiast dwóch, i ta, która jest prawdziwa.

**Nic z istniejącego stanu nie odróżniało obu przypadków, stąd `breakClosedSession`.**
`sessionBeforeBreak` jest zasiewane z żywego licznika także dla zwykłej pauzy, a sesja złożona
z samej łaski kończy się długością zero — myli się więc w obie strony. `continuousWorkSeconds`
zaczyna rosnąć w tym samym ticku, który zauważa powrót, więc przełączałoby stan w środku lingera.
Flaga jest ustawiana w `endSessionIfAny`, **po** `beginBreakDisplay()` — bo pauza, która urosła
w przerwę, bierze wczesny powrót z tego wywołania i i tak musi zostać oznaczona.

Drugi człon predykatu, `sessionBeforeBreak > 0`, nie jest powtórzeniem pierwszego: cisza, za którą
nie ma żadnej sesji — start aplikacji na maszynie stojącej od dziesięciu minut — też niczego nie
zamyka, a tam przerwa jest jedyną rzeczą, którą jest co powiedzieć. Taki przypadek zachowuje
podsumowanie.

**Pigułka powrotu jest podłogowana na `.normal`, a nie publikowana w swoim własnym tierze.**
To wygląda na złamanie zasady „poniżej progu nie ma nic", ale nią nie jest: pigułka przerwy
z założenia pojawia się poniżej `hudShow` (§11), więc to ogon obecności, która już trwa, a nie
przybycie przed czasem. Sesja, która zdążyła zarobić głośniejszy tier, zachowuje swój.

**`resumeLinger` jest zwolniony z `ELAPSE_FAST`,** tak jak `breakLinger` i z tego samego powodu:
to czas czytania dla człowieka, nie próg pracy.

**Dziennik się nie zmienia.** Para `breakStarted`/`breakEnded` jest zapisywana także dla pauzy —
dziennik notuje, co się stało, a nie co narysowano, a silnik w chwili `beginBreakDisplay` i tak
nie wie, czy cisza urośnie w przerwę. `breaksToday` nadal liczy wyłącznie te prawdziwe.

---

## 14. Jeden kolor sesji, jeden układ pigułki (2026-09-19)

**Rampa barwy sesji znika — to odwrócenie części §11.** Kolor sesji wspinał się biel → `#F2C275`
→ `#FF8A55` wraz z tierem (`normal` / `elevated` / `insistent`), a krycie tła kafla szło za nim
(0.10 → 0.12 → 0.14). Rampa prosiła użytkownika, żeby odczytał **barwę jako ilość** — a to jedyna
rzecz, w której barwa jest słaba: żeby stwierdzić, czy pigułka jest dziś biała czy kremowa, trzeba
ją pamiętać sprzed pół godziny. Dwa niższe stopnie i tak były w widzeniu peryferyjnym nie do
odróżnienia, a najwyższy zamieniał spokojny odczyt w ostrzeżenie. Ile się siedzi, mówi liczba —
po to tam jest.

Zostaje **jeden ciepły bursztyn `#F2C275` przez całą sesję**, z kryciem kafla 0.12. Granice z §11
obowiązują bez zmian: kolor tylko na kaflu, jego ikonie i liczbie głównej, szkło neutralnie ciemne,
nigdy czerwień. Przerwa nadal wychodzi w chłodny błękit, pauza nadal jest wygaszeniem do szarości —
te trzy kolory rozróżniają **stany**, a nie stopnie tego samego stanu, i to jest robota, do której
barwa się nadaje.

**Razem z rampą znika cała eskalacja — to odwrócenie progresji z §5.** Po odjęciu koloru tierom
zostały dwie rzeczy: drabinka krycia okna (0.95 → 0.98 → 1.00, czyli różnica, której nie widać
nawet obok siebie) i „oddech” — powolne pulsowanie krycia co pięć minut po 75 minutach sesji.
Ukryty stan, którego nie da się zobaczyć, jest tylko ukrytym stanem; pulsowanie zaś jest ruchem,
a ruch na peryferiach wzroku to dokładnie ta waluta, której ta aplikacja postanowiła nie wydawać.
Pigułka wygląda i zachowuje się identycznie od pierwszej minuty sesji do ostatniej.

`HUDIntensity` przestało istnieć, a `HUDPresentation.session` nie ma już parametru. Progi
`elevated` i `insistent` odpadły z `Thresholds` i z `Settings`, `EngineSnapshot.intensity` też —
`Thresholds.intensity(forSession:)` zastąpił predykat `showsHUD(forSession:)`, bo to jedyne
pytanie, które zostało. `HUDAccent` ma trzy przypadki (`session`, `paused`, `rest`) zamiast pięciu,
a krycie pigułki to jedna stała (`baseAlpha`) plus podbicie przy najechaniu kursorem.

**Układ lustrzany przy prawej krawędzi znika — to odwrócenie §11.** Pigułka przy prawym rogu
odbijała swoją zawartość: kafel przy krawędzi, kolumny czytane do środka, tekst dosunięty w prawo.
Argument był o kotwiczeniu liczby głównej. W praktyce kosztowało to więcej, niż kupowało: ta sama
pigułka wyglądała jak dwa różne obiekty zależnie od rogu, w którym stoi, a przeciągnięcie jej przez
oś ekranu przebudowywało jej kompozycję w locie — ruch dokładnie tam, gdzie aplikacja go unika.

Układ jest teraz jeden: kafel na krawędzi wiodącej, kolumny w prawo, obie linie w kolumnie dosunięte
do lewej. Obietnica „liczba główna nie drga” zostaje — jej odległość od krawędzi wiodącej to wciąż
padding + kafel + odstęp, niezależnie od liczby kolumn — a przypięcie prawej krawędzi okna przy
zmianie szerokości robi `HUDPlacement`, czyli ramka, a nie zawartość. `HUDPlacement.mirrored`,
`HUDContentView.Model.mirrored` i `HUDController.remirror()` przestały istnieć, razem z lustrzanym
pasmem w `make hud-preview`.

## 15. Pigułka na żądanie (2026-09-19)

**Wiersze w menu paska były gorszą kopią pigułki.** `Session: 12m` i `Today: 4h 07m` odpowiadały na
to samo pytanie co HUD, tylko słabiej: minuty zamiast sekund, żadnego kontekstu przerwy, żadnego
koloru, żadnej przerwanej sesji obok. Dwie powierzchnie z tymi samymi liczbami to dwie powierzchnie
do utrzymania w zgodzie. Oba wiersze znikają; licznik przy samej ikonie zostaje, bo on odpowiada na
inne pytanie — „ile już przy tym siedzę?” — i widać go bez klikania.

**W zamian pigułka pokazuje się na żądanie.** Trzymają ją dwie powierzchnie: okno ustawień i
rozwinięte menu paska. Uchwyty są zbiorem, nie licznikiem — menu można otworzyć z wnętrza otwartych
ustawień, a `present()` na już otwartym oknie zgłasza się drugi raz i pod licznikiem zostawiłoby
osierocony uchwyt, czyli pigułkę na ekranie do końca dnia. Gdy ostatni uchwyt puszcza, zostaje trzy
sekundy karencji: tyle, żeby zamknąć ustawienia i zdążyć zerknąć w róg, i za mało, żeby wziąć to za
nową regułę widoczności.

**Podgląd nadpisuje obie ciszy, ale żadnej nie kasuje.** `.hidden` silnika znaczy „ta sesja jeszcze
nie zasłużyła na pigułkę”, a zatrzask *ukryj do następnej sesji* znaczy „ta sesja w ogóle nie” —
tyle że użytkownik właśnie otworzył powierzchnię, która zadaje pytanie, na które pigułka odpowiada.
Odpowiada więc i milknie z powrotem, a zatrzask jest po podglądzie dokładnie tam, gdzie był.
Wyjątek w drugą stronę: „ukryj do następnej sesji” kliknięte *w trakcie* podglądu porzuca wszystkie
uchwyty — to jawna odprawa i wygrywa z każdym oknem, które akurat jest otwarte. Wszystko, co silnik
faktycznie mówi, przechodzi bez zmian, więc podgląd w przerwie pokazuje prawdziwą przerwę, a nie
zmyśloną sesję.

**Takt docinany w korzeniu kompozycji, nie w silniku.** `suggestedInterval` zwraca piętnaście sekund
przy ukrytym HUD i nie ma prawa dowiedzieć się, czym jest podgląd — `Core` nie zna pojęć HUD-a. Cap
do jednej sekundy siedzi w domknięciu `TickScheduler`, czyli w jedynym miejscu, które widzi obie
strony. Podgląd trwa sekundy, więc sekundowe tykanie nie kosztuje nic wartego nazwania.

Przestały istnieć: `MenuBarController.sessionRow`, `.todayRow` i `.refreshRows()`. Doszły:
`HUDPeek` (typ czysty, z własnym zestawem testów), `HUDController.setPeek(_:held:)`, `.isPeeking`,
`.onPeekChanged`, `MenuBarController.onMenuOpenChanged` oraz
`SettingsWindowController.onVisibilityChanged`.

## 16. Pigułka, która się przestawia (2026-09-19)

**Praca traci kafel — to zawężenie §11.** Klepsydra świeciła w rogu ekranu jedenaście godzin
dziennie i przez to przestała cokolwiek znaczyć: znak, który nigdy się nie zmienia, nie niesie
informacji, a ten był największym elementem pigułki. Kafel należy odtąd do stanów, które są
**zdarzeniem** — do pauzy (`pause`) i do przerwy (`coffee`). Praca zdarzeniem nie jest, jest
stanem domyślnym, a stan domyślny nie zasługuje na odznakę. Kolor sesji zostaje tam, gdzie §14 go
zostawiło minus kafel: na liczbie głównej i jej etykiecie.

**Przerwa dostaje kubek zamiast stóp.** `footprints` mówiło „odszedłeś od biurka", czyli opisywało
ruch, którego już nie ma — w chwili, gdy pigułka to rysuje, użytkownik od dawna nigdzie nie idzie.
`coffee` nazywa to, czym przerwa ma być, a nie czynność, która ją zaczęła, i jako kształt jest
zwarty i symetryczny, więc w kaflu 40 pt czyta się z kąta oka lepiej niż dwa wąskie odciski.
Arkusz `design.pen` (węzeł `SMWLB`) niesie ten glif i kod za nim idzie — jedna rodzina, jedna waga,
tak jak żąda ramka diagnozy z §11. `footprints.svg` znika z `Resources/Icons`.

**Obietnica „liczba główna nie drga" zawęża się do stanów z kaflem.** Bez kafla nie ma czego
równoważyć wagą wizualną, więc asymetryczny padding znika i obie strony dostają `padContent` —
liczba pracy siedzi 18 pt od krawędzi, liczba przerwy nadal 68 pt (padding + kafel + odstęp).
To do przyjęcia, bo obietnica zawsze dotyczyła kolumn dochodzących i odchodzących **wewnątrz**
jednego stanu, a nie przeskoków między stanami; przy krawędzi ekranu pigułkę przypina jej ramka
okna, nie jej zawartość. Testy pilnują obu wartości osobno (`primaryValueIsAnchoredWithinTile‑
BearingStates`, `theTilelessPillStartsAtItsContentPadding`); `heightIsConstant` obowiązuje bez
zmian, bo wysokość bierze się z `Metrics`, a nie z tego, czy kafel jest rysowany.

**Różnica układów jest teraz animowana, bo stała się widoczna.** Praca to dwie kolumny bez kafla,
przerwa to trzy z kaflem — pięćdziesiąt punktów przesunięcia, które jako przerysowanie w miejscu
czytało się jak usterka. Wchodzi `HUDRenderState`: warstwa pośrednia między `HUDContentView.layout`
a `draw(_:)`, trzymająca wyłącznie instrukcje rysowania z już podjętymi decyzjami kolorystycznymi.
`interpolated(from:to:t:)` **zwraca ten sam typ, co przyjmuje** — i to jedno załatwia całą resztę:
ścieżka spoczynkowa i animowana idą tym samym kodem rysującym, każdy test jest porównaniem
wartości bez harnessu AppKit, a zmiana stanu w locie startuje od dosłownie tych pikseli, które są
na ekranie, więc skoku nie ma z konstrukcji.

**Wiersz rusza się jak sztywna bryła.** Pierwsza wersja wpuszczała nową kolumnę tam, gdzie
wyląduje — i to był błąd, który widać było dopiero na arkuszu: `PAUZA` pojawiała się dokładnie
w miejscu, przez które `PRACA` właśnie przejeżdżała, czyli dwie półprzezroczyste liczby na tych
samych pikselach. Element istniejący tylko po jednej stronie wjeżdża więc **zza krawędzi wiodącej**,
przesunięty o dokładnie tyle, ile przejeżdżają kolumny przeżywające; pigułka go po drodze
przycina. Do tego odejścia kończą się, zanim zaczną się przyjścia (`handover = 0.45`), więc
zatłoczony środek przejścia trzyma jeden czytelny układ zamiast dwóch bladych na sobie.
Pilnuje tego `nothingPassesThroughAnythingElse`, który próbkuje cztery przejścia po dwadzieścia
klatek i nie pozwala dwóm czytelnym kolumnom na siebie nachodzić.

**Tożsamość elementu to jego etykieta.** `PRACA` przy wejściu w przerwę nie jest dwiema kolumnami
zamieniającymi się miejscami, tylko jedną, która zmienia rangę: kurczy się z 20 na 13 pt, gubi
wagę Medium w połowie drogi (nie ma kroju pomiędzy) i przechodzi z bursztynu w białe 0.72. Kafel
dopasowuje się przez obecność i materializuje się w środku własnej ramki, a nie nadlatuje z rogu;
kreski po indeksie; dwa glify dzielą jedno pudełko i wymieniają się kryciem, bo między kreską
pauzy a stopami nie ma kształtu pośredniego.

**Końce są dokładne, a nie policzone.** `a + (b - a) * 1` to w binarnej zmiennoprzecinkowej nie
jest `b` — 0.949 plus własne dopełnienie ląduje kilka ulpów za jedynką — a pigułka w spoczynku
o kilka ulpów obok swojego koloru to pigułka, której stan spoczynkowy jest klatką animacji.
Interpolacja zwraca końce zamiast je liczyć, a wszystko niżej dziedziczy tę dokładność.

**Jeden zegar, jeden commit na klatkę.** Animacja ramki okna przez `NSAnimationContext` (0.35 s)
znika; `resizeToFit` jest odtąd zawsze natychmiastowe. Geometrię animuje wyłącznie `HUDController
.tick`, który w jednej `CATransaction` z wyłączonymi niejawnymi akcjami pyta widok o rozmiar na tę
klatkę, ustawia z niego ramkę okna i dopiero potem maluje — inaczej promień szkła gonił okno,
które miał przycinać. Zegarem jest `NSView.displayLink(target:selector:)`: idzie za odświeżaniem
wybranego wyświetlacza (pigułkę przeciąga się między 120 Hz a 60 Hz), zasypia razem z ekranem
i woła na main, więc nie potrzebuje `nonisolated(unsafe)`, którego w tym repozytorium nie ma ani
jednego. `HUDTransition.Schedule` to sama arytmetyka, bez zegara i bez widoku — postęp jest funkcją
czasu, nie liczby klatek, więc zgubiona klatka skraca animację, zamiast ją rozciągać.

**Pigułka musi wylądować w stanie końcowym także wtedy, gdy nie przyjdzie ani jedna klatka.**
Trzy niezależne gwarancje: `retarget` zapisuje model docelowy natychmiast, więc VoiceOver, nagłówek
menu i `fittingSize` są poprawne od t = 0; jednorazowy watchdog na `duration + 0.2 s`; `onFinish`
woła się dokładnie raz na każde `begin`, każdą ścieżką wyjścia, i bezwarunkowo osadza treść oraz
ramkę. `begin` rozbraja poprzedni zegar **bez** kończenia go — re-target to kontynuacja, a osadzenie
w tym miejscu przyciągnęłoby pigułkę do stanu, do którego już nie zmierza.

**Kto włada ramką okna.** Jedno naraz, przez `FrameOwner`: wjazd/wyjazd, przejście treści albo
przeciąganie. Fade i slide władają wyłącznie kryciem i pozycją okna, przejście wyłącznie geometrią
i rysowaniem, więc mogą się nakładać — i przy 1.2-sekundowym fade będą. Zmiana treści, która
przyjdzie w trakcie wjazdu albo przeciągania, jest stosowana natychmiast: pod 60 % krycia i tak
nikt rozjeżdżania nie zobaczy, a okno animujące się spod kursora jest po prostu błędem.
`hudPanelDidEndDrag` czyta `panel.frame`, żeby wyliczyć kotwicę, więc slide w locie zapisałby
pozycję dwanaście punktów obok — stąd `transition.cancel()` na początku przeciągania.

**Nie animuje się: sekundowe tyknięcie i suwak rozmiaru.** Tyknięcie jest po tej zmianie *tańsze*
niż było — `Layout` zależy od modelu dokładnie przez zbiór, który pokrywa `metricsDiffer`, więc
cache ramek przeżywa tyknięcie i nie mierzy się już żadnego napisu. Pilnuje tego
`aTickCannotMoveAnything`, przypięty na poziomie czystych wartości: test asertujący „nie wywołano
AppKit" testowałby AppKit. Zmiana `Settings.fontSize` osadza się natychmiast, bo suwak lagujący za
własnym uchwytem czyta się jak zepsuty, a to jedyny przypadek, w którym promień rogu i wszystkie
wypieczone glify zmieniają się naraz.

**Koszt tekstu w ruchu.** Rozmiary pisma między końcami są kwantowane do 0.5 pt (Core Text
cache'uje glify po `(krój, rozmiar)`, więc ułamkowy rozmiar inny w każdej klatce to stuprocentowe
chybienie na każdym glifie); kwantyzacja siedzi wewnątrz czystej funkcji, czyli jest częścią
kontraktu, a nie sztuczką warstwy rysującej. Kolor tekstu interpoluje się za darmo, bo Core Text
cache'uje pokrycie glifu, a nie skomponowane piksele. Ikona jest odwrotnym przypadkiem: cache jest
kluczowany `(nazwa, bok, kolor)`, więc tint nie interpoluje się nigdy — dwa glify wypiekane raz
i przenikające kryciem to dwa wpisy, które aplikacja i tak by wypiekła dla dwóch stanów
spoczynkowych. Cache jest teraz kluczowany `HUDColor`, a nie `NSColor`, bo dwa `NSColor`
nazywające ten sam bursztyn haszują się różnie, gdy przyszły z różnych przestrzeni barw.

**Pokazywanie i chowanie: fade plus slide o kierunku z najbliższej krawędzi.** Dwupunktowy dryf
odpada. Kierunek liczy `HUDPlacement.entryOffset` z rozwiązanej ramki, nie z kotwicy — `clamp` potrafi ruszyć ramkę już po tym, jak kotwica powiedziała swoje,
a pigułka przeciągnięta w dowolne miejsce zasługuje na to samo traktowanie co ta stojąca
w nazwanym rogu.

**`animator().setFrameOrigin(_:)` nie animuje niczego i nie mówi o tym ani słowa.** `frame` jest
animowalną właściwością `NSWindow`, `frameOrigin` nie jest — proxy po cichu połyka wywołanie,
zostawiając okno na pozycji startowej do chwili, aż coś innego ustawi ramkę. Zmierzone, nie
zgadnięte: przez proxy `setFrameOrigin` trzymało y na 412 przez cały czas trwania animacji, a
`setFrame` przeprowadziło je 412 → 400. Dwupunktowy dryf z §11 szedł tą samą drogą, czyli nigdy nie
zadziałał — przy dwóch punktach po prostu nie było jak tego zobaczyć. Wszystkie animacje pozycji
okna idą odtąd przez `setFrame(_:display:)`.

**Dystans to jedna długość pigułki, a nie odstęp spoczynkowy.** Pierwsze podejście przesuwało
o dwanaście punktów i to był błąd wart zapamiętania: **w dwunastu punktach nie ma miejsca, z
którego oko odczytałoby krzywą.** Ease-out istnieje wyłącznie jako *zmiana* prędkości, a zmiana
prędkości potrzebuje drogi; dwanaście punktów jest nie do odróżnienia od skoku, od ruchu liniowego
i od braku ruchu — i dokładnie tak zostało zgłoszone. Wysokość pigułki to jedyny jej wymiar, który
nie zmienia się w żadnym stanie, więc „jedna długość ciała" jest jednostką, którą ten projekt już
ma. Próg bliskości krawędzi to ta sama liczba: jeśli jesteś dość blisko krawędzi, żeby z niej
przyjść, mieścisz się w dystansie, który na dojście pokonujesz.

**Krzywe są jawne, bo nazwane są za słabe.** Wejście decelerates `(0, 0, 0.2, 1)`, wyjście
accelerates `(0.4, 0, 1, 1)` — standardowy odczyt czegoś, co przybywa, kontra czegoś, co zostaje
odprawione. Nazwany `.easeOut` to `(0, 0, 0.58, 1)`: zmierzone przez 0.6 s daje 28 % drogi
w pierwszej szóstej czasu, wobec 48 % dla tej krzywej, a różnica między tymi dwiema liczbami to
różnica między ruchem, który ma kształt, a ruchem czytanym jako liniowy.

**Wolny fade z §11 zostaje odwrócony: jedna długość, jedna krzywa, jedna grupa animacji.** Tamta
decyzja dawała fade'owi 1.2 s, żeby pigułka „materializowała się, zamiast przybywać", a slide'owi
własną, krótszą krzywą. W użyciu czytało się to jako **dwa zdarzenia zamiast jednego**: na wejściu
pigułka kończyła ruch i dalej jaśniała w bezruchu, a na wyjściu przesuwała się, zatrzymywała i
dopiero potem gasła do końca. Ruch, którego części kończą się w różnych momentach, nie ma jednego
gestu do odczytania — i został zgłoszony, słusznie, jako drętwy.

Zostaje **200 ms**, jedna krzywa i **jedna `NSAnimationContext.runAnimationGroup` na obie
właściwości**, więc krycie i pozycja mają ten sam start, tę samą długość i to samo tempo. Zmierzone
na przebiegu wejścia: 0.46/0.45, 0.69/0.69, 0.85/0.84, 0.97/0.96 — slide i fade rozjeżdżają się
najwyżej o jeden punkt procentowy i lądują razem. Intencję §11 obsługuje to lepiej niż długi fade:
pigułka przestaje prosić o uwagę dlatego, że jest **krótka**, a nie dlatego, że jest powolna.
Ścieżka Reduce Motion idzie tą samą długością, tylko bez przesunięcia.

Reguły są trzy. **Jedna oś, nigdy dwie**: wejście po przekątnej to inny rodzaj ruchu — rozdawana
karta — i podwaja drogę, którą oko musi wchłonąć. **Remis rozstrzyga pion**, bo domyślne ułożenie
to róg z równymi odstępami na obu osiach, czyli remis jest przypadkiem typowym; pion jest na tej
platformie idiomem OSD, a poziom to oś, wzdłuż której pigułka rośnie, więc rezerwacja go dla
resize'ów trzyma oba ruchy rozróżnialnymi. **Dalej niż 48 pt od każdej krawędzi — sam fade**, bo
nie ma wtedy krawędzi, z której można by przyjść. `.centre` nie jest przypadkiem szczególnym i to
jest sedno: `centre` mówi, w którą stronę pigułka **rośnie**, a nie w którą się rusza — wyśrodkowana
poziomo, ale zaparkowana u góry, ma dwanaście punktów odstępu i zjeżdża w dół; wyśrodkowana na obu
osiach ma odstępy w setkach punktów i tylko się wypala. Oba wychodzą z geometrii, bez gałęzi.

**Reduce Motion i `reduceEffects` gaszą jedno i drugie** — ruch jest efektem — zostawiając fade na
0.4 s / 0.3 s i zero przesunięcia.

Doszły: `HUDRenderState` (z `HUDColor` i `HUDEasing`), `HUDTransition` (z `Schedule`),
`HUDPlacement.entryOffset`, `HUDContentView.renderState(for:)`, `.retarget(_:)`, `.advance(to:)`,
`.settle()`, `.adopt(_:)`, `.currentSize`, `.currentCornerRadius`, `.lastChangeMovedScale` oraz
dwa zestawy testów. Przestały istnieć: `HUDContentView.update(_:)` i animowany wariant
`HUDController.resizeToFit(animated:)`. `make hud-preview` rysuje trzecie pasmo — pięć klatek
przejścia `PRACA → PAUZA` przepuszczonych przez tę samą czystą funkcję, którą aplikacja woła
sześćdziesiąt razy na sekundę.

## 17. Tryb szybki nie dotyka prawdziwych danych (2026-09-19)

**`ELAPSE_FAST=1` zniszczył użytkownikowi sesję i to nie był wypadek, tylko brakująca granica.**
Tryb szybki dzieli każdy próg przez sześćdziesiąt, żeby dało się przejść cały dzień w minutę —
czyli jest **inną aplikacją**: kończy sesję po pięciu sekundach ciszy, liczy przerwy, których nie
było, i zapisuje to wszystko, bo przetrwanie restartu to cała robota `StateStore`. Wskazany na
prawdziwy magazyn, a tak było, jeden przebieg debugowy sięga w realny dzień użytkownika i go kasuje.
19 września o 12:14 uruchomienie w trybie szybkim zamknęło żywą, 68-minutową sesję dziewięć sekund
po starcie — `sessionEnded reason:break seconds:4058.67` — a potem przez minutę dopisywało
kilkunastosekundowe sesje i przerwy. Cofnięcia nie ma, bo te dane są z definicji tym, co przeżywa.

**Reguła jest jedna i bez wyjątków: przebieg przyspieszony nie dzieli z prawdziwym niczego.**
`StorageLocation` to jedyne miejsce, które o tym decyduje, i pytają go wszystkie trzy magazyny:
liczniki (`state.json`) i dziennik (`events.jsonl`) idą do `~/Library/Application Support/
Elapse (fast)`, a preferencje do suity `dev.kedrzu.Elapse.fast`. Katalog jest rodzeństwem, a nie
tymczasowym, bo stan trybu szybkiego ma przeżywać własny restart — to połowa tego, co w tym trybie
jest do sprawdzenia. Preferencje idą osobno, żeby przebieg debugowy nie przeparkował prawdziwej
pigułki, nie zmienił rozmiaru pisma i nie odpowiedział za użytkownika na pytanie pierwszego
uruchomienia. Kosztem jest to, że tryb szybki startuje z ustawień fabrycznych — co i tak jest
właściwym domyślnym zachowaniem, gdy celem jest odtworzenie błędu.

**Gałąź jest jawnym argumentem, nie tylko odczytem środowiska.** Bundle testów dziedziczy
`ELAPSE_FAST` ze schematu `run`, więc test widzący wyłącznie tryb, w którym akurat leci, nie
powiedziałby nic o tym, który się wysyła. `supportDirectory(accelerated:)` i `defaults(accelerated:)`
są czyste i obie gałęzie da się sprawdzić z jednego procesu; wariant bez argumentu to cienka
nakładka nad `isAccelerated`. Przełącznik musi być opt-in — domyślne `true` znaczyłoby, że
wysyłana aplikacja pisze do piaskownicy i przy starcie wygląda, jakby wszystko zgubiła.

**Przebieg, który pisze gdzie indziej, mówi o tym na głos.** `StorageLocation.announce()` w
`main.swift` loguje przy starcie ścieżkę i domenę. Proces po cichu prowadzący drugi komplet ksiąg
jest gorszy niż taki, który nie prowadzi żadnych.

## 18. Uruchomienie jako pytanie o czas (2026-09-19)

**Reopen przestaje otwierać ustawienia.** Elapse nie ma ikony w Docku, więc drugie uruchomienie nie
tworzy drugiej instancji — Launch Services wysyła reopen do działającego procesu. Dotąd odpowiedzią
było okno ustawień, na zasadzie „żeby skonfigurować Elapse, otwórz Elapse”: afordancja, której nie
trzeba nigdzie odkrywać. Dzień używania pokazał, że odpowiada na inne pytanie, niż się zadaje.
⌘Space, cztery litery i Return to gest, którym pyta się *ile już przy tym siedzę*, a nie którym idzie
się zmieniać próg — te są w menu paska i pod prawym klikiem na pigułce, czyli tam, gdzie i tak się
po nie sięga. Reopen podnosi więc pigułkę na cztery sekundy i nic poza tym. Zimny start robi to samo,
bo bez ikony w Docku pigułka jest jedynym znakiem, że cokolwiek się wydarzyło.

**Cztery sekundy, nie trzy.** `peekGrace` to ogon zdarzenia — tyle zostaje po zamknięciu okna, które
pigułkę trzymało. Tu całym zdarzeniem jest rzut oka, a użytkownik dopiero po Return zaczyna szukać
wzrokiem rogu ekranu. Osobna stała, `flashDuration`, bo to osobna wielkość i zbieżność liczb byłaby
przypadkiem.

**Podgląd bez uchwytu.** Pozostałe powierzchnie trzymają pigułkę tak długo, jak są otwarte, i mają
gdzie odłożyć uchwyt. Uruchomienie nie ma: kończy się, zanim pigułka zdąży się pojawić. Stąd
`HUDPeek.flash(at:duration:)` — sam termin, żadnego uchwytu. Termin bierze `max` z istniejącym, więc
drugie odpalenie w trakcie przedłuża rzut oka, a nie ucina trwającego; a pod uchwytem nie robi nic,
bo termin schowany pod uchwytem to termin, który wypali dokładnie w chwili, gdy uchwyt puści.

**Pigułka nie ucieka spod kursora — i to był błąd, nie brakująca funkcja.** Karencja podglądu
wygasała w trakcie trzymanego menu kontekstowego i zdejmowała pigułkę razem z nim; to samo działo
się pod nieruchomym kursorem. `HUDPeek` znał dwie powierzchnie zewnętrzne (`.settings`, `.menu`)
i ani jednej rzeczy dziejącej się na samej pigułce. Doszły dwa uchwyty: `.hover` i `.contextMenu`.
Uchwyt menu zapada **przed** `popUp`, nie w `menuWillOpen` — między jednym a drugim jest tracking,
w który timer zdąży wejść. Puszcza go `menuDidClose`, a nie linijka po `popUp`, bo akcja pozycji nie
musi się wykonać przed powrotem z trackingu; „ukryj do następnej sesji” robi w tej akcji
`releaseAll()`, a spóźnione puszczenie uchwytu jest wtedy no-opem — `release` nie startuje karencji
dla czegoś, czego nikt nie trzymał.

**Hover wisi na dwelli, nie na pozycji kursora.** `isInteractive`, a nie `pointerIsInside()`:
pigułka, która pojawiła się pod kursorem akurat tam odłożonym, ma `dwellSuppressed` i nie łapie
uchwytu — inaczej odłożona myszka przypięłaby ją na resztę dnia. Kursor na pigułce znaczy więc to
samo, co znaczył dotąd: że ktoś na nią *najechał*.

**`setPeek` rozpada się na dwoje.** Uchwyt hover zapada w `setInteractive`, a to jest wołane z
`hide()`, do którego prowadzi `refresh()` — czyli rekurencja. `holdPeek` rusza wyłącznie stan
podglądu i jego timer; `setPeek` to `holdPeek` plus `refresh()`. Hover odświeżenia nie potrzebuje,
bo najechać można tylko na pigułkę, która i tak jest na ekranie. Do tego `hide()` puszcza uchwyt
hover z zerową karencją, zanim cokolwiek zacznie animować: trzysekundowa karencja rozpoczęta w
połowie znikania jest dla najbliższego ticku poleceniem „pokaż” i pigułka wraca w chwili, w której
skończyła wychodzić.

## 19. Dziewiętnaście języków z jednego katalogu (2026-09-21)

Wszystkie napisy szły przez `String(localized:defaultValue:comment:)` od pierwszego dnia —
`HUDStrings`, `MenuBarStrings`, `SettingsStrings`, jeden komunikat w `LoginItem`. Brakowało
dokładnie jednej rzeczy: katalogu. `Resources/Localizable.xcstrings` dokłada 48 kluczy w
osiemnastu językach obok polskiego: angielski, niemiecki, francuski, hiszpański, włoski,
portugalski (Brazylia), niderlandzki, szwedzki, czeski, ukraiński, rosyjski, turecki, arabski,
hindi, japoński, koreański i chiński w obu pismach.

**Językiem źródłowym jest polski, nie angielski.** `developmentLanguage` i
`CFBundleDevelopmentRegion` mówiły „en", a w `defaultValue` stały polskie zdania — czyli bundle
deklarował angielski i wydawał polszczyznę. To nie jest kosmetyka: język rozwojowy to ten, na który
system spada, gdy użytkownik nie mówi żadnym z listy. Zadeklarowany fałszywie, nie zmieniał wyniku
(polski leciał tak czy owak), ale zmieniał go z zamierzonego w przypadkowy. Teraz jedno i drugie
mówi `pl`, a `pl.lproj` w bundlu niesie te same słowa co `defaultValue`.

**`knownRegions` w `project.yml`, bo katalog sam nie wystarcza.** Xcode kompiluje z `.xcstrings`
tylko te lokalizacje, których region zna projekt — język dopisany do katalogu i niedopisany tam
znika po cichu na etapie budowania i nie ma po nim śladu ani w błędach, ani w bundlu. Po `make
build` w `Elapse.app/Contents/Resources` leży dziewiętnaście katalogów `.lproj`; to jest jedyny
dowód, że coś rzeczywiście dojechało.

**Cztery etykiety pigułki to tożsamości kolumn, nie tylko słowa.** `HUDContentView.Column.label`
jest tym, po czym `HUDRenderState.interpolated` poznaje, że kolumna „ta sama" po obu stronach
przejścia. Dwie etykiety o tej samej treści to dwie kolumny nie do rozróżnienia w animacji — a
niemiecki, włoski czy francuski chcą jednego słowa i na `PRZERWA`, i na `PAUZA`. Stąd `PAUSE` obok
`STOPP`, `PAUSA` obok `SOSPESO`, `PAUSE` obok `ARRÊT`. To nie jest kwestia gustu tłumacza i nie
wolno jej zostawić jego uznaniu, więc pilnuje tego test.

**Czego nie tłumaczymy.** Nazwy „Elapse" — jest ta sama wszędzie. Sufiksów `h` i `m` w
`TimeFormatter`: wchodzą w `widthTemplate`, czyli w szerokość, na której trzyma się zakotwiczenie
licznika, a szersza jednostka ruszyłaby tę jedną liczbę, która ma stać nieruchomo. Ścieżki
`/Applications` i polecenia `make install` — to nie są zdania, tylko rzeczy do wpisania.

**`LocalizationCatalogueTests` czyta bundle, nie źródło.** Skompilowane `Localizable.strings`
wyjęte z `.lproj`, a nie `.xcstrings` z repozytorium: katalog, który się parsuje, a nie dojeżdża do
bundla, ma tu upaść. Czwórka niezmienników — każdy język ma dokładnie ten sam zestaw kluczy co
źródło, żaden nie niesie pustego napisu, każdy `%@` przeżywa tłumaczenie, cztery etykiety HUD są w
każdym języku różne. Żaden z nich nie sprawdza *treści* tłumaczenia; czy `PRACA` to lepiej `WORK`
czy `ARBEIT`, test nie rozstrzygnie, a przypięte po jednym zdaniu na język zamieniłyby każdą
poprawkę słowa w poprawkę testu.

**Arabski działa, ale się nie odbija.** Tekst kształtuje się poprawnie — to robi CoreText — lecz
kolumny pigułki są układane ręcznie od lewej do prawej i w RTL nie zmieniają kolejności. Okno
Ustawień, jako SwiftUI, odbija się samo. Lustro dla pigułki to osobna robota w `HUDContentView`.

---

## 20. Przerwa, której nikt nie odtykał (2026-09-21)

**Objaw.** Sesja poniżej progu, odejście od komputera — i pigułka nie pokazuje się ani na pauzę,
ani na przerwę. Wygląda jak reguła „przerwa wymaga wcześniej widocznej pigułki pracy". Takiej
reguły nie ma i nigdy nie było: §11 mówi wprost, że przerwa pokazuje się **zawsze**, `publish()`
sprawdza `breakSince` przed progiem, a test `aBreakAppearsWhenTheCounterFreezes` tego pilnuje.
Korelacja z progiem była prawdziwa, ale przyczyna odwrotna — to nie strażnik, to **brak
fallbacku**. Gdy `breakSince` przepadło, `publish()` spadało na `earnedPill`: przy sesji ≥ 45 min
na `.session`, więc coś na ekranie było i usterki nie dało się zobaczyć; przy krótszej — na
`.hidden`.

**Cisza między dwoma tickami przepadała w całości.** Obsłużona była tylko cisza ≥ `realBreak`,
przez `endSessionIfAny`. Cisza w przedziale `[pause, realBreak)`, która zaczęła się i skończyła
między dwoma tickami, nie trafiała nigdzie: `advance` nie wywoływało `endSessionIfAny` (luka za
krótka), a `setLastInput` zdążyło przestawić `lPrev` na input kończący, więc `publish` widziało
już tylko świeży input. Znikała bez pigułki **i bez pary `breakStarted`/`breakEnded` w dzienniku** —
czyli dziennik zapisywał co innego w zależności od tego, gdzie akurat wypadły ticki. Drugą drogą
w tę samą dziurę było `resolveAbsenceIfPossible`, które mierzy `away` od `absentSince`, a nie od
`lPrev`: ekran gasnący po minucie bezczynności oddawał pierwsze sekundy ciszy, a `suggestedInterval`
prosił wtedy o jedno wybudzenie za pięć minut.

**Naprawa siedzi w `setLastInput`, nie w `advance`.** To jedyne miejsce, przez które przechodzą
obie drogi, i ostatni moment, w którym oba końce ciszy są jeszcze w ręku — przed przestawieniem
`lPrev` i `lastInputWall`, w których `beginBreakDisplay` się kotwiczy. Nowy parametr `credited`
niesie kredyt, który ten tick zdążył już dopisać do licznika: bez niego „sesja przerwana" wchłania
pracę wykonaną *po* ciszy. `advance` go przekazuje, `resolveAbsenceIfPossible` nie ma czego —
i właśnie dlatego jego zamrożony licznik jest już uczciwą odpowiedzią.

**Linger liczy się od pierwszej klatki, nie od powrotu.** `breakEndedAt` jest kotwiczone w instancie
realnego inputu, czyli zawsze w przeszłości, a linger biegł od niego — więc warunek gaszenia
sprowadzał się do „bezczynność ≥ 8 s w ticku, który zauważa powrót ⇒ skasuj". Osiem sekund jest
mniej niż kadencja ticka przy zgaszonym ekranie (sześćdziesiąt), więc projekt kasował przerwy,
których sam nie zdążył obejrzeć — a w wersji miękkiej dawał im ułamek z ośmiu sekund, pod fade'em,
który zajmuje jedną piątą. Trzecia kotwica, `breakShownAt`, mierzy czas **ekranu**; termin to
`max(powrót, pierwsza klatka) + linger`. W zwykłym przebiegu późniejszy jest powrót, więc nic się
nie zmienia.

**`breakSeenLive` jest osobnym polem, a nie pytaniem o `breakShownAt`.** To nie jest ozdobnik.
`.session` w odpowiedzi na powrót z pauzy ma sens tylko jako *ogon pojawienia się* — pigułka
mówiła przed chwilą PAUZA. Predykat czytający znacznik wprost przewracałby się sam: pauza odkryta
po fakcie pokazałaby PAUZA przez jedną klatkę, zdobyła znacznik i w następnej uznała, że była na
ekranie od zawsze — przeskakując na PRACA na oczach użytkownika. Odpowiedź zapada raz, w chwili
powrotu, kiedy jest jeszcze prawdziwa. Z tego samego powodu pauza odkryta po fakcie zachowuje
własne słowo (`.paused`) zamiast pożyczać słowo przerwy: pigułka odpowiadająca PRZERWA na cztery
minuty ciszy, która niczego nie zabiła, to dokładnie błąd, przeciwko któremu napisano §13.

**`breakRecall` = 120 s to granica gwarancji, nie jej wyjątek.** Gwarancja brzmi „każda przerwa
dostaje swoje sekundy", a nie „dostaje je, kiedykolwiek ją zauważymy": podsumowanie ma sens,
dopóki powrót, który opisuje, jest ostatnią rzeczą, jaka się wydarzyła. Tę decyzję podejmowało
dotąd `endBreakDisplay`, tyle że granicą był tam sam linger. Dwie minuty, a nie jedna, bo najgorsze
*normalne* spóźnienie ticka to sześćdziesiąt sekund plus piętnaście leeway — granica ciaśniejsza
zjadałaby dokładnie te przypadki, dla których powstaje. Wyłączona z `accelerated(by:)`, jak oba
lingery i z tego samego powodu.

**Próg pauzy zostaje na dwóch minutach.** Koszt opisany w §11 — pigułka zjawia się także po ciszy
spędzonej na czytaniu — jest zaakceptowany świadomie, bo „zawsze" znaczy zawsze.

## 21. Jedno okno: Historia i Ustawienia (2026-09-24)

**Z okna ustawień zrobiło się okno aplikacji.** Pasek boczny z dwoma miejscami, jak w Ustawieniach
systemowych, bez podsekcji — przy tej szerokości wszystkie karty ustawień widać naraz. Własny
układ, nie `NavigationSplitView`: systemowy pasek przynosi własny materiał, kolor zaznaczenia
i przycisk zwijania, a to okno jest powierzchnią pigułki w większym rozmiarze. Pasek jest o krok
ciemniejszy od okna (`#161618`), a na jego dole stoją te same dwie liczby, co w pigułce.

**Rozmiar zmienia układ, nie skalę.** Domyślnie 1120 × 804, minimum 820 × 640, rama zapamiętana
przez `setFrameAutosaveName`. Od 860 pt treści (licząc bez paska) karty idą w dwóch kolumnach,
poniżej w jednej. Wąska Historia chowa ŚREDNIĄ, OD – DO i kartę tygodnia — zostaje to, co odpowiada
na „jak minął dzień”. Oś dnia zawsze bierze pełną szerokość: szersze okno daje czytelniejsze
godziny, nie większe liczby.

**Pigułka peekuje tylko na zakładce Ustawień.** Powód z §15 dotyczy ustawień — połowa z nich opisuje
pigułkę — a nie okna. Historia nic w pigułce nie konfiguruje, więc jej nie rusza. Za to samo okno,
dopóki jest widoczne, ścina kadencję ticka do sekundy, tak jak robi to widoczna pigułka: licznik
w pasku bocznym stojący po piętnaście sekund wyglądałby na zawieszony.

**Historia czyta dziennik, nie nowy magazyn.** `SessionHistory` odtwarza sesje z dziennika zdarzeń
tolerancyjnie, bo dziennik był pisany pod przetrwanie restartu, a nie jako pamiętnik:

- zdarzenia sortowane po `at` z zachowaniem kolejności pliku przy remisach (recovery dopisuje
  koniec sesji przed `appStarted` przebiegu, który go pisze);
- `sessionStarted` bez zamknięcia (crash, reboot przez granicę doby — `StateRecovery` nie pisze
  wtedy `closedSession`) kończy się na ostatnim zdarzeniu, jakie dziennik o niej słyszał;
  `appStarted` nie jest takim dowodem, bo czysty restart sesję podtrzymuje;
- długość sesji to `seconds` z `sessionEnded` — praca, nie zegar; pauza wydłuża rozpiętość na osi,
  a nie liczby. Praca dłuższa niż własna rozpiętość (zdarza się w najwcześniejszych logach) jest
  przycinana do rozpiętości;
- sesje krótsze niż minuta to szum i nie trafiają do Historii;
- bieżąca sesja przychodzi z silnika (`sessionStartedWall` + licznik) i zastępuje otwartą w logu;
- sesja należy do dnia logicznego, w którym się zaczęła — lista, która przecina sesję na granicy
  doby, pokazywałaby dwie sesje, których nikt nie odbył.

Dziennik czytany jest raz na otwarcie okna; potem model dostaje każde nowe zdarzenie wprost
z `engine.onEvent`, a bieżącą sesję z każdego snapshotu.

**Dziennik: plik na dzień, bez retencji.** Czternaście dni wystarczało do przetrwania restartu, ale
nie Historii — kalendarz miesiąca z dwoma tygodniami danych byłby w połowie pusty, a każdy limit
jest tylko odroczeniem tego samego problemu. Zamiast `events.jsonl` z rotacją jest katalog
`events/` z plikami `RRRR-MM-DD.jsonl`, nazwanymi datą ISO, więc sortują się jak napisy:

- zdarzenie trafia do pliku **daty swojego `at`** w lokalnej strefie, nie daty zapisu — koniec
  sesji dopisany przez recovery rano należy do wczoraj. Nie do dnia logicznego: jego godzina
  startu jest ustawieniem i mogłaby się przesunąć pod już nazwanymi plikami;
- `last` (znacznik zatrzymania przy starcie) czyta od najnowszego pliku wstecz i kończy na pierwszym
  trafieniu; stary znacznik i tak niczego nie poręczy, bo `StateRecovery` ufa tylko temu, który
  pasuje do snapshotu;
- stary `events.jsonl` jest rozdzielany jednorazowo przy starcie (`migrateLegacyLog`), linie
  przepisywane co do bajtu, a plik usuwany dopiero, gdy wszystkie dni są na dysku. Migracja
  przerwana w połowie kończy się przy następnym starcie: linia już obecna w pliku dnia nie jest
  zapisywana drugi raz.

**Oś dnia liczy godziny z tarczy zegara**, nie od północy: w dzień zmiany czasu dziesiąta jest
dziewięć godzin po północy, a ma stać pod etykietą `10`. Zakres 9–23 rozciąga się, gdy dzień wyszedł
poza niego, nigdy nie kurczy — dwa dni obok siebie mają tę samą godzinę w tym samym miejscu.

**Próg „długiej” sesji to próg pigułki.** Pełny bursztyn na osi i na liście znaczy „pigułka się
pojawiła”; lista rysuje paski w skali dwóch progów, więc próg jest linią przez środek. Kalendarz
barwi się czterema stopniami (`DayIntensity`: do 2 h, 2–4 h, 4–6 h, 6 h+), bo rampa ciągła
robiłaby z pięciu i pięciu i pół godziny dwa różne dni.

**`make history-preview`** renderuje prawdziwe okno na zmyślonym wrześniu (w tym dzień 21 IX
z `design.pen`, sesja po sesji), przepuszczonym przez ten sam `SessionHistory`. `make
settings-preview` renderuje teraz całe okno, nie samą kolumnę. Oba w rozmiarze domyślnym
i minimalnym.

## 22. Jedno „otwórz”, z każdego miejsca (2026-09-24)

**Okno dostało drzwi na miarę tego, czym się stało.** Drogi do niego zostały z czasów, gdy
prowadziły do rzadko odwiedzanych ustawień: dwa kliknięcia w menu barze, Spotlight tylko migał
pigułką (§18), a klik w pigułkę celowo nic nie robił. Od §21 okno jest główną powierzchnią aplikacji
— Historia, a w pasku bocznym te same dwie liczby co w pigułce — więc trzy gesty, którymi się po
Elapse sięga, robią teraz to samo: otwierają je jednym ruchem, na zakładce pokazanej ostatnio.

**Ikona w pasku: lewy klik to okno, prawy to menu.** Konwencja narzędzi z menu baru. Lewy klik przy
oknie z przodu i aktywnym zamyka je — przełącznik; przy oknie schowanym za cudzym wyciąga je na
wierzch, bo ten klik prosi o okno, a nie o jego zamknięcie. Prawy klik i ⌃klik pokazują to samo menu
co dotąd. Menu jest pożyczane przyciskowi tylko na czas kliknięcia (`item.menu = menu;
performClick; item.menu = nil`) zamiast `popUp`, bo to ścieżka, którą AppKit idzie dla elementu
z własnym menu: to samo podświetlenie, ta sama pozycja i ta sama para `menuWillOpen`/`menuDidClose`,
która trzyma pigułkę (§15).

**Reopen otwiera okno — odwrócenie §18.** Tamten argument był dobry: ⌘Space, cztery litery i Return
to pytanie *ile już przy tym siedzę*, a nie chęć zmiany progu. Tyle że dziś pasek boczny okna
odpowiada na to pytanie tak samo jak pigułka, a obok stoi cały dzień i historia. Zimny start się nie
zmienia: dalej podnosi tylko pigułkę, bo okno przy każdym logowaniu byłoby natrętne, a `make install`
otwierałby je przy każdej przebudowie.

**Klik w pigułkę otwiera okno — odwrócenie zasady „klik nic nie robi”.** Argumentem był model
mentalny, którego użytkownik miałby się uczyć. „Kliknij rzecz, żeby otworzyć jej aplikację” to model,
który każdy już ma — tak działa baner powiadomienia i Live Activity. Pojedynczy, nie podwójny: dwell
180 ms (§10) już odsiewa kliknięcia „po drodze”, a próg 3 pt odróżnia klik od przeciągnięcia.

**Przy okazji: klik zostawiał po sobie przeciąganie.** `mouseDown` zgłasza początek przeciągania,
zanim wiadomo, czy mysz się ruszy, a `mouseUp` bez ruchu nie zgłaszał niczego. Kontroler zostawał
z `dragMouseStart` i `frameOwner == .drag`: `pollHover` nigdy nie rozbrajał pigułki („never disarm
mid-drag”), więc uchwyt `.hover` trzymał ją na ekranie, a przejścia stały zablokowane do następnego
przeciągnięcia. Teraz oba zakończenia gestu przechodzą przez `endGesture()`.

**Wyjście w oknie.** Skoro lewy klik w pasku nie pokazuje już menu, „Zakończ” jest tam prawym
klikiem, a o prawym kliku nie każdy pomyśli. Na dole paska bocznego stoi więc cichy wiersz
„Zakończ Elapse” (ikona `power` z Lucide) w stylu niezaznaczonej pozycji nawigacji. Idzie ścieżką
⌘Q: `terminate` → `applicationWillTerminate` → `appStopped` → zapis stanu.

**Menu pigułki mówi po polsku.** Było po angielsku w polskiej apce; teraz bierze słowa
z `MenuBarStrings` (dwa nowe klucze: `menu.hideUntilNextSession`, `menu.resetPosition`) i zaczyna od
„Historia…” i „Ustawienia…”, jak menu paska.

## 23. Aplikacje wykluczone (2026-10-05)

Michał chciał móc wskazać aplikacje, w których czas nie jest pracą: dopóki taka jest na pierwszym
planie, jej inputy nie mają przedłużać sesji, a Elapse ma uznać, że trwa przerwa.

**Twardy powód nieobecności, nie filtr na idle.** Pierwsza myśl — udawać, że inputów w wykluczonej
aplikacji nie było — dawałaby jej dwie minuty karencji liczonej jako praca, a dopiero potem pauzę.
Tymczasem przełączenie na odtwarzacz *dowodzi*, że praca się skończyła, dokładnie tak jak zamknięta
pokrywa. Stąd `AbsenceReason.excludedApp`: licznik staje w chwili przełączenia (`graceAtFreeze`
wynosi praktycznie zero, bo samo przełączenie jest inputem), pobyt krótszy niż `realBreak` to pauza
i sesja trwa, dłuższy kończy ją jak każda przerwa. Twardy, nie miękki, z dwóch powodów: jest
odpytywany przy każdym ticku jak blokada ekranu, więc nie może się zestarzeć, a input w trakcie to
dokładnie ten input, który ma się nie liczyć — `unbroken` w `tick()` nie może go brać za dowód
powrotu. Persystencja i `StateRecovery` nie wymagały zmian: to po prostu nieobecność
z `awaySinceWall`.

**Ekran nie jest wyłączony.** `screenIsOff` pomija ten powód. Użytkownik patrzy w ekran, więc
pigułka mówi to, co przy zwykłej ciszy — PAUZA, potem PRZERWA z licznikiem — a nie przechodzi
w tryb ekranu, którego nikt nie widzi.

**Odczyt przy ticku, notyfikacja tylko popędza.** `FrontmostAppSource` to piąty seam; silnik sam
decyduje, czy bundle ID jest na liście (`excludedBundleIDs`), więc reguła jest testowalna bez AppKit.
`NSWorkspace.didActivateApplicationNotification` robi tylko `kick()`, żeby zamrożenie przypadło na
chwilę przełączenia, a nie na najbliższy tick — przy schowanej pigułce nawet 15 s później.

**Lista w Ustawieniach.** Karta WYKLUCZENIA: zdanie wyjaśnienia, wiersz na aplikację (ikona, nazwa,
„Usuń”), menu „Dodaj aplikację” z uruchomionymi aplikacjami (tylko `.regular` — agentów z paska menu
i tak nie da się mieć z przodu) i „Inna…” z `NSOpenPanel`. Zapisywany jest bundle ID i nazwa, żeby
lista miała co pokazać po odinstalowaniu aplikacji.

**Prywatność bez zmian.** Aplikacja z przodu jest czytana tylko do porównania z listą; nie trafia do
dziennika ani do `state.json`.

### Uruchomiona, nie na pierwszym planie (2026-10-07)

Pierwsza wersja nie przetrwała pierwszego serialu. Michał oglądał w VLC i dostał dokładnie to, co
opisano wyżej: pigułkę nad filmem, najpierw PAUZA, potem PRZERWA. Przy sesji powyżej progu pigułka
sesji wisiała tam od pierwszej sekundy. Druga rzecz wyszła przy rozmowie: przełączenie na chwilę do
innej aplikacji albo otwarcie następnego odcinka zostawiało między dwiema przerwami dwuminutowe
„sesje pracy”. Trzecia: z zewnątrz nie dało się odróżnić, czy wykluczenie w ogóle zadziałało, bo
film oglądany bez dotykania klawiatury i zwykła cisza wyglądają tak samo.

**Wyzwalaczem jest to, że aplikacja działa.** `FrontmostAppSource` ustąpił `RunningAppsSource`
(`NSWorkspace.runningApplications`), a notyfikacje `didLaunchApplication`/`didTerminateApplication`
robią tylko `kick()`. Kto pracuje, nie potrzebuje odtwarzacza w tle. Cena: VLC nie kończy się po
zamknięciu okna, więc dopóki nie ma ⌘Q, wszystko jest przerwą. Napis na karcie mówi to wprost.

**Pauza od startu, przerwa po `IDLE_PAUSE`.** Licznik staje w chwili uruchomienia, jak dotąd, ale
sesja kończy się po progu pauzy (2 min), a nie przerwy. `absenceBreakThreshold` w silniku podmienia
próg w trzech miejscach: koniec sesji w `tick()`, wybudzenie w `suggestedInterval`, stan w
`publish()`. Dwie minuty to wystarczający debounce na zajrzenie do odtwarzacza. Przerwa po pięciu
zostawiałaby sesje-ogryzki między odcinkami. `resolveAbsenceIfPossible` zostaje przy
`REAL_BREAK_THRESHOLD`: powód jest tam już zdjęty, a sesję i tak zamknął wcześniejszy tick.

**Pigułka znika, menu bar liczy.** Akapit „Ekran nie jest wyłączony” wyżej jest nieaktualny.
`EngineSnapshot.excludedAppRunning` to osobny bit, nie `.hidden`. `presentation` zostaje prawdziwa,
więc menu bar pokazuje glif przerwy i jej minuty, a latch „ukryj do następnej sesji” nie bierze
filmu za koniec sesji. `HUDPeek` chowa pigułkę, dopóki bit stoi. Peek, czyli otwarte okno albo
flash przy starcie, nadal wygrywa. Kadencja w tym czasie to pełne minuty, bo patrzy tylko menu bar.

**Podsumowanie po powrocie.** Póki aplikacja działa, silnik nie ustawia `breakShownAt`, więc po ⌘Q
przerwa przechodzi istniejącą ścieżką „odkrytej po fakcie” i pigułka pokazuje na `breakLinger`, ile
trwała. Wypad krótszy niż `IDLE_PAUSE` w ogóle nie zaczyna wyświetlania przerwy, więc nie zostawia
nic.

**Dziennik mówi dlaczego.** `breakStarted` dostaje `reason: "excludedApp"`, bez nazwy aplikacji.
To jedyny sposób, żeby po fakcie sprawdzić, że wykluczenie zadziałało.

## 24. Menu bar bez ikony w pracy (2026-10-09)

**W pracy sam czas.** Glif przed licznikiem mówi, *który* to licznik, a przez cały dzień jest to
licznik sesji — zegar stał tam więc bez żadnej informacji. Teraz w pracy w pasku jest samo `12m`.
Glif pojawia się tylko wtedy, gdy liczba zmienia znaczenie: znak pauzy przy `.onBreak(.paused)`,
kubek przy każdej innej przerwie. Podział jest ten sam co `HUDModel.symbol(for:)`, a obrazki to te
same pliki Lucide co w pigułce, przerobione na template image — wcześniejszy `figure.walk` z SF Symbols
był trzecim znakiem na tę samą chwilę.

**Zegar wraca, gdy czas jest wyłączony.** Item bez tytułu i bez obrazka ma zerową szerokość, a to
jedyny uchwyt do okna, kiedy pigułka jest schowana. Przy wyłączonym liczniku w pracy zostaje więc
zegar z wahadłem; w pauzie i przerwie — ich glif.
