# Elapse

Pasywny monitor ciągłego siedzenia przy Macu. Liczy, jak długo pracujesz **bez porządnej przerwy**,
i po przekroczeniu progu pokazuje małą, półprzezroczystą pigułkę w rogu ekranu:

```
╭──────────╮
│  47:18   │   ← bieżąca sesja
│   4h12   │   ← dzisiaj łącznie
╰──────────╯
```

Licznik dalej rośnie. Nic nie miga, nic nie blokuje ekranu, nic nie trzeba kliknąć.

## Zasada naczelna

**Zero ręcznej obsługi w normalnym użyciu.** Kryterium sukcesu: da się używać Elapse przez cały dzień
i nie wykonać ani jednej świadomej czynności w jego interfejsie.

Nie ma: Start/Stop, projektów, tagów, timesheetów, potwierdzania przerw, „Skip break”, okien modalnych,
wymuszonego countdownu.

## Czym Elapse **nie** jest

- nie jest Pomodoro (sztywne cykle nie znoszą nieregularnego trybu pracy),
- nie jest time trackerem (nie interesuje go, **nad czym** pracujesz),
- nie jest aplikacją do zarządzania produktywnością.

Jedyny cel: **przywrócenie świadomości upływu czasu**, kiedy zaczynasz siedzieć za długo.
Na życzenie — i tylko na życzenie — obok czasu staje druga liczba: co z tego czasu wyszło
(zob. [Dorobek dnia z GitHuba](#dorobek-dnia-z-githuba)).

## Model aktywności

Źródłem prawdy jest systemowy idle time macOS (`CGEventSourceSecondsSinceLastEventType` ze stanem
`hidSystemState`) — bez event tapów, bez logowania klawiszy, **bez jakichkolwiek uprawnień TCC**.

| Idle | Stan | Efekt |
|------|------|-------|
| `< 2 min` | `ACTIVE` | `continuousWorkTime` rośnie |
| `2–5 min` | `SHORT_IDLE` | licznik stoi, sesja **nie** jest resetowana |
| `>= 5 min` | `REAL_BREAK` | `continuousWorkTime = 0`, HUD znika, sesja trafia do statystyk **skrócona do ostatniego inputu** |
| pierwszy input po przerwie | — | nowa sesja startuje sama, od zera |

Rozdzielenie 2/5 min jest celowe: dwie minuty czytania dokumentu to nie przerwa, pięć minut ciszy to
sensowne przybliżenie odejścia od biurka.

Karencja jest łaskawością dla **trwającej** sesji, nie premią do jej zapisanej długości. Dopóki sesja
żyje, te dwie minuty liczą się jako praca — wracasz przed piątą minutą i nic nie tracisz. W chwili gdy
cisza okaże się przerwą, są cofane: do `longestSessionToday` i do sumy dziennej trafia czas do
**ostatniego realnego inputu**. Praca od 9:00 do 9:20, potem odejście, daje sesję 20 minut, nie 22.

Czas liczony jest z różnicy timestampów, nie przez `+1` na tick. Naiwna reguła („jeśli idle poniżej
progu, dodaj deltę”) zawyża czas przy każdym spóźnionym ticku: tick po 600 sekundach dopisałby
600 sekund „pracy” za 600 sekund nieobecności. Elapse niesie moment ostatniego inputu z obu końców
okna i rekonstruuje, co się naprawdę wydarzyło — ten sam tick zalicza dokładnie 120 sekund karencji,
a przy uznaniu przerwy oddaje je z powrotem.

Zegar jest monotoniczny (`CLOCK_MONOTONIC_RAW`, który **liczy podczas snu systemu**), więc korekty NTP,
zmiany strefy czasowej i DST nie mogą zaburzyć liczników.

### Kiedy Elapse przestaje liczyć

Poza zwykłą bezczynnością licznik **zamraża natychmiast** każde zdarzenie, które dowodzi
nieobecności: sen systemu, sen ekranu, zablokowany ekran i przełączenie na innego użytkownika.
Natychmiast, bo dwuminutowa karencja jest dla kogoś, kto czyta przy biurku, a nie dla zamkniętej
pokrywy. **Przerwą** taka nieobecność staje się dopiero po tych samych 5 minutach co cisza na
klawiaturze — zamknięcie laptopa na minutę, żeby przesiąść się na inne krzesło, to nie jest przerwa.

Na poziomie **zapisanej** długości sesji nieobecność i cisza kończą się dziś tym samym: obie tną sesję
na ostatnim inpucie. Różnica została tam, gdzie widać ją na żywo — przy ciszy licznik rośnie jeszcze
przez dwie minuty karencji, przy zamkniętej pokrywie zamarza od razu. Dlatego nieobecność oddaje przy
przerwie tylko tyle karencji, ile zdążyła policzyć: pokrywa zamknięta 40 sekund po ostatnim kliknięciu
oddaje 40 sekund, a nie ryczałtowe dwie minuty.

To nie są dodatki — licznik idle jest **systemowy**, więc bez strażnika konsoli pisanie drugiej osoby
dopisywałoby się do Twojego czasu, a wpisanie hasła na ekranie blokady zerowałoby bezczynność.

Nieobecność kończy dopiero **pierwszy input**, nie sama notyfikacja wybudzenia. Dzięki temu czas
liczy się tą samą arytmetyką co przy zwykłej bezczynności, dark wake nie cofa odliczania przerwy,
a zgubiona notyfikacja `didWake` nie potrafi zamrozić licznika na stałe. Sen systemu i sen ekranu
nie mają odpytywanego odpowiednika, więc same z siebie nie podtrzymują nieobecności — robią to
tylko ekran blokady i stan konsoli, czytane z sesji okienkowej przy każdym ticku.

Zamknięta pokrywa z podpiętym monitorem zewnętrznym nie generuje żadnego z tych zdarzeń i **słusznie
liczy się dalej** — wtedy po prostu pracujesz na drugim ekranie.

### Aplikacje wykluczone

W Ustawieniach (karta WYKLUCZENIA) można wskazać aplikacje, które nie są pracą — odtwarzacz,
prywatny komunikator. Dopóki któraś z nich jest uruchomiona (nie musi być na pierwszym planie),
Elapse nie liczy pracy: licznik staje w chwili uruchomienia, input w tym czasie niczego nie dowodzi,
pigułka znika, a menu bar liczy przerwę. Pobyt krótszy niż próg pauzy (2 min) to pauza i sesja trwa
dalej, dłuższy ją kończy. Po zamknięciu aplikacji (⌘Q) pigułka pokazuje, ile trwała przerwa.

## HUD

Poziomy mikro-panel: kwadratowy kafel ze stanem, obok kolumny `ETYKIETA / liczba` rozdzielone
pionowymi włosowymi kreskami.

```
┌─────────────────────────────────────┐
│  ⧖   PRACA     │  DZIŚ              │
│      45:00     │  4h 07m            │
└─────────────────────────────────────┘
```

- widoczny dopiero po progu (domyślnie 45 min) i od razu kompletny — nic przed progiem,
- **na żądanie pokazuje się także przed progiem**: kiedy otwarte jest okno ustawień albo
  rozwinięte menu ikony w pasku, pigułka wychodzi na wierzch i zostaje jeszcze trzy sekundy po
  ich zamknięciu. Podgląd nadpisuje i próg, i „ukryj do następnej sesji" — a po nim jedno i
  drugie wraca nietknięte,
- **wysokość jest stała we wszystkich stanach** (65 pt przy domyślnym rozmiarze), a szerokość rośnie
  w tę stronę, która nie rusza tego, co ustawiłeś: przy lewej krawędzi w prawo, przy prawej w lewo,
  a na środku ekranu w obie strony naraz — wycentrowana pigułka zostaje wycentrowana. O przydział
  decyduje podział ekranu na trzy części,
- układ czyta się **tak samo w każdym rogu ekranu** (kafel po lewej, kolumny w prawo), a liczba
  główna stoi w stałej odległości od krawędzi wiodącej, więc nie drgnie, gdy obok dojdzie albo
  zniknie kolumna,
- **licznik przerwy**: gdy licznik sesji zamarza (cisza ≥ `IDLE_PAUSE`), kolumna główna przełącza się
  na czas przerwy — inna ikona, inny kolor, inna etykieta — a przerwana sesja zostaje obok jako
  kolumna `PRACA`. Po przekroczeniu `REAL_BREAK` kolor dochodzi do pełni,
- **powrót**: z prawdziwej przerwy zostaje podsumowanie wiszące jeszcze osiem sekund; z samej pauzy
  (sesja nigdy nie umarła) pigułka wraca od razu na `PRACA`, liczy dalej i chowa się po czterech
  sekundach,
- **kolor stanu siedzi tylko na kaflu, jego ikonie i liczbie głównej**; szkło zostaje neutralnie
  ciemne w każdym stanie. Sesja ma jeden kolor przez cały swój czas — ciepły bursztyn; przerwa
  wychodzi z niego w chłodny błękit, pauza to wygaszenie do szarości,
- ikony z [Lucide](https://lucide.dev) (jedna siatka, jeden kontur), liczby w JetBrains Mono,
- always-on-top (poziom status bara), obecny na wszystkich Spaces, nie przejmuje focusu,
- **domyślnie przezroczysty dla kliknięć**; zatrzymaj na nim kursor na 180 ms, a da się go chwycić
  i przeciągnąć albo kliknąć, co otwiera okno aplikacji. Kursor tylko przejeżdżający po HUD nigdy go
  nie aktywuje, więc kliknięcie „po drodze” nigdy nie ginie,
- przeciąganie przyciąga się do krawędzi i osi ekranu; pozycja zapisywana jest jako
  `(UUID monitora, zaczepienie w poziomie, zaczepienie w pionie, offset)`, więc przeżywa zmianę
  rozdzielczości, ukrycie Docka i przepięcie kabla,
- prawy klik otwiera małe menu (historia, ustawienia, ukryj do następnej sesji, zacznij sesję od
  nowa, przywróć pozycję, wyjście),
- zbudowany na `NSGlassEffectView` (Liquid Glass, macOS 26+); przy włączonym „Reduce Transparency”
  albo ustawieniu „Reduce effects” zamienia się w litą pigułkę.

Pigułka jest przypięta do ciemnego wyglądu niezależnie od trybu systemu. Powód: unosi się nad dowolną
treścią — białym edytorem o 10:00 i czarnym terminalem o 10:01. Podążanie za wyglądem systemu daje
w Light mode ciemny tekst na ciemno próbkowanym szkle, czyli nieczytelne. Biel na ciemnej szklanej
pigułce czyta się nad praktycznie każdym tłem.

### Format czasu

Dwie gramatyki, i różnica między nimi jest sensem całego formatu.

**Licznik, który żyje, jest zegarem**: `52:13`, po godzinie `1:22:05`. Dwukropki do samego końca,
sekundy zawsze tykają — godziny to jedno pole więcej, a nie zmiana notacji. Dotyczy to tak samo sesji,
jak i przerwy: obie liczby stoją jedna nad drugą, a druga gramatyka czytałaby się jak inny rodzaj
wielkości. Rozróżnia je kolor, ikona i etykieta, nie interpunkcja.

**Liczba, która stoi, nosi jednostki**: suma dnia to `4h 07m` w kolumnie pod etykietą `DZIŚ`,
cichszym krojem i bez własnego tła. Nic w niej nie tyka i litery to mówią. Wcześniej było `4h07`,
co czyta się jak numer seryjny, a nie długość czasu.

Wyłączenie „Show seconds" odbiera zegarowi ostatnie pole, nie jego kształt: `52m`, `1:04`. Pasek menu
zostaje przy minutach niezależnie od tego ustawienia — to jedyny pasek ekranu, do którego oko wraca
przez cały dzień, a cyfra zmieniająca się tam co sekundę to dokładnie ten pociąg za wzrokiem, którego
ta aplikacja ma nie wywierać.

Liczby są w JetBrains Mono, a każde pole układane w slocie o szerokości najszerszej wartości tego
samego kształtu — pigułka nie może zmienić szerokości, gdy cyfry się przewijają.

## Konfiguracja

| Ustawienie | Domyślnie |
|------------|-----------|
| Pokaż HUD po | 45 min |
| Wstrzymaj licznik po idle | 2 min |
| Pokaż licznik przerwy | włączony |
| Reset sesji po idle | 5 min |
| Początek doby | 4:00 |
| Rozmiar tekstu | 20 pt (zakres 12–28; skaluje całą kompozycję) |
| Sekundy | tak |
| Suma dzienna | tak |
| Ikona w menu barze | tak |
| Czas w menu barze | tak, w minutach |
| Start przy logowaniu | do włączenia ręcznie |
| Dorobek dnia z GitHuba | wyłączony |
| Linie kodu w kapsule | wyłączone |
| Wykluczone repozytoria | brak |

Doba zaczyna się o 4:00, a nie o północy — inaczej sesja trwająca po północy miałaby wyzerowaną sumę
dzienną w środku pracy.

### Okno: Historia i Ustawienia

Jedno okno o zmiennym rozmiarze (domyślnie 1120 × 804, minimum 820 × 640), z paskiem bocznym
o dwóch miejscach. Na dole paska żyje bieżąca sesja i suma dnia — okno mówi to samo, co pigułka.
Okno pamięta rozmiar, położenie i ostatnią zakładkę. Szersze okno zmienia układ, nie skalę:
od ok. 1080 pt karty stoją w dwóch kolumnach, poniżej w jednej i treść się przewija.

**Historia** pokazuje jeden dzień: pracę, liczbę sesji, ile przekroczyło próg pigułki,
najdłuższą, średnią i rozpiętość dnia, a pod spodem oś dnia (9–23, rozciągana, gdy dzień wyszedł
poza te godziny). Niżej kalendarz miesiąca podbarwiony w czterech stopniach (do 2 h, 2–4 h,
4–6 h, 6 h+), słupki tygodnia i lista sesji z przerwami między nimi. Wszystko liczone z dziennika
zdarzeń; bieżąca sesja z silnika, na żywo. Sesja należy do dnia, w którym się zaczęła.

**Ustawienia** w dwóch kolumnach: CZAS i PODGLĄD po lewej, WYGLĄD, OGÓLNE, WYKLUCZENIA i GITHUB po prawej. Podgląd to
prawdziwa pigułka (ten sam `HUDModel` i `HUDContentView`) na zastępczej tapecie — suwak rozmiaru
ma wreszcie obok siebie to, co zmienia. Pigułka na ekranie peekuje tylko, gdy otwarta jest
zakładka Ustawień; Historia jej nie rusza.

### Dorobek dnia z GitHuba

Opcjonalna integracja, domyślnie wyłączona: dopóki nie włączysz jej w karcie GITHUB, Elapse nie
uruchamia `gh` ani razu i nie łączy się z siecią. Po włączeniu obok pigułki stoi druga szklana
kapsuła — odpowiedź na „czy ten czas był produktywny?”, liczona, nie oceniana:

- **fioletowy pas** — commity, które dziś wylądowały na gałęziach domyślnych Twoich repozytoriów.
  Przy squash merge cały stos PR-ów ląduje jako jeden commit, więc to w praktyce liczba
  skończonych rzeczy; widać też repozytoria commitowane prosto do `main`,
- **zielony pas** — stosy PR-ów otwartych dziś, a obok szara liczba samych PR-ów. Stos to PR do
  gałęzi domyślnej razem z PR-ami ułożonymi na jego gałęzi; nazwy gałęzi nie są parsowane,
- **procent** — dziś na tle mediany z 14 ostatnich dni pracy (dni, w których praca sięgnęła progu
  pigułki). Obrysy kwadracików to droga do normy, jaśniejsze kwadraciki to to, co ponad nią,
- opcjonalnie **linie kodu** `+/−` tego, co wylądowało.

Commity z gałęzi roboczych świadomie się nie liczą — agenci commitują bez przerwy i ta liczba
mówiłaby, jak gadatliwy jest agent, a nie ile zrobiono. To obraz postępu dla motywacji, nie
rozliczenie: liczby bywają przybliżone.

Elapse nie trzyma własnego tokena — pożycza login zainstalowanego programu `gh`. Karta sprawdza,
czy `gh` jest i czy jest zalogowany, i mówi, czego brakuje. GitHub jest odpytywany co 5 minut
(od razu po włączeniu, starcie i wybudzeniu); po 30 minutach bez udanego pobrania kapsuła szarzeje
i pokazuje wiek danych. Repozytoria, które nie są pracą (np. automatyczna kopia notatek), wyklucza
się w tej samej karcie. Projekt i uzasadnienia: `docs/design/daily-output/`.

### Jak dostać się do okna

Każdy gest, którym się po Elapse sięga, robi to samo — **otwiera okno jednym ruchem**, na
zakładce pokazanej ostatnio:

1. **lewy klik w Elapse w menu barze** — drugi klik, gdy okno jest z przodu, zamyka je. W pracy
   w pasku stoi sam czas bieżącej sesji w minutach (`12m`, `1h23`), bez ikony; minuty, **nigdy
   sekundy** — pasek menu to nie miejsce na migającą cyfrę. W pauzie przed czasem pojawia się znak
   pauzy, w przerwie kubek — te same glify co w pigułce. Licznik można wyłączyć w ustawieniach,
   w pracy zostaje wtedy sam zegar jako uchwyt,
2. **⌘Space → „Elapse” → Return** — apka nie ma ikony w Docku, więc drugie uruchomienie nie tworzy
   drugiej instancji, tylko wysyła reopen do działającego procesu,
3. **klik w pigułkę** — po chwili postoju kursora, tej samej, która pozwala ją przeciągnąć.

Rzadsze rzeczy są pod **prawym klikiem** (albo ⌃klikiem): na ikonie w pasku — „Historia…”,
„Ustawienia…”, „Zacznij sesję od nowa”, „Zakończ Elapse”; na pigułce — to samo plus „ukryj do
następnej sesji” i „przywróć pozycję”. Oba menu trzymają pigułkę na ekranie, dopóki są rozwinięte.
**⌘,** przy oknie na wierzchu zawsze prowadzi do Ustawień.

Wyjście: „Zakończ Elapse” na dole paska bocznego okna, w obu menu albo ⌘Q przy oknie na wierzchu.

### Zimny start

Uruchomienie apki, która nie działa (login item, `make install`), **podnosi pigułkę na cztery
sekundy** i nic poza tym — bez ikony w Docku to jedyny znak, że cokolwiek się wydarzyło, a okno
wyskakujące przy każdym logowaniu byłoby przeciwieństwem pasywności. Wyjątek: pierwsze uruchomienie
w ogóle otwiera Ustawienia.

Podgląd przebija oba milczenia: próg czterdziestu pięciu minut i zatrzask „ukryj do następnej
sesji”. Żadnego z nich nie kasuje — po czterech sekundach wszystko wraca tam, gdzie było.

## Dane i prywatność

Wszystko lokalnie: `~/Library/Application Support/Elapse/state.json` (liczniki),
`~/Library/Application Support/Elapse/events/RRRR-MM-DD.jsonl` (dziennik zdarzeń, plik na dzień)
i UserDefaults
(ustawienia, pozycja HUD). Zero chmury, zero backendu, zero kont. Jedyny ruch sieciowy to
integracja z GitHubem — wyłączona, dopóki jej nie włączysz, a i wtedy przez Twój własny program
`gh`, nie przez kod sieciowy w Elapse.

Integracja prowadzi osobny dziennik obserwacji, `github/RRRR-MM-DD.jsonl`: co zmieniło się w Twoich
PR-ach między dwoma odpytaniami i które commity wylądowały na gałęziach domyślnych. Same
identyfikatory i liczby — repozytorium, numer PR-a, gałęzie, SHA, rozmiary, czasy — bez tytułów
i treści. Wszystko, co pokazuje kapsuła, jest z niego liczone, więc inna miara w przyszłości da się
odtworzyć z historii. Wykluczone repozytoria są zapisywane dalej; wykluczenie działa przy liczeniu.

Żadnego keyloggingu, żadnych treści, żadnych screenshotów, żadnej aktywności per-aplikacja.
Dziennik zawiera wyłącznie znaczniki czasu i rodzaje zdarzeń — start i koniec sesji, start i koniec
przerwy, zmiana doby, start i zamknięcie aplikacji. Żadnych nazw aplikacji, okien ani tytułów.
Lista uruchomionych aplikacji jest odczytywana przy każdym ticku wyłącznie po to, żeby porównać ją
z listą wykluczeń — nie trafia ani do dziennika, ani do stanu. Dziennik zapisuje tylko, że przerwa
zaczęła się przez wykluczenie (`"reason": "excludedApp"`), nie przez którą aplikację.
Nic nie jest z niego usuwane — to jedyne źródło Historii. Każde zdarzenie trafia do pliku dnia,
którego dotyczy (lokalna data jego znacznika czasu), więc przeszłość nie rośnie w jednym pliku,
który trzeba czytać i przepisywać w całości.

Stan zapisywany jest atomowo: co 60 s w trakcie pracy, natychmiast przy przejściach stanu
i synchronicznie przed snem, wyłączeniem i zamknięciem. Zdarzenia dopisywane są od razu, bo to
one przesądzają, czy sesja przeżyje restart.

Po restarcie sesja jest przywracana **tylko** gdy zgadza się UUID sesji bootowania, bieżący odczyt
idle potwierdza, że użytkownik jest przy maszynie, i przerwa mieści się w oknie. Okno zależy od
tego, jak skończył się poprzedni przebieg: proces zabity albo padnięty nie mówi nic, więc obowiązuje
próg przerwy; proces poproszony o wyjście zostawił znacznik i dostaje 10 minut — tyle, żeby przeżyć
rebuild albo aktualizację. Szersze okno nie zwiększa kredytu: czas, którego nikt nie obserwował,
liczy się najwyżej jako zwykła karencja, więc zegar ścienny i tu nie jest w stanie wyprodukować
pracy, której nie było.

## Znane ograniczenia

- **Drgania Bluetooth.** Mysz BT na miękkim podłożu albo trackpad przyciśnięty notebookiem emituje
  mikroruchy, które resetują licznik bezczynności. Bez event tapa (a ten wymagałby uprawnienia Input
  Monitoring) nie da się ich odfiltrować. Zablokowanie ekranu przed odejściem obchodzi problem.
- **Przechwycony ekran.** Aplikacje wołające `CGDisplayCapture` (część gier i odtwarzaczy), wygaszacz,
  okno logowania i Screen Sharing rysują się nad HUD-em. Żadne publiczne API tego nie zmienia — i słusznie.
- **`caffeinate`** nie dotyka licznika bezczynności, ale blokuje sen, więc pod nim działa wyłącznie
  zwykła logika idle.

## Budowanie

Wymaga macOS 26+, Xcode 26+ i [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
# jednorazowo, jeśli xcodebuild odmawia z powodu licencji
sudo DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -license accept

make gen        # wygeneruj Elapse.xcodeproj z project.yml (projekt nie jest w gicie)
make test       # testy jednostkowe (nie dotykają stanu w Application Support)
make run        # uruchom wersję Debug z ELAPSE_FAST=1
make install    # zbuduj Release i zainstaluj do /Applications
```

`Makefile` sam ustawia `DEVELOPER_DIR`, więc nie trzeba przestawiać `xcode-select` i psuć reszty toolingu.

### `ELAPSE_FAST=1`

Dzieli wszystkie progi przez 60: 45 min → 45 s, 2 min → 2 s, 5 min → 5 s. Pełny cykl
`ACTIVE → SHORT_IDLE → REAL_BREAK → nowa sesja` da się przejść ręcznie w minutę zamiast w godzinę.

### Ikona

```sh
make icon              # renderuje ikonę do katalogu assetów
make icon-concepts     # arkusz odrzuconych kształtów obudowy
make icon-palettes     # ten sam zegar na dwunastu tłach
make menubar-preview   # glif menu baru w skali 1x–8x, na jasnym i ciemnym pasku
```

Ikona przedstawia regulator wiedeński: mosiężna obudowa z kopulastym czubkiem, kremowa tarcza
i wahadło złapane poza osią, na gradiencie bursztyn → róż → fiolet. Zegar wahadłowy, bo chodzi
bez dotykania — dokładnie jak aplikacja.

Podział plików:

| plik | rola |
|---|---|
| `Tools/IconKit.swift` | kanwa, squircle, materiały (gradienty, odblaski, cienie), arkusze |
| `Tools/Regulator.swift` | sam zegar: `RegulatorStyle`, `elapseRegulator`, `elapseBackground` |
| `Tools/RenderAppIcon.swift` | zapis do `Assets.xcassets` |

Zegar jest zdefiniowany **raz**, w `Regulator.swift`, więc arkusze porównawcze i ikona produkcyjna
nie mogą rysować dwóch różnych zegarów.

**Poniżej 32 px rysowany jest inny kadr, nie pomniejszenie.** Obudowa, oszklone okno, tarcza
i wahadło to cztery obiekty walczące o szesnaście pikseli — wychodziła z tego mosiężna plama.
Przy tym rozmiarze zostaje sama tarcza w pełnej skali z wahadłem pod nią; składniki są te same,
zmienia się kadr. Dlatego każdy rozmiar renderowany jest od zera, a nie skalowany z 1024.

Glif w menu barze to jedyna kopia — `MenuBarController.glyph()`. `make menubar-preview` kompiluje
i wywołuje **tę właśnie funkcję**, a nie jej odpowiednik; poprzednio glif istniał równolegle w kodzie
i w SVG, i zdążył się rozjechać na dwa różne znaki. Glify pauzy i przerwy w pasku to nie osobne
rysunki, tylko SVG pigułki (`pause`, `coffee` z `Resources/Icons`) przepuszczone przez
`MenuBarController.breakGlyph` — podgląd renderuje je obok zegara.

**Czego jeszcze nie ma:** ikona jest malowanym rastrem i nie została zwektoryzowana, więc nie ma
`icon.json`, nie przeszła przez **Icon Composer** i nie dostaje systemowych wariantów
light/dark/clear/tinted na macOS 26. To osobny krok — najpierw obrys do warstw wektorowych, potem
jednorazowy przebieg przez Icon Composer i commit wynikowego `icon.json`. Stare warstwy
z `Design/IconLayers/` opisywały poprzednią koncepcję (kropka w dwóch pierścieniach) i zostały
usunięte, żeby nie wprowadzały w błąd.

## Architektura

`Sources/Elapse/Core/` importuje **wyłącznie Foundation** — bez AppKit, bez CoreGraphics. Cały dostęp
do systemu idzie przez cztery wstrzykiwane protokoły (`MonotonicClock`, `IdleTimeSource`,
`SessionStateSource`, `WallClock`), co pozwala testować silnik jako czystą arytmetykę.

```
Sources/Elapse/
  App/          bootstrap, delegat, korzeń kompozycji
  Core/         arytmetyka kredytu, maszyna stanów, harmonogram tików, granica doby
  Persistence/  stan na dysku, odtwarzanie po restarcie, ustawienia
  System/       źródło idle, stan sesji, notyfikacje systemowe, autostart, `gh` i odpytywanie GitHuba
  HUD/          panel, rysowanie, formatowanie czasu, kotwiczenie pozycji
  UI/           menu bar, okno aplikacji (Historia + Ustawienia)
```
