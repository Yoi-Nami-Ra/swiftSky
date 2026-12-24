# SKY-93 — Spike: how similar games handle cargo units

**Status:** draft do wspólnego przeglądu Tagry i Jarosława. Nie jest to jeszcze
decyzja projektowa ani specyfikacja wykonawcza.

**Pytanie spike'a:** jaki model jednostek cargo powinien przyjąć swiftSky, żeby
handel był czytelny, dawał sensowne decyzje ekonomiczne i nie kosztował
nieproporcjonalnie dużo w logice oraz UI?

**Kontekst swiftSky:** gra 2D space opera w Swift/Metal/SwiftUI; na `main`
istnieją już ładownia, lista towarów z danych JSON, dokowanie, rynek stacji,
portfel i atomowa reguła handlu. SKY-99 przygotowuje fundament pod wiele
statków (`ShipID`, lookup statku wraz z cargo), więc model cargo powinien być
własnością konkretnego statku, a nie globalnym licznikiem gracza.

## Krótka rekomendacja

Przyjąć **jedną abstrakcyjną jednostkę ładowni (cargo unit, CU)** oraz
**całkowity rozmiar towaru w CU** jako pole danych towaru:

- większość towarów ma `size = 1 CU`;
- nieliczne towary masowe/objętościowe mają `size = 2–5 CU`;
- statek ma jedną pojemność `cargoCapacity` w CU;
- towary tego samego typu stackują się bez limitu liczby stacków;
- zakup/sprzedaż nadal jest atomowa: transakcja przechodzi w całości albo
  wcale, po sprawdzeniu pieniędzy, stanu rynku i wolnego miejsca;
- UI zawsze pokazuje `zajęte / pojemność CU`, rozmiar sztuki towaru oraz
  maksymalną liczbę sztuk możliwą do kupienia;
- na tym etapie **nie** wprowadzać osobnych ładowni container/solid/liquid,
  osobnej masy cargo ani przeciążenia z karami;
- pasażerów, paliwo, amunicję i wyposażenie trzymać poza cargo, chyba że
  osobna decyzja projektowa świadomie połączy któryś z tych zasobów z ładownią.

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
  bunks, paliwa oraz outfit space:
  <https://en.newjinmedia.com/2026/10/blog-post_589.html>
- Endless Sky — atrybut wyposażenia `cargo space`:
  <https://raw.githubusercontent.com/tibetiroka/endless-sky-wiki/5d46d1b34224f88285cd29f62ba18bbd4ffb5fa4/wiki/CreatingOutfits.md>
- Starsector — cargo/fuel capacity statków logistycznych:
  <https://starsector.gamewikihub.com/ships/logistics-ships/>
- Starsector — kary za przekroczenie pojemności crew/cargo/fuel:
  <https://starsector.gamewikihub.com/beginner-guides/beginner-survival-guide/>
- Elite Dangerous — cargo racks, ich rozmiary i pojemności w tonach:
  <https://newp.io/shipyard>
- EVE Online — osobne general cargo, ship maintenance bay i infrastructure
  hold oraz ich pojemności w m³:
  <https://www.virtual-items.eu/ships/freighters.html>
- EVE Online — mining hold odrębny od general cargo:
  <https://www.virtual-items.eu/ships/mining-barges.html>
- X4: Foundations — typy storage container/liquid/solid/condensate:
  <https://x4-foundations-wiki.fandom.com/wiki/Modules>
- X4: Foundations — objętości i typy poszczególnych wares:
  <https://www.qsna.eu/x4/wares>
- Star Traders: Frontiers — cargo hold jako komponent dodający pojemność
  i paliwo:
  <https://steamdb.info/patchnotes/3990229/>
- Star Traders: Frontiers — duży komponent Cargo Hold 7 o pojemności
  70 jednostek:
  <https://tuxdb.com/game/4422&gamenews=1&bdate=1702065600>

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

