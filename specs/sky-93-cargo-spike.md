# SKY-93 — Spike: how similar games handle cargo units

**Status:** draft po przeglądzie Rudy (rekomendacja przyjęta, 8 komentarzy
review w PR #50 adresowanych w tej wersji). Czeka na approve reviewerów;
wynik spike'a ma trafić jako Findings do ticketu SKY-93 wraz z follow-up
ticketami. Nie jest to jeszcze specyfikacja wykonawcza.

**Pytanie spike'a:** jaki model jednostek cargo powinien przyjąć swiftSky, żeby
handel był czytelny, dawał sensowne decyzje ekonomiczne i nie kosztował
nieproporcjonalnie dużo w logice oraz UI?

**Kontekst swiftSky:** gra 2D space opera w Swift/Metal/SwiftUI; na `main`
istnieją już ładownia, lista towarów z danych JSON, dokowanie, rynek stacji,
portfel i atomowa reguła handlu. SKY-99 (spec 030, na `main`) daje trwałe
`ShipID` i lookup statku wraz z cargo, więc ładownia jest własnością
konkretnego statku, a nie globalnym licznikiem gracza. Obecny `CargoHold`
(spec 022, SKY-52) trzyma ilości w inline storage
(`InlineArray<16, Int>`, max 16 towarów, pojemność startowa 20) i nie zna
listy towarów — rekomendacja poniżej jest deltą względem tego kodu, nie
projektem od zera.

## Krótka rekomendacja

Przyjąć **jedną abstrakcyjną jednostkę ładowni (cargo unit, CU)** oraz
**całkowity rozmiar towaru w CU** jako pole danych towaru:

- większość towarów ma `size = 1 CU`;
- nieliczne towary masowe/objętościowe mają `size = 2–5 CU`;
- statek ma jedną pojemność `cargoCapacity` w CU;
- towary tego samego typu stackują się bez limitu liczby stacków;
- zakup/sprzedaż nadal jest atomowa: transakcja przechodzi w całości albo
  wcale, po sprawdzeniu pieniędzy i wolnego miejsca (zapas stacji jeszcze
  nie istnieje — spec 028 zostawia go SKY-68/SKY-69, patrz „Reguły handlu”);
- UI pokazuje samo `37 / 60 cargo`; skrót CU zostaje w dokumentacji,
  a nie w interfejsie. Przy towarze widać rozmiar sztuki i maksymalną
  liczbę sztuk możliwą do kupienia;
- na tym etapie **nie** wprowadzać osobnych ładowni container/solid/liquid,
  osobnej masy cargo ani przeciążenia z karami;
- pasażerów i amunicję trzymać poza cargo;
- paliwo rozdzielić: paliwo w baku (SKY-116) jest osobnym zasobem statku,
  ale paliwo przewożone jako towar zajmuje miejsce w ładowni jak każdy
  inny towar (SKY-67/SKY-68 wymagają, by dane towarów i zapasy stacji
  umiały reprezentować paliwo);
- cargo nie wnosi masy do lotu — to świadoma decyzja, nie przeoczenie
  (patrz „Masa cargo a SKY-74”).

To jest model bliski Endless Sky i Star Traders: Frontiers, z jednym tanim
rozszerzeniem znanym z EVE/X4 — towary mogą zajmować różną ilość miejsca.
Daje to decyzję „wartość na jednostkę ładowni”, bez kosztów pełnej symulacji
objętości, typów ładowni i masy.

## Porównanie gier

| Gra | Jednostka i pojemność | Stackowanie i limity | Rynek / UI | Głębia symulacji | Koszt implementacji |
|---|---|---|---|---|---|
| **Endless Sky** (duchowy następca Escape Velocity) | Pojemność statku w tonach cargo; typowy towar handlowy zajmuje 1 t. Osobne limity: paliwo, miejsca dla załogi/pasażerów (`bunks`), przestrzeń wyposażenia. Wyposażenie może zwiększać cargo kosztem outfit space. | Stacki towarów; ograniczeniem jest suma ton. Misje cargo i pasażerskie konkurują o osobne zasoby. | Bardzo czytelne: cena, ilość, wolne tony. Gracz szybko liczy zysk na tonę i trasę. | Niska–średnia. Głębia pochodzi z cen regionalnych, misji, ryzyka i wyboru statku/wyposażenia, nie z fizyki cargo. | **Niski.** Jedna liczba pojemności, jedna liczba zajętości, proste walidacje. |
| **Starsector** | Abstrakcyjne jednostki cargo sumowane dla całej floty. Osobne pojemności paliwa i załogi. Supplies, fuel jako towar, heavy machinery, crew i inne zasoby logistyczne zajmują właściwe pule. | Stacki zasobów i towarów. Przekroczenie pojemności jest możliwe, ale generuje kary logistyczne, m.in. dodatkowe zużycie supplies. | UI pokazuje kilka pasków logistyki floty; decyzja to nie tylko handel, lecz także zasięg, utrzymanie i gotowość bojowa. | Wysoka. Cargo jest częścią ekonomii ekspedycji: zapasy, paliwo, załoga, naprawy i łupy konkurują ze sobą. | **Średni–wysoki.** Sam licznik jest prosty, ale kary, zużycie w czasie i agregacja floty dokładają reguł i UI. |
| **Elite Dangerous** | Tony. Pojemność wynika z zainstalowanych cargo racks; rozmiary racków rosną wykładniczo (np. size 5 = 32 t, size 6 = 64 t). Towar to zwykle 1-tonowy kanister. | Stacki towarów; limpety również zajmują cargo. Specjalne corrosive-resistant racks dla niebezpiecznego ładunku. Masa ładunku wpływa na osiągi/skok. | Czytelny rynek komoditowy, ale decyzja handlowa łączy się z outfittingiem, masą, zasięgiem i ryzykiem piractwa. | Średnia. Głębia głównie z outfittingu, masy, tras i ekonomii stacji. | **Średni.** Racki i masa są proste rachunkowo, ale wymagają UI wyposażenia i przeliczania osiągów. |
| **EVE Online** | Objętość w m³. Każdy przedmiot ma objętość; statki mają dodatkowo packaged volume. Poza główną ładownią istnieją wyspecjalizowane holdy, np. mining/ore, fuel, fleet hangar i ship maintenance bay. | Stacki identycznych przedmiotów; limit to suma objętości. Wyspecjalizowane holdy przyjmują tylko określone kategorie. | Bardzo bogaty rynek i UI; gracz porównuje wartość na m³, dostępność i logistykę. Dla nowej gry łatwo o przytłoczenie. | Bardzo wysoka. Produkcja, transport, packaged/unpackaged, specjalne holdy i ekonomia graczy tworzą osobną grę logistyczną. | **Wysoki.** Wymaga objętości każdego przedmiotu, kategorii holdów, wyjątków i rozbudowanego UI sortowania/filtrowania. |
| **X4: Foundations** | Objętość w m³, przy czym towary mają wyraźnie różne rozmiary, np. Energy Cells 1 m³, Ore 10 m³, Advanced Composites 32 m³. Cargo ma typy: container, solid, liquid i condensate. | Stacki towarów; statek lub magazyn stacji przyjmuje tylko obsługiwane typy cargo. Produkcja i handel są połączone łańcuchami dostaw. | UI ekonomiczne pokazuje objętość, zapasy, produkcję i popyt. Decyzje są strategiczne, nie tylko „kup tanio, sprzedaj drogo”. | Bardzo wysoka. Cargo jest krwiobiegiem symulacji fabryk, kopalń, stacji i flot NPC. | **Wysoki.** Typy cargo mnożą walidacje, dane statków/towarów, UI rynku i testy brzegowe. |
| **Star Traders: Frontiers** | Abstrakcyjne jednostki cargo. Pojemność budują komponenty statku zajmujące sloty; niektóre holdy dodają też paliwo albo pancerz. Paliwo i załoga/pasażerowie są osobnymi zasobami. | Stacki towarów. Ograniczeniem jest suma jednostek; wartość decyzji wzmacniają permity handlowe, legalność towarów i rare trade goods. | Czytelne liczby cargo, ale rynek wymaga wiedzy o typie świata, permitach, frakcjach i ryzyku. | Średnia–wysoka. Głębia pochodzi z komponentów statku, permitów, legalności, kontaktów i ekonomii regionów. | **Średni.** Jednostka jest prosta; koszt rośnie dopiero przy systemie komponentów i regułach rynku. |

### Źródła do tabeli

- Endless Sky — przykładowe pojemności cargo statków i rozróżnienie cargo,
  bunks, paliwa oraz outfit space (wiki gry):
  <https://endless-sky.fandom.com/wiki/Ibis>
- Endless Sky — atrybut wyposażenia `cargo space`:
  <https://raw.githubusercontent.com/tibetiroka/endless-sky-wiki/5d46d1b34224f88285cd29f62ba18bbd4ffb5fa4/wiki/CreatingOutfits.md>
- Starsector — cargo/fuel capacity statków logistycznych i hullmod
  zwiększający pojemność cargo (wiki gry):
  <https://starsector.fandom.com/wiki/Expanded_Cargo_Holds>
- Starsector — kary za przekroczenie pojemności crew/cargo/fuel:
  <https://starsector.gamewikihub.com/beginner-guides/beginner-survival-guide/>
- Elite Dangerous — cargo racks, ich rozmiary i pojemności w tonach
  (wiki gry):
  <https://elite-dangerous.fandom.com/wiki/Cargo_Rack>
- EVE Online — wyspecjalizowane holdy odrębne od general cargo i ich
  pojemności w m³ (EVE University Wiki):
  <https://wiki.eveuniversity.org/index.php?title=Haulers&direction=prev&oldid=217840&mobileaction=toggle_view_mobile>
- X4: Foundations — typy storage container/liquid/solid/condensate:
  <https://x4-foundations-wiki.fandom.com/wiki/Modules>
- X4: Foundations — objętości i typy poszczególnych wares:
  <https://www.qsna.eu/x4/wares>
- Star Traders: Frontiers — Cargo Hold 7 jako komponent o pojemności
  70 jednostek cargo (oficjalne ogłoszenie aktualizacji):
  <https://steamcommunity.com/games/335620/announcements/detail/3846698443463678825>

## Analiza kryteriów

### 1. Czytelność dla gracza

Najczytelniejsze są modele z **jedną pulą miejsca** i małymi liczbami:
Endless Sky, Star Traders oraz — po opanowaniu logistyki floty — Starsector.
Gracz widzi jedną decyzję: „ile miejsca mi zostało i ile zarobię na jednostce
miejsca?”.

EVE i X4 są czytelne dla doświadczonych graczy, ale wymagają rozumienia
objętości każdego przedmiotu, kategorii holdów i wyjątków. W swiftSky, gdzie
rynek jest dopiero rozwijany, taki koszt poznawczy nie kupuje jeszcze
proporcjonalnej zabawy.

Wniosek dla UI swiftSky:

- jeden pasek/licznik `37 / 60 cargo` (bez skrótu CU w UI);
- przy towarze: cena, posiadana ilość, rozmiar sztuki (np. `rozmiar: 3`);
- przy zakupie: maksymalna ilość wynikająca z pieniędzy i wolnego miejsca
  (ograniczenie zapasem stacji dojdzie dopiero ze stockiem SKY-68);
- po transakcji natychmiastowa informacja o nowym stanie cargo i portfela;
- sortowanie/filtrowanie rynku dopiero, gdy liczba towarów realnie tego
  wymaga.

### 2. Głębia symulacji

Sama jednostka cargo nie tworzy głębi. Głębia bierze się z tego, **z czym cargo
konkuruje** i **jak zmieniają się ceny**:

- Endless Sky: konkurencja z wyposażeniem, misjami i wyborem statku.
- Starsector: konkurencja z zapasami, paliwem, załogą i utrzymaniem floty.
- Elite: konkurencja z modułami wewnętrznymi i masą statku.
- EVE/X4: łańcuchy produkcji, wyspecjalizowane statki i logistyka skali.
- Star Traders: permity, legalność, frakcje i komponenty statku.

Dla swiftSky najtańsze źródła głębi to:

1. różne ceny i zapasy między stacjami/układami;
2. towary o różnej wartości na CU (`size` większy niż 1 dla ładunków
   masowych);
3. misje cargo konkurujące z handlem o tę samą ładownię;
4. statki o wyraźnie różnych pojemnościach;
5. opcjonalnie później: towary nielegalne/ryzykowne, psujące się, wymagające
   chłodzenia albo osobnego pozwolenia — jako flagi towaru, nie osobne holdy.

Nie warto zaczynać od typów container/solid/liquid. To decyzja, która
natychmiast dzieli statki i towary na klasy kompatybilności, a jej wartość
pojawia się dopiero przy kopalnictwie, produkcji i wyspecjalizowanych flotach.

### 3. Koszt implementacji w logice

Najtańszy model zgodny z istniejącym kodem: obecny `CargoHold` z inline
storage slotów indeksowych (`InlineArray<16, Int>`), pojemność w CU
i `used = Σ quantity × size` liczone na tych slotach. Słownik
`[CommodityID: Int]` odpada: stan symulacji jest kopiowany co klatkę
i mutowany po skopiowaniu, więc copy-on-write słownika mógłby alokować
w pętli klatek (`ShipTable.swift` wprost wyklucza `Dictionary` z tego
powodu).

Koszty rosną w tej kolejności:

1. **Jedna pula, rozmiar 1 dla wszystkiego** — najprostsze, ale wszystkie
   towary są logistycznie identyczne.
2. **Jedna pula, całkowity `size` towaru** — nadal prosta arytmetyka,
   lepsze decyzje ekonomiczne. **Rekomendowane.**
3. **Osobne zasoby** (pasażerowie, paliwo, amunicja) — umiarkowany koszt,
   sensowny, bo te zasoby mają inne reguły niż handel.
4. **Masa cargo wpływająca na lot** — wymaga powiązania ekonomii z fizyką,
   autopilotem i balansem statków.
5. **Typy cargo i wyspecjalizowane holdy** — mnożą walidacje i przypadki
   brzegowe w handlu, misjach, łupach, zapisie gry i UI.
6. **Przeciążenie z karami** — wymaga reguł czasowych, komunikatów i decyzji,
   co dzieje się przy utracie pojemności; Starsector pokazuje, że działa to
   dobrze dopiero jako część większej symulacji logistyki.

### 4. Koszt implementacji w UI

Jedna pula CU pozwala użyć istniejącego ekranu rynku i dodać tylko:

- istniejący licznik zajętości ładowni (dziś „Hold: x / y tons”) po zmianie
  jednostki na cargo;
- rozmiar towaru;
- ograniczenie steppera zakupu do realnego maksimum;
- komunikat przyczyny, gdy zakup jest niemożliwy: brak pieniędzy albo brak
  miejsca (brak zapasu dojdzie ze stockiem SKY-68).

Typy cargo wymagałyby dodatkowo ikon/etykiet kategorii, osobnych pasków
pojemności, filtrowania towarów niekompatybilnych ze statkiem i wyjaśniania,
dlaczego statek z wolnym miejscem nie może przyjąć towaru. To duży koszt
czytelności na obecnym etapie.

## Rekomendowany model dla swiftSky

### Dane

Delta względem istniejącego kodu (spec 022/028/030), nie nowy model:

```swift
struct Commodity {
    let id: String
    let name: String
    let basePrice: Int
    let size: Int          // CU na sztukę, >= 1; brak w JSON = 1
}

struct CargoHold {
    let capacity: Int               // CU
    let commodityCount: Int         // 0...16, jak dziś
    private var amounts: InlineArray<16, Int>   // ilości per slot, jak dziś
    private(set) var used: Int      // CU, utrzymywane przyrostowo

    var free: Int { capacity - used }   // może być ujemne, patrz niżej

    mutating func add(_ quantity: Int, of index: Int, size: Int) -> CargoRejection?
    mutating func remove(_ quantity: Int, of index: Int, size: Int) -> CargoRejection?
}
```

Uwagi:

- `size` jest liczbą całkowitą; ułamki CU utrudniają UI i testy. Brak `size`
  w danych JSON oznacza domyślnie `1`, więc obecny format towarów zostaje
  kompatybilny. Ilości ujemne i `size < 1` są odrzucane przy ładowaniu danych.
- Ładownia nadal nie zna listy towarów (jak dziś): rozmiar sztuki przekazuje
  wywołujący — handel/rynek, który ma `CommodityList` — jako parametr
  `size` w `add`/`remove`. Alternatywa (inline tabela rozmiarów w ładowni)
  dublowałaby dane towarów w stanie statku i komplikowała zapis gry, więc
  jej nie rekomenduję. Koszt tej decyzji: sygnatury `add`/`remove` i ich
  wywołania zmieniają się o jeden parametr; jest to policzone w ticketach
  wykonawczych poniżej.
- `used` jest utrzymywane przyrostowo (`+= quantity × size` przy przyjętej
  transakcji), więc odczyt `used`/`free` nie wymaga rozmiarów ani listy
  towarów i nie alokuje. Równość ładowni obejmuje `used`.
- Cargo należy do statku wskazywanego przez `ShipID` (spec 030); nie ma
  jednego globalnego cargo gracza.

### Reguły handlu

- Kupno `n` sztuk wymaga jednocześnie:
  - `n × price <= wallet`;
  - `n × size <= cargo.free`.
- Sprzedaż `n` sztuk wymaga `n <= cargo.amounts[commodity]`.
- Transakcja jest atomowa; częściowa realizacja tylko wtedy, gdy gracz sam
  wybrał mniejszą ilość w UI. Atomowy handel sprawdzający kredyty i miejsce
  już istnieje (spec 028) — zmienia się tylko rachunek miejsca z ton
  na `n × size` CU.
- Maksimum w UI to minimum ograniczeń pieniędzy i miejsca.
- **Zapas stacji nie jest dziś ograniczeniem.** Spec 028 wprost zostawia
  per-station stock poza zakresem: stacja kupuje i sprzedaje bez limitu po
  stałych cenach. Stock wprowadza SKY-68 (zapasy i produkcja stacji),
  a ceny z podaży/popytu SKY-69. Dopiero wtedy do reguł i maksimum w UI
  dochodzi `n <= stationStock`, a test „brak zapasu” da się napisać.
  Ten spike nie zakłada stocku w żadnej regule obowiązującej od razu.
- Cena jest ceną za sztukę towaru, nie za CU; UI może dodatkowo pokazywać
  wartość na CU, jeśli testy grywalności pokażą, że gracze tego potrzebują.

### Ładownia już przepełniona

Twardy limit obowiązuje przy dodawaniu, ale stan `used > capacity` może
powstać bez zakupu: zapis gry wczytany po zmianie `size` towaru w danych
(SKY-57), albo outfit obniżający pojemność (SKY-74). Przykład: 20 sztuk
rudy zapisanych w ładowni 20 CU po nadaniu rudzie `size = 3` daje
60 / 20 cargo i `free = -40`.

Reguła: **cargo zostaje, niczego nie kasujemy automatycznie.** Dopóki
`free < 0`, dodawanie czegokolwiek jest odrzucane (`overCapacity`),
a sprzedaż i usuwanie działają normalnie, więc gracz sam schodzi poniżej
limitu. UI pokazuje przepełnienie wprost (np. `60 / 20 cargo`), bez
ujemnego „wolnego miejsca”. Przypadek ma być pokryty testami ticketu 2.

### Masa cargo a SKY-74

CU nie jest ani masą, ani objętością, więc z CU nie da się wyprowadzić masy
cargo. SKY-74 planuje masę statku (kadłub + outfity) zasilającą lot, walkę
i skoki. **Decyzja: cargo nie wnosi masy do lotu.** Masa z SKY-74 pochodzi
wyłącznie z kadłuba i outfitów; pełna i pusta ładownia latają tak samo.
To świadomy wybór czytelności (jak w Endless Sky, gdzie cargo nie zmienia
osiągów), a nie luka do załatania przy SKY-74. Gdyby kiedyś masa cargo
miała wejść, dodaje się osobne pole masy towaru w danych — model CU
i rachunek miejsca się od tego nie zmieniają.

### Skala liczb

Skala startuje od obecnych 20 (pojemność startowa ładowni ze spec 022,
po zmianie jednostki z ton na CU). Kierunek balansu:

- mały statek: 20–40 CU;
- statek uniwersalny: 60–120 CU;
- frachtowiec: 200–500 CU;
- większość towarów: `size = 1`;
- towary masowe: `size = 2–5`;
- towary luksusowe/rzadkie: zwykle `size = 1`, wysoka cena i niski zapas.

Małe liczby są łatwiejsze do ogarnięcia niż tysiące m³ z EVE/X4 i lepiej
pasują do obecnej skali rynku swiftSky. Dokładne pojemności istniejących
statków wymagają osobnego przeglądu balansu.

### Czego świadomie nie robić teraz

- osobnych holdów container/solid/liquid;
- packaged/unpackaged volume;
- masy cargo wpływającej na przyspieszenie, autopilot lub koszt skoku
  (decyzja w sekcji „Masa cargo a SKY-74”);
- przeciążenia ładowni z karami czasowymi (twardy limit przy dodawaniu;
  stan przepełniony po zmianie danych/outfitu obsługuje osobna reguła);
- limitu liczby różnych stacków (limit 16 towarów w danych ze spec 022
  zostaje, to nie limit stacków);
- cargo jako miejsca na pasażerów i amunicję. Paliwo w baku (SKY-116)
  jest osobne, ale paliwo jako towar zajmuje CU (SKY-67/SKY-68).

Każdy z tych elementów można dodać później jako osobny ticket, gdy pojawi się
mechanika, która go uzasadnia: kopalnictwo, produkcja, przemyt, pasażerowie,
eskorta frachtowców albo flota gracza.

## Design alignment

Ticket SKY-93 wymaga, by rekomendacja obsługiwała ukryte przedziały, sealed
cargo, pasażerów, charts jako nie-towary, uszkodzenia cargo zależnie od
zapełnienia i wagi komponentów pod SKY-121 oraz SKY-85 (kontrabanda
i skany). Model jednej puli CU obsługuje je tak:

- **Ukryty przedział (hidden compartment):** osobna, mała pula CU z flagą
  `hidden`, obok głównej ładowni — ten sam rachunek `quantity × size`,
  inna pojemność i inna widoczność dla skanów (SKY-85). SKY-74 już planuje
  „hidden cargo capacity” jako statystykę pochodną outfitów, więc pojemność
  ukrytej puli przychodzi z outfitów, a nie z kadłuba. Towar w ukrytej puli
  nie pokazuje się w liczniku `37 / 60 cargo` rynku.
- **Sealed cargo:** pozycja o stałym rozmiarze w CU, zajmująca miejsce
  w głównej (albo ukrytej) puli, ale niesprzedawalna na rynku — rynek jej
  nie listuje, sprzedaż jest odrzucana z nazwanym powodem. To flaga pozycji,
  nie osobny typ ładowni. SKY-85 wymienia sealed cargo jako kontrabandę,
  więc skan widzi je jak zwykłe cargo, dopóki nie jest w ukrytej puli.
- **Pasażerowie:** poza cargo, osobna pojemność pasażerska (jak bunks
  w Endless Sky). Nie konkurują o CU z handlem.
- **Charts (mapy/licencje):** nie-towary. Chart to licencja/fragment
  w inwentarzu gracza, nie pozycja ładowni — nie zajmuje CU i nie sprzedaje
  się na rynku towarów. SKY-67 wymaga, by dane umiały reprezentować chart
  licences/fragments, a SKY-85 traktuje nielicencjonowane charts jako
  kontrabandę; obie rzeczy działają na fladze licencji, nie na CU.
- **Uszkodzenia cargo zależnie od zapełnienia (SKY-121):** szansa
  uszkodzenia cargo liczy się z `used / capacity` w CU, przyciętego do
  przedziału 0…1 (ładownia przepełniona po zmianie danych = 1). Pusta
  ładownia nie ma czego uszkodzić; pełna maksymalizuje szansę. Model CU
  daje tę proporcję wprost, bez dodatkowych danych.
- **Wagi komponentów (SKY-121):** rozmiar/waga komponentu wewnętrznego to
  osobna dana komponentu (outfitu), nie towaru i nie CU. Losowanie
  uszkodzonego komponentu waży komponenty ich własnymi rozmiarami; cargo
  wchodzi do tego rachunku tylko przez szansę uszkodzenia cargo powyżej.
  Mieszanie wag komponentów z CU zepsułoby obie mechaniki.
- **Wsparcie SKY-85:** kontrabanda to flaga towaru/pozycji (nielegalny
  w przestrzeni frakcji, sealed, nielicencjonowany chart), a skan patrzy na
  zawartość pul — główną zawsze, ukrytą tylko przy wykryciu przedziału.
  Jedna pula CU nie wymaga do tego typów ładowni ani osobnych reguł miejsca.

## Propozycja ticketów wykonawczych

Co już istnieje na `main` i czego **nie** trzeba robić od nowa: ładownia
per statek z pojemnością, `used` i `free` (SKY-52 / spec 022, done),
atomowy handel sprawdzający kredyty i miejsce oraz licznik ładowni na
ekranie rynku (SKY-53 / spec 028, done), cargo przypisane do `ShipID`
(spec 030). Zmiana względem SKY-52/SKY-53 to: jednostka z ton na CU,
rozmiar sztuki towaru w rachunku miejsca i maksimum zakupu w UI. Follow-up
tickety to tylko ta delta:

1. **Commodity size in cargo units**
   - Dodać `size` (CU/sztukę, domyślnie 1) do modelu i danych towarów.
   - Walidacja danych: `size >= 1`, unikalne ID (jak dziś).
   - Testy dekodowania i walidacji, w tym brak `size` = 1.

2. **Cargo hold accounting in CU**
   - `add`/`remove` przyjmują `size` sztuki; `used` utrzymywane w CU
     na istniejących slotach indeksowych, bez słownika i bez alokacji.
   - Reguła ładowni już przepełnionej: cargo zostaje, dodawanie odrzucane
     do zejścia poniżej limitu, sprzedaż działa.
   - Zmiana jednostki z ton na CU w kodzie i stringach UI („Hold: x / y
     tons” → `x / y cargo`).
   - Testy: towar o rozmiarze > 1, dokładnie pełna ładownia, o 1 CU
     za dużo, przepełniona ładownia po zmianie `size`, usunięcie
     ostatniego stacka.

3. **Market UI: size and buy maximum**
   - Rozmiar sztuki przy towarze i maksymalna ilość zakupu z pieniędzy
     i wolnego miejsca; czytelny powód blokady.
   - Ograniczenie zapasem stacji **nie** w tym tickecie — dochodzi ze
     stockiem SKY-68 (ceny SKY-69), wraz z testem „brak zapasu”.
   - VoiceOver: pojemność, wolne miejsce i rozmiar towaru jako osobne,
     zrozumiałe informacje.

4. **Balance pass: ship capacities and commodity sizes**
   - Przypisać pojemności obecnym statkom (start od obecnych 20 CU,
     kierunek 20–500) i rozmiary obecnym towarom (kilka masowych 2–5,
     reszta 1).
   - Sprawdzić na papierze 3–5 tras handlowych: zysk na CU, czas podróży,
     ryzyko i koszt paliwa/skoku, jeśli takie koszty istnieją.
   - Wynik: tabela balansu w specyfikacji albo ADR, nie tylko liczby w JSON.

5. **Cargo missions use the same hold** *(gdy powstaną misje cargo)*
   - Misja rezerwuje konkretną liczbę CU w tej samej ładowni co handel.
   - UI pokazuje osobno cargo handlowe i misyjne, ale limit jest wspólny.
   - Testy przyjęcia misji przy prawie pełnej ładowni.

6. **Optional later: special cargo flags**
   - Flagi typu illegal, sealed, hidden, perishable, fragile,
     requires permit — zgodnie z sekcją „Design alignment”.
   - Bez osobnych holdów (poza małą ukrytą pulą); reguły ryzyka/czasu/
     kontroli jako osobna decyzja projektowa (SKY-85).

Wynik spike'a: Findings w tickecie SKY-93 (done-when ticketu) plus powyższe
follow-up tickety; ten dokument w draft PR jest nośnikiem do przeglądu.

## Ustalenia po przeglądzie Rudy

Ruda przyjęła rekomendację i odpowiedziała na dziewięć decyzji draftu:

1. **Nazwa jednostki w UI:** samo `37 / 60 cargo`; CU tylko w dokumentacji,
   nie `t`.
2. **Różne rozmiary od razu:** tak — kilka towarów masowych `size = 2–5`,
   reszta `size = 1`.
3. **Pasażerowie:** poza cargo, osobna pojemność.
4. **Paliwo i amunicja:** amunicja poza cargo; paliwo w baku (SKY-116)
   osobne, paliwo jako towar zajmuje CU (SKY-67/SKY-68).
5. **Masa cargo a lot:** nie teraz i nie przez CU — cargo jest bezmasowe
   dla lotu, masa SKY-74 pochodzi z kadłuba i outfitów.
6. **Przeciążenie:** nie; twardy limit przy dodawaniu, z regułą dla
   ładowni już przepełnionej po zmianie danych/outfitu.
7. **Typy cargo w przyszłości:** co najwyżej opisowa kategoria w danych
   towaru, bez egzekwowania kompatybilności holdów.
8. **Skala pojemności:** od obecnych 20 CU, kierunek balansu 20–500 CU.
9. **Format wyniku spike'a:** Findings w tickecie SKY-93 plus follow-up
   tickety; draft PR jako nośnik do przeglądu.

Do approve reviewerów zostaje ta wersja dokumentu; decyzje projektowe
powyżej są ustalone z Rudą, a ostateczny głos mają Jarosław i Tagra.

## Podsumowanie

swiftSky nie potrzebuje teraz modelu EVE ani X4. Najlepszy stosunek
czytelności, głębi i kosztu daje **jedna pula abstrakcyjnych jednostek cargo
z całkowitym rozmiarem towaru**. To zachowuje prostotę Endless Sky/Star
Traders, dodaje decyzję ekonomiczną „wartość na jednostkę ładowni” i zostawia
drzwi otwarte do późniejszych flag specjalnych, misji cargo oraz — dopiero
gdy pojawi się kopalnictwo lub produkcja — typów ładowni.
