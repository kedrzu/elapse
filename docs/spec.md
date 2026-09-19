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

Dowiedziona nieobecność (sen systemu, sen ekranu, ekran blokady, przełączenie użytkownika) wchodzi
od razu w `SHORT_IDLE`, z pominięciem karencji `IDLE_PAUSE`, i przechodzi w `REAL_BREAK` po tym samym
progu `REAL_BREAK_THRESHOLD`. Szczegóły w §10.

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
się wyłączyć jednym przełącznikiem. Do ustawień nadal prowadzą trzy drogi: menu paska, prawy klik na
HUD i ponowne uruchomienie aplikacji (reopen otwiera ustawienia).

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
wybierał `BreakKind.returned`, który rysuje się etykietą przerwy, glifem `footprints` i chłodnym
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