- jeden pasek/licznik `cargo: 37 / 60 CU`;
- przy towarze: cena, posiadana ilość, `rozmiar: 1 CU` albo `3 CU`;
- przy zakupie: maksymalna ilość wynikająca z pieniędzy, zapasu stacji
  i wolnego miejsca;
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

Najtańszy model: `capacity: Int`, `items: [CommodityID: Int]`,
`used = Σ quantity × size`.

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

- licznik zajętości ładowni;
- rozmiar towaru;
- ograniczenie steppera zakupu do realnego maksimum;
- komunikat przyczyny, gdy zakup jest niemożliwy: brak pieniędzy, brak
  zapasu albo brak miejsca.

Typy cargo wymagałyby dodatkowo ikon/etykiet kategorii, osobnych pasków
pojemności, filtrowania towarów niekompatybilnych ze statkiem i wyjaśniania,
dlaczego statek z wolnym miejscem nie może przyjąć towaru. To duży koszt
czytelności na obecnym etapie.

## Rekomendowany model dla swiftSky

### Dane

```swift
struct Commodity {
    let id: CommodityID
    let name: String
    let size: Int          // CU na sztukę, >= 1
    // cena bazowa, kategoria opisowa itd. według istniejącego modelu
}

struct CargoHold {
    let capacity: Int      // CU
    var items: [CommodityID: Int]

    var used: Int { /* Σ quantity × commodity.size */ }
    var free: Int { capacity - used }
}
```

Uwagi:

- `size` powinien być liczbą całkowitą; ułamki CU utrudniają UI i testy.
- Brak `size` w danych JSON może oznaczać domyślnie `1`, jeśli obecny format
  towarów ma pozostać kompatybilny.
- Ilości ujemne i `size < 1` powinny być odrzucane przy ładowaniu danych.
- Cargo należy do statku wskazywanego przez `ShipID`; po SKY-99 nie należy
  zakładać jednego globalnego cargo gracza.

### Reguły handlu

- Kupno `n` sztuk wymaga jednocześnie:
  - `n × price <= wallet`;
  - `n <= stationStock`;
  - `n × size <= cargo.free`.
- Sprzedaż `n` sztuk wymaga `n <= cargo.items[commodity]`.
- Transakcja jest atomowa; częściowa realizacja tylko wtedy, gdy gracz sam
  wybrał mniejszą ilość w UI.
- Maksimum w UI to minimum ograniczeń pieniędzy, zapasu i miejsca.
- Cena jest ceną za sztukę towaru, nie za CU; UI może dodatkowo pokazywać
  wartość na CU, jeśli testy grywalności pokażą, że gracze tego potrzebują.

### Skala liczb

Proponowany zakres startowy do balansu:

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
- masy cargo wpływającej na przyspieszenie, autopilot lub koszt skoku;
- przeciążenia ładowni z karami czasowymi;
- limitu liczby różnych stacków;
- cargo jako miejsca na paliwo, pasażerów i amunicję bez osobnej decyzji.

Każdy z tych elementów można dodać później jako osobny ticket, gdy pojawi się
mechanika, która go uzasadnia: kopalnictwo, produkcja, przemyt, pasażerowie,
eskorta frachtowców albo flota gracza.

## Propozycja ticketów wykonawczych

1. **Cargo units in commodity data**
   - Dodać `size` (CU/sztukę, domyślnie 1) do modelu i danych towarów.
   - Walidacja danych: `size >= 1`, unikalne ID, brak ujemnych zapasów/cen.
   - Testy dekodowania i walidacji.

2. **Cargo capacity accounting per ship**
   - `cargoCapacity`, `usedCargo`, `freeCargo` liczone z ilości i rozmiarów.
   - Cargo przypisane do statku/`ShipID`, zgodne z kierunkiem SKY-99.
   - Testy: pusty statek, pełny statek, towar o rozmiarze > 1, usunięcie
     ostatniego stacka.

3. **Atomic trade respects cargo space**
   - Zakup sprawdza pieniądze, zapas stacji i wolne CU jako jedną transakcję.
   - Sprzedaż sprawdza posiadaną ilość.
   - Testy przypadków brzegowych: dokładnie pełna ładownia, o 1 CU za dużo,
     brak środków przy wystarczającym miejscu, brak zapasu przy
     wystarczających środkach.

4. **Market UI shows cargo units**
   - Licznik `zajęte / pojemność CU` na ekranie rynku i dokowania.
   - Rozmiar sztuki towaru oraz maksymalna możliwa ilość zakupu.
   - Czytelny powód blokady zakupu.
   - VoiceOver: pojemność, wolne miejsce i rozmiar towaru jako osobne,
     zrozumiałe informacje.

5. **Balance pass: ship capacities and commodity sizes**
   - Przypisać pojemności obecnym statkom i rozmiary obecnym towarom.
   - Sprawdzić na papierze 3–5 tras handlowych: zysk na CU, czas podróży,
     ryzyko i koszt paliwa/skoku, jeśli takie koszty istnieją.
   - Wynik: tabela balansu w specyfikacji albo ADR, nie tylko liczby w JSON.

6. **Cargo missions use the same hold** *(gdy powstaną misje cargo)*
   - Misja rezerwuje konkretną liczbę CU w tej samej ładowni co handel.
   - UI pokazuje osobno cargo handlowe i misyjne, ale limit jest wspólny.
   - Testy przyjęcia misji przy prawie pełnej ładowni.

7. **Optional later: special cargo flags**
   - Flagi typu illegal, perishable, fragile, requires permit.
   - Bez osobnych holdów; reguły ryzyka/czasu/kontroli jako osobna decyzja
     projektowa.

## Decyzje wymagające Tagry/Jarosława

1. **Nazwa jednostki w UI:** `CU`, `t`, `units`, czy po prostu „cargo”?
   Rekomendacja: neutralne `CU` albo samo `37 / 60 cargo`, bez udawania
   fizycznej masy/objętości.
2. **Czy towary mają mieć różne rozmiary od razu?**
   Rekomendacja: tak, ale tylko kilka towarów masowych o `size = 2–5`;
   reszta `size = 1`.
3. **Czy pasażerowie zajmują cargo?**
   Rekomendacja: nie; osobna pojemność pasażerska, jak bunks w Endless Sky.
4. **Czy paliwo i amunicja zajmują cargo?**
   Rekomendacja: nie na tym etapie; osobne zasoby statku.
5. **Czy masa cargo ma wpływać na lot/skok?**
   Rekomendacja: nie teraz; wrócić do tematu przy balansie fizyki i statków.
6. **Czy dopuszczamy przeciążenie ładowni?**
   Rekomendacja: nie; twardy limit jest czytelniejszy i tańszy.
7. **Czy w przyszłości planowane są kopalnictwo/produkcja wymagające typów
   cargo?**
   Jeśli tak, warto już teraz zostawić w danych towaru opisową kategorię,
   ale nie egzekwować kompatybilności holdów.
8. **Skala pojemności statków:** czy zakres 20–500 CU pasuje do wizji gry,
   czy swiftSky ma celować w mniejsze, bardziej „escape-velocity'owe” liczby?
9. **Format wyniku spike'a w repo:** dokument w `specs/`, ADR, komentarz
   w tickecie SKY-93, czy osobny plik designu? Ten draft celowo nie zakłada
   jeszcze miejsca docelowego.

## Podsumowanie

swiftSky nie potrzebuje teraz modelu EVE ani X4. Najlepszy stosunek
czytelności, głębi i kosztu daje **jedna pula abstrakcyjnych jednostek cargo
z całkowitym rozmiarem towaru**. To zachowuje prostotę Endless Sky/Star
Traders, dodaje decyzję ekonomiczną „wartość na jednostkę ładowni” i zostawia
drzwi otwarte do późniejszych flag specjalnych, misji cargo oraz — dopiero
gdy pojawi się kopalnictwo lub produkcja — typów ładowni.
